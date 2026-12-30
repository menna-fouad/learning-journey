# Systolic Architecture --- Reading and Design Notes

**Reading:** H. T. Kung, *Why Systolic Architectures?* (1982)\
**Purpose:** Background for Drill 05 (MAC PE) and subsequent systolic array implementation.

These notes summarize our discussion and engineering implications; they are not a verbatim summary of the entire paper.

## 1. Five key takeaways

1.  **Regularity and modularity reduce design costs.** Rather than designing several different modules, we design and verify one PE module that can be instantiated multiple times. Regular interconnections also simplify the overall hardware design. Array-level verification is still necessary.
2.  **Computational capacity must be balanced with I/O bandwidth.** Increasing the number of PEs does not necessarily increase throughput if operands cannot be supplied fast enough. Forwarding and reusing data reduces demand on external memory bandwidth.
3.  **Operand reuse increases effective arithmetic intensity.** More arithmetic operations are performed per byte fetched from external memory. In matrix multiplication, elements of A are forwarded horizontally and reused across output columns, while elements of B are forwarded vertically and reused across output rows, avoiding redundant external memory accesses.
4.  **Different dataflows introduce different hardware trade-offs.** Which operands remain stationary and which move affects interconnect width, register requirements, latency, PE utilization and control complexity. For example, B2 forwards narrower weights instead of wider partial sums, but requires a separate output collection network.
5.  **Local communication improves scalability.** Neighbor-to-neighbor connections reduce reliance on high-fanout global signals. Broadcasting and fan-in can simplify alignment or reduce latency, but may increase routing complexity and make FPGA timing closure harder as the array grows.

## 2. Dataflow comparison --- convolution examples

  -----------------------------------------------------------------------------------------------------------------------------
  Architecture                 Inputs             Weights        Partial sums/results   Global communication
  ---------------------------- ------------------ -------------- ---------------------- ---------------------------------------
  Original weight-stationary   Local forwarding   Stationary     Local forwarding       None required for these paths

  B1                           Broadcast          Stationary     Local forwarding       Input broadcast

  B2                           Broadcast          Circulate      Local accumulation     Input broadcast and output collection

  F                            Local forwarding   Stationary     Fan-in reduction       Product reduction
  -----------------------------------------------------------------------------------------------------------------------------

For the three-weight convolution example, the original weight-stationary design forwards inputs one hop per cycle and partial sums one hop per two cycles. B1 broadcasts inputs and forwards partial sums one hop per cycle. The first result is computed in cycle 5 and cycle 3, respectively, but both sustain one output per cycle in steady state.

B2 rotates weights, keeping a local accumulator in each PE. A tag on the first weight identifies the boundary between outputs. With illustrative 8-bit weights and 32-bit accumulators, its weight forwarding path is narrower than B1's partial-sum path (plus the tag). F instead uses a reduction network, which may require pipelining for timing closure. These are convolution-specific schedules, not universal throughput properties of stationary dataflows.

## 3. Output-stationary matrix multiplication

For A of shape M × K and B of shape K × P, the output C has shape M × P:

$$C_{ij}=\sum_{k=0}^{K-1} A_{ik}B_{kj}$$

-   K is the shared inner dimension and the dot-product length.
-   N is the side length of the physical N × N PE array.
-   Each PE computes one output element per output tile using K MAC operations.
-   A operands move right, B operands move down, and partial sums remain in local accumulators.
-   Inputs are skewed so matching operands arrive at each PE together.

``` text
                B operands
                 ↓   ↓   ↓
A operands →   PE  PE  PE
           →   PE  PE  PE
           →   PE  PE  PE
```

## 4. Derivation of computation latency

Assumptions: zero-indexed PE coordinates, one-indexed cycles, one cycle per inter-PE hop, one MAC per PE per cycle, correctly skewed inputs, and no stalls or additional MAC pipeline latency.

The first valid MAC at PE(i,j) occurs at:

$$t_{first}(i,j)=1+i+j$$

The bottom-right PE is the last to start:

$$t_{first}(N-1,N-1)=1+(N-1)+(N-1)=2N-1$$

It performs its first MAC in that cycle, so it needs only K − 1 additional cycles to complete K MACs:

$$T=(2N-1)+(K-1)=\boxed{K+2N-2}$$

This is the computation latency for one output tile, excluding initialization, memory transfers and output readout overhead.

## 5. Worked example: 128 × 128 matrices on an 8 × 8 array

  Parameter              Value
  ---------------- -----------
  A shape            128 × 128
  B shape            128 × 128
  C shape            128 × 128
  Physical array         8 × 8
  N                          8
  K                        128
  Number of PEs             64

### Output tiling

Split A into 16 groups of 8 rows and B into 16 groups of 8 columns. Each pair of groups produces one 8 × 8 output tile:

$$ (8\times128)(128\times8)\rightarrow 8\times8 $$

For zero-indexed tile coordinates (r,c):

``` text
A block: A[8r : 8r+8, 0 : 128]
B block: B[0 : 128, 8c : 8c+8]
C tile:  C[8r : 8r+8, 8c : 8c+8]
```

Ranges use exclusive upper bounds. Each output tile contains complete dot products, so neighboring output tiles are placed side by side, not added together. Splitting the K dimension would instead require combining partial sums.

### Computation

-   MACs per PE per tile: 128.
-   MACs per tile: 64 × 128 = 8,192.
-   First MAC at bottom-right PE: 2(8) − 1 = 15.
-   Last MAC at bottom-right PE: 15 + 127 = 142.
-   Computation latency per tile: 128 + 2(8) − 2 = **142 cycles**.
-   Output tiles: 16 × 16 = 256.
-   Total MACs: 256 × 8,192 = **2,097,152 = 128³**.

### Operand reuse

Within one tile, each A element is reused across eight output columns and each B element across eight output rows. Across tiles, the same A block can be retained in on-chip memory while processing different B column groups (or vice versa). For INT8 operands, one A block and one B block together occupy 2 KiB, excluding buffering and output storage.

**Key distinction:** Output tiling changes the scheduling of the computation on the physical array, not the mathematical work or the full dot-product length K.
