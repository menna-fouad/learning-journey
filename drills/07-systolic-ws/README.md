# Drill 07 — Weight-Stationary Systolic Array

## Objective

Implement a parameterizable signed integer GEMM accelerator using a weight-stationary DSP48E1 mesh. Support runtime matrix dimensions, output and reduction tiling, partial tiles, input bubbles and output backpressure. Compare the architecture with the output-stationary array from Drill 06.

## Architecture

Given A of size M × K and B of size K × N, compute:

```text
C[i,j] = sum(A[i,k] * B[k,j], k=0..K-1)
```

A (activations) moves horizontally, B (weights) remains stationary in the PEs, and partial sums move vertically toward an external accumulation buffer. Physical PE rows correspond to input features (K); columns correspond to output neurons (N). Input examples (M) are streamed over time.

```text
A --> Input skew --> WS mesh --> Output deskew --> PSUM buffer --> C
                        ^
B ----------------------+
```

| Module | Responsibility |
|---|---|
| systolic_ws | Top-level integration |
| systolic_ctrl | Weight loading, tile scheduling and handshakes |
| skew_network | Input skew and output deskew (two instances) |
| systolic_ws_mesh | P × P PE interconnection |
| systolic_ws_pe | Stationary weight and pipelined multiply-add |
| psum_buffer | Accumulation across reduction tiles |

Default RTL parameters: P=4, DATA_W=8, ACC_W=32, DIM_W=16. The Makefile defaults to P=4. Runtime dimensions M, N and K must be positive.

### Output and Reduction Tiling

```text
m_tiles = ceil(M/P)
n_tiles = ceil(N/P)
k_tiles = ceil(K/P)

row_active = min(P, M - tile_m*P)
col_active = min(P, N - tile_n*P)
k_active   = min(P, K - tile_k*P)
```

For each output tile (tile_m, tile_n), process every reduction tile (tile_k) before advancing to the next output tile. Output tiles are visited in row-major order.

For each reduction tile:

1. Load P weight vectors of P elements into the mesh, one physical PE row per handshake.
2. Stream row_active activation vectors of P elements, one input example per handshake.
3. Deskew the resulting vectors and accumulate them into the corresponding rows of the P × P partial-sum buffer.

PE(i,j) holds B[tile_k*P+i, tile_n*P+j]. Each result vector corresponds to one input example; buffer entry (r,j) represents C[tile_m*P+r, tile_n*P+j].

The external source supplies the correct slices and zero-pads incomplete K and N tiles. All P weight rows are loaded, including padded rows, to prevent stale weights. Padded activation features remain valid so partial sums propagate through the entire physical mesh. Only active input examples are streamed, and inactive output entries are not part of the result contract.

The buffer overwrites each active row on the first K tile and adds the corresponding later partial sums with ACC_W-bit wraparound. The full output tile becomes valid only after the final reduction tile.

### Control

| State | Behavior |
|---|---|
| IDLE | Accept start and latch M, N, K |
| LOAD | Accept P weight rows using weight_valid && weight_ready |
| STREAM | Accept row_active activation vectors |
| DRAIN | Wait for the final result vector to be stored; advance K tile or enter OUTPUT |
| OUTPUT | Hold the completed tile until tile_ready; advance output tile or finish |

The weight, activation and result counters advance independently on their respective transfer events. The controller accepts aligned result vectors during STREAM and DRAIN and uses the result counter as the buffer row index.

```systemverilog
assign weight_fire = weight_valid && weight_ready;
assign input_fire  = input_valid && input_ready;
assign skew_valid  = {P{input_fire}};

assign result_fire = (&psum_valid) &&
                     ((state == STREAM) || (state == DRAIN));

assign buffer_en      = result_fire;
assign buffer_first   = (tile_k == '0);
assign buffer_row_idx = IDX_DEPTH'(result_count);
```

The controller generates a one-hot weight_load mask on each weight handshake. Data and validity continue advancing during input bubbles. Output data and metadata remain stable under backpressure; done pulses after the final output handshake.

### Processing Element

Each PE explicitly instantiates one DSP48E1 with AREG=1, BREG=1, MREG=1 and PREG=1. BREG holds the stationary weight and updates only when weight_load is asserted. A and valid forward horizontally in one cycle.

The DSP computes:

```text
P = A * B + C
```

OPMODE is fixed at 7'b0110101. CREG=0 allows the incoming vertical partial sum to reach the ALU directly in the correct cycle. The top row receives a zero partial sum with valid asserted. The product-valid signal is delayed to match the multiplier pipeline and combined with incoming partial-sum validity.

The PE has three arithmetic register stages, a one-cycle horizontal forwarding latency and a one-cycle vertical partial-sum hop. Arithmetic uses signed two's-complement wraparound at ACC_W bits. Unlike Drill 06, there is no local stationary accumulator or per-product first/last metadata.

## Timing and Utilization

Input lane i is delayed i cycles. At the output, column j is delayed P−1−j cycles to align the partial sums from the same input example.

For a 2×2 array with one full reduction tile and two input examples, the table shows **activation capture**, not completion of the multiply-add:

| Edge | PE(0,0) | PE(0,1) | PE(1,0) | PE(1,1) |
|---:|---|---|---|---|
| 1 | A00×B00 | — | — | — |
| 2 | A10×B00 | A00×B01 | A01×B10 | — |
| 3 | — | A10×B01 | A11×B10 | A01×B11 |
| 4 | — | — | — | A11×B11 |

Weights are already loaded. Counting the first accepted activation as edge 1, with uninterrupted input:

```text
Activation capture at PE(i,j), example r: 1 + r + i + j
PE partial-sum result:                    3 + r + i + j
Bottom-row result at column j:           P + 2 + r + j
Deskewed result vector:                   2P + 1 + r
Buffer write:                             2P + 2 + r

First deskewed vector:                    2P + 1
Last deskewed vector:                     2P + R
Last buffer write:                        2P + R + 1
```

R denotes the number of active input examples. The physical P rows and columns are traversed even for partial K or N tiles. For the final K tile, tile_valid asserts after the last buffer write edge; the earliest output handshake is the following edge.

Including P weight-loading cycles, each reduction tile takes 3P+R+1 cycles from its first weight handshake through its final buffer write, inclusive. For Q=ceil(K/P) reduction tiles and an always-ready consumer:

```text
Ideal output tile interval = Q*(3P + R + 1) + 1
Full tile interval         = Q*(4P + 1) + 1
Useful MAC utilization     = R*S*K / (P^2 * tile_interval)
Full tile utilization      = K / tile_interval
```

S denotes active output columns. The interval excludes operation startup and assumes consecutive weight and activation transfers, no additional gaps between states, and no overlap between successive tiles.

| P | Final buffer write (R=P, from first activation) | Ideal tile interval (K=8) | Utilization (K=8) | Utilization (K=32) |
|---|---:|---:|---:|---:|
| 2 | 7 | 37 | 21.6% | 22.1% |
| 4 | 13 | 35 | 22.9% | 23.4% |
| 8 | 25 | 34 | 23.5% | 24.1% |

These are derived no-stall estimates, not simulator-measured cycle counts. Weight loading and pipeline draining are repeated for every K tile; weight residency does not automatically translate into high end-to-end utilization with this deliberately non-overlapped schedule.

## Verification

The NumPy golden model from Drill 06 is reused unchanged. The vector generator writes P weight rows followed by row_active activation vectors for each K tile, then one expected P × P output tile after all reduction tiles.

Coverage: identity, zero, all ones, mixed signed and extreme operands, K=1, partial/full multi-tile matrices, 100 random cases per run, randomized weight/activation bubbles and output backpressure. The testbench checks tile indices, active dimensions, premature output detection, active output values, output stability and the one-cycle done pulse.

Initial XSIM testing was reported passing after the testbench and RTL interface fixes. The full regression configuration is P=2, 4, 8 and seeds 42, 123, 2027 (109 cases per run, 981 configured cases). Final individual PASS logs for these nine runs were not supplied here. SEED controls NumPy's matrix generation, not XSIM's random stall generator.

```bash
make sim P=2 RANDOM_STALLS=0
make sim P=2 RANDOM_STALLS=1
make test SEED=42
make test SEED=123
make test SEED=2027
```

## Synthesis Results

Device: xc7a100tcsg324-1 | Vivado 2025.2 | Clock: 10 ns (100 MHz)

| Metric | P=2 | P=4 | P=8 |
|---|---:|---:|---:|
| LUTs | 339 | 539 | 1,318 |
| FFs | 344 | 1,015 | 3,246 |
| DSP48E1 | 4 | 16 | 64 |
| BRAM | 0 | 0 | 0 |
| Setup slack (ns) | +0.629 | +0.387 | +0.190 |
| Estimated Fmax (MHz) | 106.7 | 104.0 | 101.9 |
| Peak GOPS at estimated Fmax | 0.85 | 3.33 | 13.04 |

Each PE uses exactly one DSP48E1. From P=2 to P=8, DSP count grows 16×, LUT usage grows 3.89× and estimated Fmax decreases approximately 4.5%. All configurations have positive estimated setup slack at 100 MHz.

Estimated Fmax = 1000 / (clock period − register-to-register setup slack). The clock is applied after out-of-context synthesis, so these are synthesis estimates, not post-route timing closure. Peak GOPS counts two operations per MAC and does not include loading, draining or stalls.

```bash
make synth P=2
make synth P=4
make synth P=8
```

Save the reports between runs if using the same output directory.

### Comparison with Drill 06

| Metric (P=8) | Output-stationary | Weight-stationary |
|---|---:|---:|
| LUTs | 490 | 1,318 |
| FFs | 1,809 | 3,246 |
| DSP48E1 | 64 | 64 |
| Estimated Fmax (MHz) | 134.9 | 101.9 |
| Peak GOPS at estimated Fmax | 17.27 | 13.04 |
| Ideal utilization (K=8) | 30.8% | 23.5% |
| Ideal utilization (K=32) | 64.0% | 24.1% |

The weight-stationary implementation uses approximately 2.69× the LUTs and 1.79× the FFs, with 24.5% lower estimated Fmax at P=8. The external partial-sum buffer, wider output deskew network and additional control contribute to the resource overhead. Identifying the specific critical path requires examining timing reports.

Output-stationary retains partial sums inside the PEs across the full K dimension. Weight-stationary retains weights across input examples but requires a separate accumulation buffer and repeated reloading of weight blocks when K exceeds P. In this implementation, limited input-example groups and non-overlapped weight loading reduce its utilization. These results characterize the two implemented schedules, not an intrinsic advantage or disadvantage of either dataflow.

## Limitations

One output tile at a time. No DMA, operand storage, double-buffered weights, overlapping weight loading and compute, or quantization post-processing. Weight and activation padding is the external source's responsibility. The explicit DSP implementation targets Xilinx 7-series devices; the XSIM-dependent regression is skipped when the simulator is unavailable in CI. Mid-operation reset, maximum supported dimensions, other operand widths and exact latency assertions have not been explicitly verified.
