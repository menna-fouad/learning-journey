# learning-journey

A learning repo for hardware design (RTL and computer architecture). Each design comes with a testbench, synthesis results, and notes on what I learned building it.

## Drills

| # | Drill | What it is | Verification | Synthesis (xc7a100t, synth-only) | Notes |
|---|---|---|---|---|---|
| 00 | getting-started | Registered pass-through, tooling check | Self-checking TB | 0 LUTs, 8 FFs | - |
| 01 | skid-buffer | Two-slot skid buffer with registered `in_ready`, full throughput | Self-checking TB, scoreboard and protocol monitor, 16 stall-probability pairs × 10,000 transfers, seeds 1-3 | 13 LUTs, 18 FFs, F_max ~ 412.5 MHz | [README](drills/01-skid-buffer/README.md) |
| 02 | axi-lite-slave | 32-bit AXI4-Lite slave with four memory-mapped registers, independent AW/W buffering, and skid buffer variant | Directed and randomized self-checking TBs, reference model, scoreboard, 7 protocol assertions | 124 LUTs, 174 FFs, F_max ~ 256.0 MHz | [README](drills/02-axi-lite-slave/README.md) |
| 03 | sync-fifo | Parameterizable FWFT synchronous FIFO with empty bypass and simultaneous transfers at all occupancy levels | Directed and randomized self-checking TB, queue reference model, 10,000 randomized cycles, seeds 1-3 | 79 LUTs, 10 FFs, F_max ~ 256.0 MHz (W=32, DEPTH=16) | [README](drills/03-sync-fifo/README.md) |
| 04 | dma | 32-bit AXI4 memory-to-memory DMA with concurrent read/write engines, automatic 4 KB burst splitting, matching-offset unaligned transfers, and AXI4-Lite control | Directed and randomized self-checking TBs, randomized memory latency, error injection, end-to-end scoreboard, dedicated performance TB | 967 LUTs, 545 FFs, F_max ~ 112.1 MHz | [README](drills/04-dma/README.md), [performance](drills/04-dma/performance.md) |

## Reusable verification components

- [AXI4 memory model](common/tb/README.md): parameterizable simulation-only AXI4 slave supporting burst transfers, multiple outstanding transactions, randomized latency and error injection.
