# Drill 04 — AXI4 DMA

## Design requirements

- Memory-to-memory DMA with independent read and write engines.
- AXI4-Lite slave interface for configuration and status.
- 32-bit AXI4 memory-mapped master interface.
- Support INCR bursts with parameterizable maximum burst length (1–256 beats).
- Automatic burst splitting at 4 KB boundaries.
- Support arbitrary byte lengths and matching source/destination byte offsets.
- Parameterizable FIFO depth.
- Concurrent read and write operations.
- Error detection and interrupt generation.
- Target clock frequency of 100 MHz.

## Architecture

| Module | Function |
| -- | -- |
| dma_pkg | Burst planning and byte strobe calculation |
| dma_regs | AXI4-Lite configuration and status registers |
| dma_read_engine | AXI4 read transactions and stream generation |
| dma_write_engine | Stream consumption and AXI4 write transactions |
| sync_fifo | Buffering between read and write engines |
| dma_top | Integration of all components |

## Design Decisions

### Burst planning

- Burst length is determined by the remaining transfer length, maximum burst length, and distance to the next 4 KB boundary.
- Read and write engines plan bursts independently to accommodate different source and destination boundaries.
- Byte and beat candidates are calculated in parallel to reduce combinational delay.
- Full-width AXI4 transfers are used, with WSTRB masking unused bytes in the first and last beats.

### Read and write engines

- The read engine supports one outstanding read burst.
- The write engine issues the next write address after completing the current data burst without waiting for its write response.
- Outstanding write responses are tracked to determine transfer completion.
- Read and write engines operate concurrently through a shared FIFO.
- Backpressure is propagated through the FIFO without requiring space for an entire burst before issuing a request.

### Buffering

- Reuses the FWFT synchronous FIFO implemented in Drill 03.
- Each FIFO entry contains 32 data bits and one error bit.
- Direct bypass when empty avoids unnecessary buffering latency.
- Simultaneous transfers when full allow continuous data movement.

### Register interface

The register map is based on the AMD AXI DMA register offsets.

| Register | Offset | Function |
| -- | -- | -- |
| DMACR | 0x00 | Control and interrupt enables |
| DMASR | 0x04 | Status, errors, and interrupt flags |
| SA | 0x18 | Source address |
| LENGTH | 0x28 | Transfer length in bytes |
| DA | 0x48 | Destination address |

- Writing a valid nonzero LENGTH initiates a transfer.
- Invalid commands are rejected with SLVERR.
- Interrupt flags are sticky and cleared using write-one-to-clear semantics.
- Software reset is deferred until the active transfer completes.

### Error handling

- Non-OKAY read and write responses set sticky error flags.
- Erroneous read beats are forwarded with an error bit to preserve stream alignment.
- The write engine sets WSTRB to zero for erroneous read beats.
- Transfers continue after memory access errors and report completion and error status independently.

### Constraints and trade-offs

- Source and destination addresses must have matching byte offsets.
- Overlapping source and destination memory regions are unsupported.
- Only full-width INCR bursts are supported.
- Single outstanding read burst limits latency hiding.
- The write response counter assumes no more than seven outstanding write transactions.
- No scatter-gather or arbitrary byte realignment support.
- Register map is inspired by AMD AXI DMA but is not fully compatible.

## Verification

### Memory model

A reusable behavioral AXI4 memory model was implemented to support:

- Aligned, unaligned, narrow, and full-width transfers.
- Multiple outstanding transactions.
- Independent read and write channels.
- Randomized READY and response delays.
- Configurable memory access errors.
- Backdoor memory initialization and inspection.
- Protocol checks and payload stability assertions.

### Directed tests

Directed tests cover:

- Burst planning and 4 KB boundary splitting.
- Aligned and unaligned transfers.
- Partial first and last beats.
- Register access and invalid commands.
- Read and write backpressure.
- Memory access errors.
- Interrupt generation and clearing.
- Deferred software reset.
- End-to-end data integrity and preservation of surrounding bytes.

### Randomized tests

The read engine, write engine, and integrated DMA were each tested with 100 randomized transfers per configuration.

| Random latency | Error injection | Result |
| -- | -- | -- |
| Disabled | Disabled | PASS |
| Disabled | Enabled | PASS |
| Enabled | Disabled | PASS |
| Enabled | Enabled | PASS |

All regression tests pass after timing optimization.

### Performance tests

A dedicated performance testbench measures:

- Transfer latency, bandwidth, and bandwidth efficiency.
- AXI4 channel utilization, handshakes, stalls, and wait cycles.
- Average burst length.
- FIFO occupancy and backpressure.

Experiments evaluate transfer size, burst length, address alignment, FIFO depth, and randomized memory latency.

## Numbers

### Timing

| Metric | Original | Optimized |
| ------ | -------- | --------- |
| Target period | 10 ns | 10 ns |
| WNS | −0.104 ns | +1.078 ns |
| Estimated Fmax | 99.0 MHz | 112.1 MHz |
| Timing | FAIL | PASS |

Calculating byte and beat candidates in parallel eliminates the combinational dependency of beats on burst_bytes, improving estimated Fmax by 13.2% without adding pipeline stages or transfer latency. All regression tests pass after the optimization.

Note: These numbers are post-synthesis before placement and routing.

### Resources

| Resource | Number |
| -- | -- |
| FFs | 545 |
| LUTs | 967 |
| LUT as Logic | 943 |
| LUT as Memory | 24 |
| LUT as Distributed RAM | 24 |
| DSPs | 0 |
| BRAMs | 0 |

### Performance

**MAX_BURST = 16, FIFO_DEPTH = 16 (16 KiB aligned transfer)**

| Memory condition | Bandwidth | Efficiency |
| -- | -- | -- |
| Ideal | 376.30 MB/s | 94.07% |
| Random latency | 108.57 MB/s | 27.14% |

**MAX_BURST = 256, FIFO_DEPTH = 16 (16 KiB aligned transfer)**

| Memory condition | Bandwidth | Efficiency |
| -- | -- | -- |
| Ideal | 398.25 MB/s | 99.56% |
| Random latency | 111.39 MB/s | 27.85% |

Note: Bandwidth is measured using a behavioral AXI4 memory model at 100 MHz, with a theoretical maximum of 400 MB/s.

See [Performance Analysis](performance.md) for detailed experiments, bottleneck analysis, and roofline analysis.

## What I'd change next

- Support multiple outstanding read bursts to improve latency hiding.
- Add byte realignment for arbitrary source and destination offsets.
- Parameterize AXI4 data width.
- Implement scatter-gather DMA using memory-resident descriptors.
- Integrate the DMA with a systolic array accelerator and physical DDR memory.
- Compare performance against AMD DMA IP.