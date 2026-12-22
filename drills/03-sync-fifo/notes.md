# Drill 03 — Synchronous FIFO

## Design requirements

- Single clock domain.
- Parameterizable data width (W).
- Parameterizable depth (DEPTH), restricted to powers of two.
- First-word fall-through (FWFT).
- Support simultaneous reads and writes at all occupancy levels.
- Support simultaneous reads and writes when full.
- Support direct data bypass when empty.
- Expose full, empty, count, wr_ready and rd_valid.

## Interface

```
module sync_fifo # (
    parameter W = 8,
    parameter DEPTH = 8
) (
    input logic clk,
    input logic rstn,

    input logic wr_en,
    input logic [W-1:0] wr_data,
    output logic wr_ready,

    input logic rd_en,
    output logic [W-1:0] rd_data,
    output logic rd_valid,

    output logic full,
    output logic empty,
    output logic [$clog2(DEPTH):0] count
);
```

## Design Decisions

### Storage and occupancy

- Memory: DEPTH entries of W bits, synchronous writes and combinational reads.
- Extended read/write pointers of width PTR_W = $clog2(DEPTH) + 1. The MSB tracks wraparound; the remaining bits index memory.
- Empty: pointers match.
- Full: pointer indices match but MSBs differ.
- Count: wr_ptr - rd_ptr

### Transfer and bypass logic

- Writes and reads are accepted when wr_en && wr_ready and rd_en && rd_valid, respectively, where wr_ready = rstn && (!full || rd_en) and rd_valid = rstn && (!empty || wr_en).
- Simultaneous transfers when full overwrite the consumed entry and advance both pointers, while simultaneous transfers when empty bypass memory without advancing either pointer.
- FWFT presents the oldest stored entry when nonempty and wr_data otherwise. Output data is don't care when rd_valid is low.

### Constraints and trade-offs

- W > 0; DEPTH >= 2 and a power of two.
- Active-low synchronous reset clears pointers, not memory. Transfers are disabled during reset.
- Combinational memory reads may prevent BRAM inference.
- Pointer subtraction introduces combinational count logic.
- Boundary optimizations introduce combinational paths from wr_data to rd_data and rd_en to wr_ready.

## Verification

### Reference model

- SystemVerilog queue used as an independent reference model.
- Expected transfers calculated independently of DUT outputs.
- Outputs checked before and after each rising clock edge.

### Directed tests

Directed tests tested
- Reset behavious
- Single writes and single reads
- Filling the queue and writing to it when full
- Draining the queue and reading from it when empty
- Pointer wraparound
- Simultaneous reads and writes when the FIFO is empty, full, and partially full.

### Randomized tests

Randomized stimulus was generated for 10,000 cycles with:
- Write enable probability: 75%
- Read enable probability: 75%
- Independently randomized read and write enables
- Randomized 32-bit write data
- FIFO drained after randomized stimulus

The testbench passed on all 3 seeds (1, 2, and 3).

## Numbers

### Timing

**DEPTH = 16 (W = 32)**

| Clock target | Setup slack | Estimated F_max | Timing met ? |
| -- | -- | -- | -- |
| 10.0 ns / 100 MHz | +6.093 ns | 256.0 MHz | ✅ |
| 5.0 ns / 200 MHz | +1.093 ns | 256.0 MHz | ✅ |
| 2.0 ns / 500 MHz | -1.907 ns | 256.0 MHz | ❌ |

**DEPTH = 512 (W = 32)**

| Clock target | Setup slack | Estimated F_max | Timing met ? |
| -- | -- | -- | -- |
| 10.0 ns / 100 MHz | +5.020 ns | 200.8 MHz | ✅ |
| 5.0 ns / 200 MHz | +0.020 ns | 200.8 MHz | ✅ |
| 2.0 ns / 500 MHz | -2.980 ns | 200.8 MHz | ❌ |

Note: These numbers are post-synthesis before placement and routing.

### Resources

**DEPTH = 16 (W = 32)**

| Resource | Number |
| -- | -- |
| FFs | 10 |
| LUTs | 79 |
| LUT as Logic | 55 |
| LUT as Memory | 24 |
| LUT as Distributed RAM | 24 |
| DSPs | 0 |
| BRAMs | 0 |

**DEPTH = 512 (W = 32)**

| Resource | Number |
| -- | -- |
| FFs | 36 |
| LUTs | 510 |
| LUT as Logic | 158 |
| LUT as Memory | 352 |
| LUT as Distributed RAM | 352 |
| DSPs | 0 |
| BRAMs | 0 |

## What I'd change next

- Explore a BRAM-compatible FIFO architecture with synchronous reads while preserving FWFT behavior.
- Compare resource utilization and timing against the current distributed RAM implementation.
