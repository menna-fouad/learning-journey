# DMA Notes

## 1. AMD AXI DMA (PG021)

The AMD AXI DMA provides high-bandwidth data movement between
AXI4 memory-mapped and AXI4-Stream interfaces without requiring
the processor to move the data itself.

It consists of two independent channels:

| Channel | Direction | AXI4-MM channels |
|--|--|--|
| MM2S | Memory-mapped to stream | AR, R |
| S2MM | Stream to memory-mapped | AW, W, B |

The MM2S and S2MM channels can operate concurrently.

AXI4-MM is used to access addressable memory, whereas AXI4-Stream
transfers data between components without specifying addresses.
Both interfaces use the valid/ready handshake.

## 2. Modes of operation

### Simple mode

The processor configures the DMA through AXI4-Lite registers,
specifying the memory address, transfer length and control
information.

Each transfer must be configured individually by the processor.

### Scatter-gather mode

Instead of configuring each transfer individually, the processor
creates descriptors in memory.

A descriptor is a data structure containing information about
a transfer, such as:

- Buffer address.
- Transfer length.
- Control information.
- Status information.
- Address of the next descriptor.

The DMA fetches and processes descriptors independently,
reducing processor intervention and allowing transfers between
non-contiguous memory regions.

Our initial DMA uses simple register-based configuration and
does not implement descriptor fetching.

## 3. Register map

The AMD AXI DMA exposes its control and status registers through
an AXI4-Lite slave interface.

| Register | Offset | Description |
|--|--|--|
| MM2S_DMACR | 0x00 | MM2S control |
| MM2S_DMASR | 0x04 | MM2S status |
| MM2S_SA | 0x18 | Source address |
| MM2S_SA_MSB | 0x1C | Upper 32 bits of source address |
| MM2S_LENGTH | 0x28 | MM2S transfer length in bytes |
| S2MM_DMACR | 0x30 | S2MM control |
| S2MM_DMASR | 0x34 | S2MM status |
| S2MM_DA | 0x48 | Destination address |
| S2MM_DA_MSB | 0x4C | Upper 32 bits of destination address |
| S2MM_LENGTH | 0x58 | S2MM transfer length in bytes |

The gaps between the registers accommodate additional registers,
including scatter-gather registers.

The flagship DMA will retain these offsets where applicable
to simplify comparison with the AMD AXI DMA.

The control registers configure channel operation, reset and
interrupt enables. The status registers expose channel state,
errors and interrupt status.

Interrupts allow the processor to detect completion or errors
without continuously polling the DMA.

## 4. Data Realignment Engine (DRE)

The DRE allows the DMA to support unaligned memory addresses
by realigning bytes between the memory-mapped and streaming
interfaces.

For a memory-to-memory DMA, there are three levels of alignment
support:

- Level 1: aligned source, destination and transfer length.
- Level 2: unaligned transfers where the source and destination
  have the same byte offset within a beat.
- Level 3: arbitrary source and destination alignment.

For a 32-bit data bus, Level 2 requires:

    src_addr[1:0] == dst_addr[1:0]

Level 2 requires handling partial first and last beats but
does not require shifting bytes across beats.

Level 3 requires additional realignment logic.

The initial implementation will use Level 1, with Level 2
planned as an extension.

## 5. Data widths

The memory-mapped and streaming interfaces do not necessarily
have the same data width.

Supporting different widths requires packing or unpacking
data between the interfaces.

Initially, both interfaces will use the same data width
to avoid introducing width conversion logic.

## 6. Outstanding transactions

AXI4 allows multiple transactions to be outstanding at once.

Issuing additional requests before previous transactions
complete allows the DMA to hide memory latency and improve
throughput.

Transaction IDs can be used to distinguish transactions
and support out-of-order completion across different IDs.

The initial DMA will use a single ID and allow one outstanding
burst per engine. The read and write engines can still operate
concurrently.

Multiple outstanding transactions will be considered as a
future performance optimization.

## 7. Memory-to-memory DMA

Unlike the AMD AXI DMA, which transfers data between
memory-mapped and streaming interfaces, Drill 04 transfers
data between two memory regions.

    AXI4 memory
         |
       AR/R
         |
    Read engine
         |
        FIFO
         |
    Write engine
         |
      AW/W/B
         |
    AXI4 memory

The read engine fetches data from the source address and pushes it into the FIFO.

The write engine consumes data from the FIFO and writes it to the destination address.

The FIFO decouples the two engines, allowing reads and writes to overlap despite differences in latency and backpressure.
