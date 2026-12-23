# AXI4 Memory Model

A reusable, simulation-only AXI4 memory model for verifying AXI4 masters, particularly DMA engines.

## Supported features

- Parameterizable address width, data width, ID width and memory capacity.
- INCR bursts of 1–256 beats.
- Narrow and unaligned transfers.
- Partial and zero WSTRB.
- Multiple outstanding read and write transactions.
- Concurrent reads and writes.
- Randomized ready and response delays.
- Configurable error injection and out-of-bounds access detection.
- AXI channel stability assertions and protocol checks.

## Parameters

| Parameter | Default | Description |
|--|--|--|
| ADDR_W | 32 | Address width |
| DATA_W | 32 | Data width |
| ID_W | 4 | Transaction ID width |
| MEM_BYTES | 65536 | Memory capacity in bytes |
| MAX_RD_OUTSTANDING | 4 | Maximum outstanding reads |
| MAX_WR_OUTSTANDING | 4 | Maximum outstanding writes |
| MAX_READY_DELAY | 0 | Maximum ready delay in cycles |
| MAX_RESP_DELAY | 0 | Maximum response delay in cycles |
| ERR_ENABLE | 0 | Enable error injection |
| ERR_LO | 0 | Lower error address |
| ERR_HI | 0 | Upper error address (inclusive) |

## Design decisions

- Byte-addressable, little-endian memory.
- Memory is initialized to zero and preserved across resets.
- Read and write transactions are processed in FIFO order.
- Outstanding capacity is released upon the B or final R handshake.
- Erroneous write beats are discarded and the burst returns SLVERR.
- Erroneous read beats return zero data and SLVERR.
- Bursts complete even if an access error occurs.

## Backdoor access

- `peek_byte(addr)`
- `poke_byte(addr, data)`
- `peek_word(addr)`
- `poke_word(addr, data)`
- `fill_random(addr, num_bytes)`

## Limitations

- Simulation-only.
- No FIXED or WRAP bursts.
- No read data interleaving.
- Concurrent reads and writes to overlapping addresses have undefined behavior.

## Verification

Directed, self-checking tests cover supported transfers, outstanding transactions, backpressure, read throughput and error handling.

All four combinations of randomized latency and error injection pass. Dedicated negative tests for protocol violations are deferred.

## Usage

Run a single configuration:

```bash
make sim RANDOM_LATENCY=1 ERR_ENABLE=1 SEED=1
```

Run all four configurations:

```bash
make test
```

The regression is also included in `scripts/run_all.sh` and CI.