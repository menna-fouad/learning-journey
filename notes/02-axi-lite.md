# AXI4-Lite Notes

## 1. Channels and dependencies

| Channel | Source → sink | Payload signals | When can the source assert VALID? |
|--|--|--|--|
| AW | master → slave | AWADDR, AWPROT | When the master has a valid write address to present |
| W  | master → slave | WDATA, WSTRB | When the master has valid data to write |
| B  | slave → master | BRESP | When the slave processed the write response and has a valid response after both AW and W handshakes have occured |
| AR | master → slave | ARADDR, ARPROT | When the master needs to read a register from the slave |
| R  | slave → master | RDATA, RRESP | When the slave receives and processes a read request |

Handshake rule shared by all five channels: Data is transferred between source and sink on a rising edge where both the valid and ready signals are high

## 2. Response codes

| Encoding | Name | Meaning | Used in AXI4-Lite? |
|--|--|--|--|
| 00 | OKAY | The access was successful | ✅ |
| 01 | EXOKAY | - | ❌ |
| 10 | SLVERR | The request reached the peripheral, but an error occurred | ✅ |
| 11 | DECERR | The address could not be routed to a peripheral | ✅ |

## 3. Recall questions

1. Who drives VALID, READY, and the payload on each channel?

The VALID and payload are driven by the source and the READY signal is driven by the sink. The source and sink for each channel is defined above.

2. What does AXI4-Lite remove from full AXI4, and what does that mean for one transaction?

Lite drops:
- AxLEN, AxSIZE, AxBURST
- AxLOCK, AxCACHE, AxQOS, AxREGION
- WLAST and RLAST
- all ID signals (AWID, BID, ARID, RID)

Each AXI4-Lite transaction accesses one address and transfers one data beat at the full bus width.

3. What data widths are allowed? How does WSTRB work at each width?

32-bit and 64-bit words are allowed in AXI4-lite. WSTRB is the byte enable for each word so 4 byte enables are required for 32-bit words while 8 byte enables are required for 64-bit words. The WSTRB controls which bytes get updated and can be all 0s, and the register still honors the strobe by not updating any byte and still returning a response on the B channel.

4. Why is Lite a subset of AXI4, and when is conversion needed?

It's a subset because the channels in addition to the handshake and dependency dependency rules are identical to full AXI4. A Lite master master already issues single-beat requests that a compatible full AXI slave can handle with the omitted signals given suitable defaults. A Lite slave to a full AXI master needs an interconnect that splits bursts into single-beat addresses and handles request IDs.

5. If a read and a write to the same address overlap, what ordering is guaranteed?

There is no guaranteed order since the channels are independent. If the master needs to read back the updated value, it should wait for the successful B handshake, then issue AR.

## Timing Diagrams

**W-three-cycles-early write**

| edge | AW | W | BVALID | what happened? |
| -- | -- | -- | -- | -- |
| 1 | AWVALID = 0 AWREADY = 0 | WVALID = 1 WREADY = 1 | 0 | Write handshake happened so write data got accepted by slave |
| 2 | AWVALID = 0 AWREADY = 1 | WVALID = 0 WREADY = 0 | 0 | Idle, waiting on AW handshake |
| 3 | AWVALID = 1 AWREADY = 0 | WVALID = 0 WREADY = 0 | 0 | Idle, waiting on AW handshake |
| 4 | AWVALID = 1 AWREADY = 1 | WVALID = 0 WREADY = 0 | 0 | AW handshake accepted |
| 5 | AWVALID = 0 AWREADY = 1 | WVALID = 0 WREADY = 1 | 1 | The next edge after both handshakes occurred is the earliest BVALID can be asserted |

**A read stalled by RREADY**

| edge | AR | R | BVALID | what happened? |
| -- | -- | -- | -- | -- |
| 1 | ARVALID = 1 ARREADY = 1 | RVALID = 0 RREADY = 0 | 0 | Read address handshake occurred, read data needs time to be sent back |
| 2 | ARVALID = 0 ARREADY = 1 | RVALID = 1 RREADY = 0 | 0 | Idle, waiting on AR handshake |
| 3 | ARVALID = 0 ARREADY = 1 | RVALID = 1 RREADY = 0 | 0 | Idle, waiting on AR handshake |
| 4 | ARVALID = 0 ARREADY = 1 | RVALID = 1 RREADY = 0 | 0 | Idle, waiting on AR handshake |
| 5 | ARVALID = 0 ARREADY = 1 | RVALID = 1 RREADY = 1 | 0 | AR handshake occurred, request read data sent back to master |
