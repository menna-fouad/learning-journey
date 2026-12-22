# AXI4 Burst Transactions

## 1. Burst attributes

| Attribute | Signals | Meaning |
|-----------|---------|---------|
| Address   | AxADDR  | The stating address of the transaction |
| Size      | AxSIZE  | Encodes the size of the beat (2^AxSIZE bytes) |
| Length    | AxLEN   | AxLEN encodes the number of beats (no. beats = AxLEN + 1) |
| Type      | AxBURST | Decides how to update the address after each beat |

## 2. Burst types

- FIXED: Each beat writes to or reads from the same starting address
- INCR: The address increments after each beat by 2^(AxSIZE) for aligned addresses (for unaligned addresses, the second beat starts at the next naturally aligned address)
- WRAP: The address increments and wraps around at the wrap boundary

## 3. Burst constraints

- 4KB boundary: A transaction must not cross a 4KB address boundary. If the requested data spans a 4KB boundary, the master must split the request into multiple transactions.
- Maximum transaction size: The maximum transaction size is 4KB (4096 bytes). The Max_Transaction_Bytes property can impose a smaller maximum size and corresponding address boundary.
- Early termination: Early termination is not possible. For writes, the master can simply set the write strobe (wstrb) to 0s, and can simply discard subsequent reads. However, all remaining beats must still complete their handshakes.

## 4. Data transfers and byte lanes

- Physical bus width vs. transfer size: The physical bus width is the maximum amount of data that can be transferred in a single beat while the transfer size is how much data is actually transferred in a particular bear. The transfer size must not exceed the physical bus width (2^AxSIZE <= BUS_WIDTH/8 where BUS_WIDTH is in bits)
- Aligned vs. unaligned transfers: A starting address is aligned if it is a multiple of the transfer size. For unaligned INCR bursts, the first beat transfers fewer permitted bytes, and the second beat starts at the next naturally aligned address.
- Narrow transfers: A narrow transfer occurs when the transfer size is smaller than the physical bus width. The address and transfer size determine which byte lanes are used for each beat.
- WSTRB: Each bit corresponds to one byte lane of WDATA and indicates whether that byte should be written. WSTRB must not enable bytes outside the permitted byte lanes. If all strobes are 0, no data is written, but the beat still counts.
- WLAST and RLAST: WLAST is asserted by the master on the final write beat, while RLAST is asserted by the slave on the final read beat. Both must remain stable alongside their respective data and VALID signals until the handshake occurs.

## 5. Transaction responses

| Encoding | Response | Meaning |
|----------|----------|---------|
| 00       | OKAY     | The transaction was completed successfully |
| 01       | EXOKAY   | The exclusive access was completed successfully |
| 10       | SLVERR   | The request reached the peripheral, but the slave reported an error |
| 11       | DECERR   | The request could not be mapped to a peripheral |

- BRESP vs. RRESP: BRESP indicates the response for a write request while RRESP indicates the response for a read request.
- Error handling:

## 6. Worked example: Burst splitting

Given:
- Starting address: 0x0FF0
- Total transfer size: 160 bytes
- Bytes per beat: 4
- Maximum burst length: 16 beats
- Burst type: INCR

| Burst | ARADDR | Beats | ARLEN | Bytes | Bytes Remaining | Reason |
|-------|--------|-------|-------|-------|-----------------|--------|
| 1     | 0x0FF0 | 4     | 3     | 16    | 144             | Ends at 4KB boundary |
| 2     | 0x1000 | 16    | 15    | 64    | 80              | Maximum burst length |
| 3     | 0x1040 | 16    | 15    | 64    | 16              | Maximum burst length |
| 4     | 0x1080 | 4     | 3     | 16    | 0               | No more bytes left to transfer |

For aligned transfers:

- Beats remaining = Bytes remaining / Bytes per beat
- Beats until 4KB boundary = (4096 - (Address % 4096)) / Bytes per beat
- Burst length = min(Beats remaining, Maximum burst length, Beats until 4KB boundary)
- AxLEN = Burst length - 1
- Next address = Current address + Burst length * Bytes per beat

## 7. Implications for DMA design

- Burst generation: The DMA will use INCR bursts for both reads and writes. Burst lengths must be calculated based on the remaining data, the configured maximum burst length (16 beats by default), and the next 4KB boundary. WLAST must be asserted on the final write beat.

- Backpressure: A FIFO will buffer data between the read and write engines. The DMA must control RREADY based on available FIFO space and WVALID based on available data. Data, control signals, and beat counters must remain stable during stalled transfers.

- Error handling: The DMA must check RRESP on every read handshake and BRESP on every write response handshake. If an error occurs, the DMA must complete outstanding transactions without terminating them early and report the error through its status registers.

- Byte alignment support: Version A will support arbitrary byte counts and unaligned source and destination addresses, provided both addresses have the same byte offset within a word. Dynamic WSTRB generation will prevent unwanted bytes from being overwritten. Version B may support different source and destination alignments through additional data realignment logic.