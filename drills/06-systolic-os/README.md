# Drill 06 — Output-Stationary Systolic Array

## Objective

Implement a parameterizable signed integer GEMM accelerator using the single-DSP MAC from Drill 05 (Variant D). Support runtime matrix dimensions, output tiling, partial tiles, input bubbles and output backpressure.

## Architecture

Given A of size M × K and B of size K × N, compute:

```text
C[i,j] = sum(A[i,k] * B[k,j], k=0..K-1)
```

A moves horizontally, B moves vertically, and partial sums remain local to each PE. The physical P × P mesh processes one output tile at a time.

| Module | Responsibility |
|---|---|
| systolic_os | Top-level integration |
| systolic_ctrl | Tile scheduling, reduction counter and handshakes |
| skew_network | Operand and metadata alignment |
| systolic_mesh | P × P PE interconnection |
| systolic_pe | MAC control, metadata forwarding and completion |
| mac_pe_d (Drill 05) | Pipelined signed DSP48E1 MAC |

Default RTL parameters: P=4, DATA_W=8, ACC_W=32, DIM_W=16. The Makefile defaults to P=2. Matrix dimensions M, N and K are unsigned runtime inputs and must be positive.

### Output Tiling

```text
tile_rows = ceil(M/P)
tile_cols = ceil(N/P)

row_active = min(P, M - tile_row*P)
col_active = min(P, N - tile_col*P)
```

Tiles are processed in row-major order. Each receives K vector pairs, regardless of its active dimensions. For PE(i,j) in tile (r,c), the corresponding output is C[r*P+i,c*P+j].

The external source supplies the appropriate A and B vectors; the array does not store complete matrices. Inactive lanes are invalid, and inactive accumulator outputs are unspecified.

### Control

The controller uses four states:

| State | Behavior |
|---|---|
| IDLE | Accept start and latch M, N, K |
| STREAM | Accept K vector pairs, then enter DRAIN |
| DRAIN | Wait for the bottom-right active PE to finish |
| OUTPUT | Hold results until tile_ready; advance tile or finish |

The reduction counter advances only on input_valid && input_ready. The skew network and mesh continue shifting during input bubbles. Output data and tile coordinates remain stable under backpressure. Done pulses after the final tile handshake.

Each operand carries three metadata flags:

- valid: real operand rather than a bubble.
- first: clear the previous accumulator and compute the first product.
- last: identify the final product and generate pe_done two cycles after capture.

```systemverilog
assign en    = a_valid_in && b_valid_in && pe_active;
assign clear = en && a_first_in;
assign last  = en && a_last_in;
```

The MAC uses signed two's-complement wraparound, three arithmetic stages, one-cycle operand forwarding and an initiation interval of one cycle.

## Timing and Utilization

Lane i is delayed by i cycles so operands with the same reduction index meet at each PE.

For a 2×2 array with K=2:

| Edge | PE(0,0) | PE(0,1) | PE(1,0) | PE(1,1) |
|---:|---|---|---|---|
| 1 | A00×B00 | — | — | — |
| 2 | A01×B10 | A00×B01 | A10×B00 | — |
| 3 | — | A01×B11 | A11×B10 | A10×B01 |
| 4 | — | — | — | A11×B11 |

Counting the first accepted vector as edge 1, with uninterrupted input:

```text
Pair capture at PE(i,j):  1 + i + j + k
Last pair capture:        K + i + j
Final accumulator:       K + i + j + 2

Full tile final result:    K + 2P
Partial tile final result: K + R + S
```

R and S denote active rows and columns. The controller asserts tile_valid one edge after the last active result; earliest output acceptance is one further edge later.

For continuous full tiles and an always-ready consumer, the ideal launch interval is K+2P+2 cycles. Useful MAC utilization over that interval is K/(K+2P+2).

| P | Final result (K=8) | Ideal tile interval | Utilization (K=8) | Utilization (K=32) |
|---|---:|---:|---:|---:|
| 2 | 12 | 14 | 57.1% | 84.2% |
| 4 | 16 | 18 | 44.4% | 76.2% |
| 8 | 24 | 26 | 30.8% | 64.0% |

These are derived, no-stall cycle counts and utilization estimates, not measured simulator statistics. Longer reductions amortize fill/drain overhead; partial tiles and stalls reduce utilization.

## Verification

A NumPy golden model widens operands before GEMM and applies ACC_W-bit signed wraparound. The testbench checks active outputs, tile coordinates, active dimensions, output stability and completion.

Coverage: identity, zero, all ones, mixed signed and extreme operands, K=1, partial/full multi-tile matrices, 100 random cases per run, randomized input bubbles and output backpressure.

Regression configuration: P=2, 4, 8; seeds 42, 123, 999; 109 cases per run (981 configured cases across nine runs). Regression was reported completed after resolving the P=8 failure; individual final PASS logs were not retained here.

```bash
make sim P=2 SEED=42
make test
```

### Debugging: Stale Metadata (P=8)

Case 5 (K=1) returned -32512 instead of -4418. The incorrect value matched the preceding 2×2 extreme-operand case. Adding a temporary delay between transactions made the failure disappear.

The previous skew network injected valid metadata even into inactive lanes. Completing the active rectangle did not mean the entire mesh had drained. Old metadata could reach a formerly inactive PE after the next tile enabled it, potentially causing premature completion.

Fix: mask A and B validity independently **before skewing**, using i < row_active and j < col_active. Delay each validity bit with its operand. An old operand pair outside its original active rectangle can no longer trigger accumulation or completion. P=8 passed after the fix without extra drain cycles.

## Synthesis Results

Device: xc7a100tcsg324-1 | Vivado 2025.2 | Clock: 10 ns (100 MHz)

| Metric | P=2 | P=4 | P=8 |
|---|---:|---:|---:|
| LUTs | 192 | 254 | 490 |
| FFs | 213 | 579 | 1,809 |
| DSP48E1 | 4 | 16 | 64 |
| BRAM | 0 | 0 | 0 |
| Setup slack (ns) | +3.363 | +3.363 | +2.589 |
| Estimated Fmax (MHz) | 150.7 | 150.7 | 134.9 |
| Peak GOPS at estimated Fmax | 1.21 | 4.82 | 17.27 |

Each PE uses exactly one DSP48E1. From P=2 to P=8, DSP count grows 16×, LUT usage grows 2.55×, and estimated Fmax decreases approximately 10.5%. Peak GOPS counts two operations per MAC; actual throughput depends on utilization.

Estimated Fmax = 1000 / (clock period − register-to-register setup slack). The clock is applied after out-of-context synthesis, so these are synthesis timing estimates, not post-route timing closure.

```bash
make synth P=2
make synth P=4
make synth P=8
```

Save the reports between runs if using the same output directory.

## Limitations

One tile/operation at a time. No DMA, matrix storage, output double buffering or quantization post-processing. The explicit DSP implementation targets Xilinx 7-series devices. Mid-operation reset, maximum K, other operand widths and exact latency assertions were not explicitly verified.
