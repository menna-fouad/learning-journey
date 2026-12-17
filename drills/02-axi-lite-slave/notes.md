# Drill 02: AXI4-Lite Slave

## Goal

Implement and verify a 32-bit AXI4-Lite slave with four memory-mapped registers, independent write address and data channels, and support for backpressure.

## Interface

### Register map

| Address | Register | Access | Behavior |
|---|---|---|---|
| 0x00 | CTRL | R/W | Bit 0: enable, bit 1: clear_counter, bits 31:2: storage |
| 0x04 | STATUS | RO | Reflects status_in (32-bit input, assumed synchronous to clk), sampled at the AR handshake |
| 0x08 | SCRATCH | R/W | General-purpose storage |
| 0x0C | COUNT | RO | Increments every cycle while enabled |

### Ports

TODO

## Design

### Design decisions

1. **Addressing:** Use a 5-bit byte address to allow unmapped addresses. The lowest two bits must be zero for word alignment. Unaligned and unmapped accesses return `SLVERR`. The address check comes first: an unaligned or unmapped write is dropped, and an unaligned or unmapped read returns `RDATA = 0`. Only aligned, mapped accesses reach the register-specific rules below.

2. **Write path:** AW and W payloads are captured independently in single-entry storage slots with registered occupancy flags. Each channel asserts READY when its corresponding slot is empty and no B response is pending. "No B response pending" means the registered BVALID flag is low, so READY stays low even in the cycle where BREADY accepts the response. The write executes on the rising edge at which both payloads become available, whether through previously buffered payloads or incoming handshakes on that same edge. Multiplexers select between buffered and incoming payloads. BVALID rises on that same edge.

3. **WSTRB:** SCRATCH supports individual byte-lane writes. CTRL only supports full-word writes (WSTRB = 4'b1111). Any other strobe pattern on a CTRL write returns SLVERR without modifying the register or triggering a clear.

4. **Read path:** one outstanding read. ARREADY is a registered flag, high only when no R is pending. RDATA and RRESP are captured at the AR handshake and held until RREADY. STATUS and COUNT are sampled at the AR handshake like any other register.

5. **Counter clearing:** clear_counter is a self-clearing command that resets COUNT once upon a successful CTRL write with bit 1 set. A successful write is one that is aligned, has a full strobe, and executes. A rejected CTRL write never clears the counter. Clearing takes precedence over incrementing. Bit 1 always reads back as zero.

6. **Counter updates:** Increments when enabled and holds when disabled. Enable takes effect on the edge after the CTRL write executes. A write with both enable and clear set resets COUNT to 0, then counting restarts.

7. **Simultaneous read/write:** If a read's AR handshake is on or before the write's execute edge, the old value is returned. If the AR handshake occurs after the write executes, the new value is returned.

8. **Read-only registers:** Writes to STATUS and COUNT are ignored and return OKAY, regardless of WSTRB.

9. **Responses:** Every write gets exactly one B response and every read gets exactly one R response, including errored accesses. Only OKAY and SLVERR are ever returned. Errored reads return RDATA = 0.

10. **Reset:** All registers clear to 0, slots and pending responses (B/R) clear, and all READY outputs are low while reset is asserted.

## Verification

TODO

## Bugs I hit

TODO

## Numbers

TODO

## What I'd change next

TODO
