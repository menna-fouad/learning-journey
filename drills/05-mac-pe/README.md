# Drill 05 — Signed MAC Processing Element

## Design Requirements

- Parameterizable signed operand width (`DATA_W`) and accumulator width (`ACC_W`).
- Signed multiplication and accumulation with two's complement wraparound.
- Synchronous active-low reset.
- Independent accumulation enable and clear.
- Registered operand forwarding.
- Initiation interval of one cycle.

## Interface

```systemverilog
module mac_pe_c #(
    parameter DATA_W = 8,
    parameter ACC_W  = 32
)(
    input logic clk,
    input logic rstn,

    input logic clear,
    input logic en,
    input logic signed [DATA_W-1:0] a, b,

    output logic signed [DATA_W-1:0] a_out, b_out,
    output logic signed [ACC_W-1:0] acc_out
);
```

All three variants share the same interface.

## Design Decisions

### Arithmetic

- Operands and accumulator use signed two's complement representation.
- Full-precision multiplication requires `2 * DATA_W` bits.
- Products are converted to `ACC_W` bits before accumulation.
- Accumulator overflow wraps around rather than saturating.

### Control Semantics

Reset takes priority over all other operations.

| clear | en | Operation |
|---|---|---|
| 0 | 0 | Hold accumulator |
| 0 | 1 | ACC + a * b |
| 1 | 0 | Clear accumulator |
| 1 | 1 | ACC = a * b |

Simultaneous clear and accumulation eliminates the need for a separate clearing cycle when starting a new dot product.

### Operand Forwarding

Operands are forwarded unconditionally through registered outputs, independently of `en` and `clear`.

This separates local accumulation from operand movement between neighboring PEs in a systolic array.

## Pipeline Variants

### Variant A — Unpipelined Arithmetic

Multiplication and addition occur combinationally before the accumulator register. Operand forwarding is registered separately.

### Variant B — Registered Inputs

The operand forwarding registers also serve as arithmetic input registers. Multiplication and addition occur in the same pipeline stage.

Control signals are delayed by one stage.

### Variant C — Fully Registered MAC

The operands, multiplication result and accumulator are registered separately. Control signals are delayed alongside the datapath.

The accumulator feedback path remains within a single stage, maintaining an initiation interval of one cycle.

| Feature | A | B | C |
|---|---|---|---|
| Arithmetic input registers | No | Yes | Yes |
| Product register | No | No | Yes |
| Accumulator register | Yes | Yes | Yes |
| MAC latency (cycles) | 1 | 2 | 3 |
| Forwarding latency (cycles) | 1 | 1 | 1 |
| Initiation interval (cycles) | 1 | 1 | 1 |

## Verification

A Python golden reference model implements signed arithmetic, control semantics and fixed-width wraparound.

A shared SystemVerilog testbench verifies all three variants using a latency-aware scoreboard.

Tests cover:

- Signed multiplication and consecutive accumulation.
- All four clear/enable combinations.
- Minimum and maximum signed operands.
- Multiplication by zero.
- Registered operand forwarding.
- Pipeline latency and draining.
- Continuous operand injection.

### Results

Configuration: `DATA_W=8`, `ACC_W=32`

| Variant | Directed | Randomized | Result |
| -- | -- | -- | -- |
| A | 13 | 10,000 | PASS |
| B | 13 | 10,000 | PASS |
| C | 13 | 10,000 | PASS |

Reset during in-flight operations and accumulator overflow were
not explicitly tested.

## Synthesis Results

- Device: `xc7a100tcsg324-1`
- Clock constraint: 10 ns (100 MHz)
- Tool: Vivado

| Metric | A | B | C |
| -- | -- | -- | -- |
| LUTs | 34 | 34 | 34 |
| FFs | 48 | 50 | 52 |
| DSP48E1 | 2 | 2 | 2 |
| WNS (ns) | +4.112 | +3.944 | 5.738 |
| Estimated Fmax (MHz) | 169.8 | 165.1 | 234.6 |

Estimated Fmax = 1000 / (clock period - WNS).

Timing results are synthesis estimates, not post-route measurements.

All three variants were synthesized using two DSP48E1 primitives.

Inspection of Variant C's synthesized netlist revealed that Vivado duplicated the multiplier to implement two separate arithmetic paths:

- Standalone multiplication: P = A × B.
- Multiply-accumulate: P = A × B + C.

External LUT logic selects between these results according to the clear and enable signals.

Rewriting the conditional arithmetic as a single addition with operand selection produced a preliminary single-DSP mapping. However, Vivado 2025.2 consistently encountered a segmentation fault during technology mapping, even with multithreading disabled.

The original working two-DSP implementation was retained. Single-DSP mapping remains a potential future optimization.

### Analysis

- DSP inference: --
- Timing improvement: --
- Resource trade-offs: --

## Key Takeaways

- Increasing pipeline depth does not necessarily reduce throughput.
- Control signals must remain aligned with their corresponding data.
- Accumulator feedback must remain within a single-cycle stage
  for consecutive accumulation in this architecture.
- Operand forwarding can operate independently of local accumulation.
