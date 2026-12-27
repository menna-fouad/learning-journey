# DMA Performance Analysis

## 1. Transfer size sweep

### Experimental configuration

- Clock frequency: 100 MHz.
- Data width: 32 bits.
- Maximum burst length: 16 beats.
- FIFO depth: 16.
- Random memory latency disabled.
- Error injection disabled.
- Aligned source and destination addresses.

The theoretical maximum bandwidth is 400 MB/s.

### Results

| Transfer size (B) | Beats | Bursts | Cycles | Bandwidth (MB/s) | Efficiency (%) |
| -- | -- | -- | -- | -- | -- |
| 64 | 16 | 1 | 19 | 336.84 | 84.21 |
| 256 | 64 | 4 | 70 | 365.71 | 91.43 |
| 1024 | 256 | 16 | 274 | 373.72 | 93.43 |
| 4096 | 1024 | 64 | 1090 | 375.78 | 93.94 |
| 16384 | 4096 | 256 | 4354 | 376.30 | 94.07 |

### Analysis

The number of cycles required to complete a transfer under the tested conditions can be expressed as:

`cycles = num_beats + num_bursts + 2`

- Each beat requires one cycle since the read and write engines operate concurrently.
- Each burst incurs one additional cycle of overhead.
- There are two fixed overhead cycles per transfer, independent of the transfer size.

As the transfer size increases, the number of beats and bursts increase proportionally, but the fixed overhead remains constant.

For example, increasing the transfer size from 64 B to 256 B quadruples the number of beats and bursts. However, the total number of cycles increases from 19 to 70 rather than 76 since the fixed overhead does not quadruple.

Therefore, the amount of data transferred increases at a greater rate than the number of cycles required to transfer it, resulting in an increase in bandwidth and bandwidth efficiency.

The exact RTL events responsible for the two fixed overhead cycles have not been confirmed through waveform analysis.

As the transfer size increases, the fixed overhead becomes negligible, but the overhead between bursts remains. Since the AR and AW handshakes overlap under ideal conditions, each burst incurs one additional cycle rather than two.

With a burst length of 16 beats, 17 cycles are required per burst in steady state. Therefore, the bandwidth approaches 400 * (16/17) = 376.47 MB/s, corresponding to an efficiency of 94.12%.

## 2. Burst length sweep

### Experimental configuration

- Transfer size: 16384 B.
- Maximum burst lengths: 4, 16, 64 and 256 beats.
- FIFO depth: 16.
- Random memory latency disabled.
- Error injection disabled.
- Aligned source and destination addresses.

### Results

| Maximum burst length | Beats | Bursts | Cycles | Bandwidth (MB/s) | Efficiency (%) |
| -- | -- | -- | -- | -- | -- |
| 4 | 4096 | 1024 | 5122 | 319.88 | 79.97 |
| 16 | 4096 | 256 | 4354 | 376.30 | 94.07 |
| 64 | 4096 | 64 | 4162 | 393.66 | 98.41 |
| 256 | 4096 | 16 | 4114 | 398.25 | 99.56 |

### Analysis

As the maximum burst length increases, the number of bursts required to complete the transfer decreases while the total number of beats remains constant. This reduces the total inter-burst overhead and therefore increases bandwidth.

However, increasing the maximum burst length results in diminishing returns.

| Change in burst length | Overhead cycles eliminated | Bandwidth improvement (MB/s) |
| -- | -- | -- |
| 4 to 16 | 768 | 56.42 |
| 16 to 64 | 192 | 17.36 |
| 64 to 256 | 48 | 4.59 |

Although quadrupling the maximum burst length reduces the number of bursts by 75% in each case, the absolute number of overhead cycles eliminated decreases.

Increasing the maximum burst length from 64 to 256 only results in a bandwidth improvement of 1.17%.

### Trade-offs

- Longer bursts may increase memory access latency for other masters sharing the same memory interface.
- Longer write bursts increase the time before a write response can be generated.
- Some architectures may require larger buffers to accommodate longer bursts. However, the DMA supports backpressure and does not require an entire burst to fit in the FIFO.

Under the tested ideal memory conditions, increasing the maximum burst length improves bandwidth without any observed performance disadvantages. The effects of memory contention between multiple masters were not evaluated.

## 3. Aligned vs. unaligned transfers

### Experimental configuration

- Transfer size: 16384 B.
- Maximum burst length: 16 beats.
- FIFO depth: 16.
- Random memory latency disabled.
- Error injection disabled.
- Matching source and destination address offsets.

### Results

| Address offset (B) | Beats | Bursts | Cycles | Bandwidth (MB/s) | Efficiency (%) | Bus utilization (%) |
| -- | -- | -- | -- | -- | -- | -- |
| 0 | 4096 | 256 | 4354 | 376.30 | 94.07 | 94.07 |
| 1 | 4097 | 257 | 4356 | 376.12 | 94.03 | 94.05 |
| 2 | 4097 | 257 | 4356 | 376.12 | 94.03 | 94.05 |
| 3 | 4097 | 257 | 4356 | 376.12 | 94.03 | 94.05 |

### Analysis

Unaligned transfers require an additional beat since the first and last beats only contain a subset of the requested bytes.

Since the aligned transfer occupies four complete 4 KiB regions, introducing a nonzero address offset causes the transfer to require an additional burst.

Therefore, unaligned transfers incur two additional cycles: one for the additional beat and one for the additional burst.

Unlike aligned transfers, bus utilization and bandwidth efficiency are not equal. Bus utilization accounts for successful data handshakes regardless of the number of useful bytes in each beat, whereas bandwidth efficiency only accounts for the requested bytes transferred.

Under the tested conditions, unaligned transfers result in a bandwidth reduction of approximately 0.05%. This penalty is specific to the tested transfer size and matching address offsets.

## 4. Impact of random memory latency

### Experimental configuration

- Transfer size: 16384 B.
- Maximum burst length: 16 beats.
- FIFO depth: 16.
- Random READY and response delays: 0-5 cycles.
- Error injection disabled.
- Aligned source and destination addresses.

### Results

| Metric | Ideal latency | Random latency |
| -- | -- | -- |
| Cycles | 4354 | 15091 |
| Bandwidth (MB/s) | 376.30 | 108.57 |
| Efficiency (%) | 94.07 | 27.14 |
| R stalls | 0 | 362 |
| W stalls | 0 | 10381 |
| R wait cycles | 0 | 9728 |
| W wait cycles | 0 | 117 |

### Analysis

Introducing random memory latency results in a bandwidth reduction of approximately 71.15%.

The high number of R wait cycles and W stall cycles indicates that the primary bottleneck is the rate at which the memory model provides and accepts data.

Although the DMA could be further optimized by overlapping address requests with preceding data bursts, eliminating inter-burst overhead alone would have a relatively small impact compared to the overhead introduced by memory latency.

## 5. FIFO depth sweep

### Experimental configuration

- Transfer size: 16384 B.
- Maximum burst length: 16 beats.
- FIFO depths: 4, 16 and 64 entries.
- Random READY and response delays: 0-5 cycles.
- Error injection disabled.
- Aligned source and destination addresses.

### Results

| FIFO depth | Cycles | Bandwidth (MB/s) | Efficiency (%) | R stalls | W wait cycles | Maximum occupancy |
| -- | -- | -- | -- | -- | -- | -- |
| 4 | 15519 | 105.57 | 26.39 | 660 | 734 | 4 |
| 16 | 15091 | 108.57 | 27.14 | 362 | 117 | 16 |
| 64 | 14915 | 109.85 | 27.46 | 27 | 39 | 64 |

### Analysis

Increasing the FIFO depth allows the read engine to continue receiving data for longer while the write engine is stalled. This reduces the backpressure applied to the R channel.

Increasing the FIFO depth from 16 to 64 reduces the number of R stall cycles by approximately 92.54%. However, bandwidth only increases by 1.18%.

Although a larger FIFO improves the decoupling of the read and write engines, it does not increase the rate at which the memory model provides or accepts data.

A FIFO depth of 16 therefore provides a reasonable compromise between storage requirements and bandwidth under the tested conditions. However, only one random seed was used per configuration, further testing would be required to determine the optimal FIFO depth across different memory latency patterns.

## 6. Burst length sweep under random latency

### Experimental configuration

- Transfer size: 16384 B.
- Maximum burst lengths: 4, 16, 64 and 256 beats.
- FIFO depth: 16.
- Random READY and response delays: 0-5 cycles.
- Error injection disabled.
- Aligned source and destination addresses.

### Results

| Maximum burst length | Cycles | Bandwidth (MB/s) | Efficiency (%) | Ideal bandwidth (MB/s) |
| -- | -- | -- | -- | -- |
| 4 | 16088 | 101.84 | 25.46 | 319.88 |
| 16 | 15091 | 108.57 | 27.14 | 376.30 |
| 64 | 14787 | 110.80 | 27.70 | 393.66 |
| 256 | 14709 | 111.39 | 27.85 | 398.25 |

### Analysis

Increasing the maximum burst length from 4 to 256 results in a bandwidth improvement of 9.38% under random memory latency compared to 24.50% under ideal memory conditions.

Increasing the burst length reduces inter-burst overhead but does not reduce the delays between individual data beats introduced by the memory model.

Since memory latency accounts for a larger proportion of the total transfer time, reducing inter-burst overhead has a smaller relative impact on bandwidth.

These results are based on a single random seed per configuration.

## 7. Roofline Analysis

The roofline model provides an upper bound on achievable computational throughput based on compute capacity and memory bandwidth.

$$
P = \min(P_{\text{peak}}, P_{\text{memory}})
$$

Arithmetic intensity (I) is the number of arithmetic operations performed per byte transferred to or from external memory. Multiplying it by memory bandwidth gives the memory-limited computational throughput:

$$
P_{\text{memory}} = BW \times I
$$

The ridge point occurs when the memory-limited throughput equals peak compute throughput:

$$
I_{\text{ridge}} = \frac{P_{\text{peak}}}{BW}
$$

Workloads below the ridge point are memory-bound, while workloads above it are compute-bound.

### Hypothetical Systolic Array

Consider an 8 x 8 INT8 systolic array operating at 100 MHz. Each of the 64 PEs performs one MAC (two arithmetic operations) per cycle.

$$
P_{\text{peak}} = 8^2 \times 2 \times 100 \times 10^6 = 12.8 \text{ GOPS}
$$

Using the DMA bandwidth measurements obtained with MAX_BURST = 16 and FIFO_DEPTH = 16:

| Memory condition | BW (MB/s) | Ridge point (op/B) |
|---|---:|---:|
| Theoretical | 400.00 | 32.00 |
| Ideal measured | 376.30 | 34.02 |
| Random latency | 108.57 | 117.90 |

Reducing memory bandwidth increases the arithmetic intensity required to reach peak compute throughput, without changing the compute ceiling itself.

### Matrix Multiplication Arithmetic Intensity

For N x N matrix multiplication, each of the N² output elements requires N MACs. Counting each MAC as two operations:

$$
\text{Total operations} = N^2 \times N \times 2 = 2N^3
$$

Assuming INT8 inputs, INT32 outputs, and ideal data reuse, each input matrix is fetched once and the output matrix is written once.

| Matrix | Elements | Bytes per element | Total bytes |
|---|---:|---:|---:|
| A | N² | 1 | N² |
| B | N² | 1 | N² |
| C | N² | 4 | 4N² |

Therefore:

$$
I = \frac{2N^3}{6N^2} = \frac{N}{3}
$$

Arithmetic intensity increases linearly with workload matrix dimensions under ideal data reuse. Increasing the physical systolic array dimensions, however, increases peak compute throughput but does not necessarily increase arithmetic intensity.

### Predicted Throughput

For 128 x 128 matrix multiplication:

$$
I = \frac{128}{3} = 42.67 \text{ op/B}
$$

| Memory condition | Memory-limited throughput (GOPS) | Roofline bound (GOPS) | Bottleneck |
|---|---:|---:|---|
| Theoretical | 17.07 | 12.80 | Compute |
| Ideal measured | 16.06 | 12.80 | Compute |
| Random latency | 4.63 | 4.63 | Memory |

Under random memory latency, the maximum predicted compute utilization is:

$$
\frac{4.63}{12.8} \times 100 \approx 36.2\%
$$

### Impact of Tiling and Data Reuse

The physical 8 x 8 array must process larger matrices in tiles. If each 8 x 8 output tile is computed independently, retaining partial sums locally but without input reuse across output tiles, each input element is fetched 16 times for 128 x 128 matrix multiplication.

| Metric | Ideal reuse | No input reuse across output tiles |
|---|---:|---:|
| Total operations | 4,194,304 | 4,194,304 |
| A reads (B) | 16,384 | 262,144 |
| B reads (B) | 16,384 | 262,144 |
| C writes (B) | 65,536 | 65,536 |
| Total memory traffic (B) | 98,304 | 589,824 |
| Arithmetic intensity (op/B) | 42.67 | 7.11 |
| Ideal BW throughput bound (GOPS) | 12.80 | 2.68 |
| Random latency throughput bound (GOPS) | 4.63 | 0.77 |

Without input reuse across output tiles, memory traffic increases by a factor of six, reducing arithmetic intensity by the same factor and making the workload memory-bound even under ideal memory conditions.

### Design Implications

- Increasing memory bandwidth increases the roofline slope and shifts the ridge point left.
- Increasing compute capacity raises the compute ceiling but does not improve the throughput bound of an already memory-bound workload.
- Increasing data reuse moves the workload right along the roofline without changing the hardware's performance ceilings.
- On-chip buffering, tiling, and dataflow selection are critical to maintaining high compute utilization.

### Limitations

The systolic array is hypothetical, and simulated DMA copy bandwidth is used as a proxy for accelerator memory bandwidth. These results represent illustrative upper bounds rather than measured accelerator performance. Actual throughput will depend on memory contention, on-chip storage capacity, dataflow, and pipeline fill/drain overhead.
