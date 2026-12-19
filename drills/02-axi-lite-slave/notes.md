# Drill 02: AXI4-Lite Slave

## Goal

Implement and verify a 32-bit AXI4-Lite slave with four memory-mapped registers, independent write address and data channels, and support for backpressure.

## Interface

### Register map

| Address | Register | Access | Behavior |
|---|---|---|---|
| 0x00 | CTRL | R/W | Bit 0: enable, bit 1: clear_counter (executes once but reads as zero), bits 31:2: storage |
| 0x04 | STATUS | RO | Reflects status_in (32-bit input, assumed synchronous to clk), sampled at the AR handshake |
| 0x08 | SCRATCH | R/W | General-purpose storage |
| 0x0C | COUNT | RO | Increments every cycle while enabled |

### Ports

```
module axi_lite_slave(
    input logic clk,
    input logic reset,

    // Write address channel (AW)
    input logic [4:0] awaddr,
    input logic [2:0] awprot,
    input logic awvalid,
    output logic awready,

    // Write data channel (W)
    input logic [31:0] wdata,
    input logic [3:0] wstrb,
    input logic wvalid,
    output logic wready,

    // Write response channel (B)
    output logic [1:0] bresp,
    output logic bvalid,
    input logic bready,

    // Read address channel (AR)
    input logic [4:0] araddr,
    input logic [2:0] arprot,
    input logic arvalid,
    output logic arready,

    // Read response channel (R)
    output logic [31:0] rdata,
    output logic [1:0] rresp,
    output logic rvalid,
    input logic rready,

    // External status
    input logic [31:0] status_in
);
```

## Design

### Design decisions

1. **Addressing:** Use a 5-bit byte address to allow unmapped addresses. The lowest two bits must be zero for word alignment. Unaligned and unmapped accesses return `SLVERR`. The address check comes first: an unaligned or unmapped write is dropped, and an unaligned or unmapped read returns `RDATA = 0`. Only aligned, mapped accesses reach the register-specific rules below.

2. **Write path:** AW and W payloads are captured independently in single-entry storage slots with registered occupancy flags. Each channel asserts READY when its corresponding slot is empty, no B response is pending, and reset is inactive. "No B response pending" means the registered BVALID flag is low, so READY stays low even in the cycle where BREADY accepts the response. The write executes on the rising edge at which both payloads become available, whether through previously buffered payloads or incoming handshakes on that same edge. Multiplexers select between buffered and incoming payloads. BVALID rises on that same edge.

3. **WSTRB:** SCRATCH supports individual byte-lane writes. CTRL only supports full-word writes (WSTRB = 4'b1111). Any other strobe pattern on a CTRL write returns SLVERR without modifying the register or triggering a clear.

4. **Read path:** one outstanding read. ARREADY is combinationally derived from the registered RVALID flag and reset, and is high only when no R response is pending and reset is inactive. RDATA and RRESP are captured at the AR handshake and held until RREADY. STATUS and COUNT are sampled at the AR handshake like any other register.

5. **Counter clearing:** clear_counter is a self-clearing command that resets COUNT once upon a successful CTRL write with bit 1 set. A successful write is one that is aligned, has a full strobe, and executes. A rejected CTRL write never clears the counter. Clearing takes precedence over incrementing. Bit 1 always reads back as zero.

6. **Counter updates:** Increments when enabled and holds when disabled. Enable takes effect on the edge after the CTRL write executes. A write with both enable and clear set resets COUNT to 0, then counting restarts.

7. **Simultaneous read/write:** If a read's AR handshake is on or before the write's execute edge, the old value is returned. If the AR handshake occurs after the write executes, the new value is returned.

8. **Read-only registers:** Writes to STATUS and COUNT are ignored and return OKAY, regardless of WSTRB.

9. **Responses:** Every write gets exactly one B response and every read gets exactly one R response, including errored accesses. Only OKAY and SLVERR are ever returned. Errored reads return RDATA = 0.

10. **Reset:** All internal memory-mapped registers, slot occupancy flags, and pending response flags and payloads (B/R) clear to zero on the rising edge while reset is asserted. Buffered AW and W payloads are not explicitly cleared, since clearing their occupancy flags invalidates them. All READY outputs are low while reset is asserted.

11. **Protection:** AWPROT and ARPROT are exposed through the interface but are not used by the slave.

## Verification

### Directed testbench

Directed tests cover:

- Reset behavior and initial register values.
- Full-word and partial-byte writes.
- Independent AW and W arrival (AW first, W first, and simultaneous arrival).
- Unaligned and unmapped address accesses.
- Write protection of read-only registers.
- Counter enable, disable, and clear behavior.
- B and R channel backpressure.
- STATUS sampling at the AR handshake.
- Concurrent reads and writes, including accesses to the same register on the same cycle.
- Reset with buffered write payloads or pending responses.

### Randomized testbench

A shared AXI4-Lite interface provides reusable BFM tasks
for both testbenches.

The randomized testbench generates 1000 writes and 1000 reads concurrently per seed, randomizing addresses, write data and byte strobes, status input, and delay between requests and responses as well as between transactions

A reference model maintains the expected register values and counter state. Four scoreboard queues track accepted AW and W payloads and expected B and R responses.

Seven concurrent assertions check payload and VALID stability across all five AXI channels during stalls, as well as the slave-specific READY restrictions.

Additional checks detect unexpected responses, incorrect number of transactions, incomplete transactions, and simulation timeouts.

The directed testbench and all 6000 randomized transactions across three seeds passed both locally and in GitHub Actions.

## Bugs I hit

Vivado could not resolve the AXI4-Lite package because it was not included in the synthesis sources. Moved the package into rtl/ and ensured it was compiled before modules that imported it.

## Numbers

### Timing

| Clock target | Setup slack | Estimated F_max | Timing met ? |
| -- | -- | -- | -- |
| 10.0 ns / 100 MHz | +6.093 ns | 256.0 MHz | ✅ |
| 5.0 ns / 200 MHz | +1.093 ns | 256.0 MHz | ✅ |
| 2.0 ns / 500 MHz | -1.907 ns | 256.0 MHz | ❌ |

Note: These numbers are post-synthesis with no routing delay.

### Resources

| Resource | Number |
| -- | -- |
| FFs | 174 |
| LUTs | 124 |
| DSPs | 0 |
| BRAMs | 0 |

8 CARRY 4s are also used likely for the 32-bit counter (`counter <= counter + 1`)

## What I'd change next

- Allow the slave to accept new requests while the previous response is being consumed, reducing the number of idle cycles between transactions.

- Support multiple outstanding transactions using deeper request and response buffers.
