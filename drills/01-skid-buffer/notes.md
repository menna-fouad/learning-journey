### Drill 01 — Skid Buffer

## Goal

Build a two-slot skid buffer that breaks the combinational path from out_ready to in_ready and sustains one transfer per cycle after the first word reaches the output.

## Interface

W sets the data width and defaults to 8 bits. On the input side, the sender drives `in_valid` and `in_data`, and the buffer drives `in_ready`. On the output side, the buffer drives `out_valid` and `out_data`, and the receiver drives out_ready.

Each side transfers a word on a rising edge of clk when its valid and ready are both high. If a word stalls, its sender holds valid high and keeps the data stable until the transfer.

**Reset policy.** Reset is synchronous and active high during which the buffer clears both valid bits and discards any pending words. After that edge, `out_valid` is low and `in_ready` is high.

## Design

Slot 0 drives the output. Slot 1 holds an incoming word when slot 0 is stalled. Since in_ready = !valid[1], the buffer can decide whether to accept a word using its own registered state. When both slots are full and the receiver takes slot 0, slot 1 moves into slot 0 and its valid bit clears.

**Example dataflow**

| edge | sender (in) | receiver (out after the edge) | receiver took at this edge |
| -- | -- | -- | -- |
| 1 | valid=1 ready=1 data=AA | valid=1 ready=0 data=AA | - |
| 2 | valid=1 ready=1 data=BB | valid=1 ready=0 data=AA | - |
| 3 | valid=1 ready=0 data=CC | valid=1 ready=0 data=AA | - |
| 4 | valid=1 ready=0 data=CC | valid=1 ready=1 data=BB | AA |
| 5 | valid=1 ready=1 data=CC | valid=1 ready=1 data=CC | BB |
| 6 | valid=0 ready=1 data=CC | valid=0 ready=1 data=CC | CC |

- The receiver stalls on edges 2 and 3, so the buffer holds AA stable at its output.
- The buffer accepts data BB into the spare slot at edge 2.
- AA leaves at edge 4, so the buffer now has the spare slot empty and can accept CC at the next cycle.
- At edge 5, CC is accepted into the buffer at slot 0 since BB has also been accepted by the receiver at the same edge.
- At edge 6, CC leaves the buffer, so it no longer has any valid data to offer the receiver.

**Verification**: All 16 probability pairs passed with 10,000 transfers each. Reset while full passed. A deliberate bubble triggered the throughput assertion.

The design has a maximum throughput of 1 word per cycle when both the sender has a valid word and the receiver can accept a word every cycle.

## Numbers

### Timing

| Clock target | Setup slack | Estimated F_max | Timing met ? |
| -- | -- | -- | -- |
| 10.0 ns / 100 MHz | +7.576 ns | 412.5 MHz | ✅ |
| 5.0 ns / 200 MHz | +2.576 ns | 412.5 MHz | ✅ |
| 2.0 ns / 500 MHz | -0.424 ns | 412.5 MHz | ❌ |

Note: These numbers are post-synthesis with no routing delay.

### Resources

| Resource | Number |
| -- | -- |
| FFs | 18 |
| LUTs | 13 |
| DSPs | 0 |
| BRAMs | 0 |

## Bugs I hit

Slot 1's 1 valid bit not cleared after slot 1's data moved into slot 0 so `in_ready` stayed low and the buffer looked full when it wasn't.

## What I'd change

A potential change could be to compare area and timing with a two-entry FIFO that uses a read pointer.
