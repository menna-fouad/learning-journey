## Numbers

### Timing

| Metric | Original | Optimized |
| ------ | -------- | --------- |
| Target period | 10 ns | 10 ns |
| WNS | −0.104 ns | +1.078 ns |
| Estimated Fmax | 99.0 MHz | 112.1 MHz |
| Timing | FAIL | PASS |

Calculating byte and beat candidates in parallel eliminates the combinational dependency of beats on burst_bytes, improving estimated Fmax by 13.2% without adding pipeline stages or transfer latency. All regression tests pass after the optimization.
