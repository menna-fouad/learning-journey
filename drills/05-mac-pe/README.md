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

All four variants share the same interface.

## Design Decisions

### Arithmetic

- Operands and accumulator use signed two's complement representation.
- Full-precision multiplication requires `2 * DATA_W` bits.
- Products are converted to `ACC_W` bits before accumulation, either explicitly or through equivalent fixed-width modular arithmetic.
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

### Variant D — Explicit DSP48E1 Instantiation

Variant D is functionally equivalent to Variant C for supported widths, but explicitly instantiates one DSP48E1 rather than relying on Vivado to infer it.

Operand, multiplier and accumulator registers are implemented within the DSP, with control signals pipelined alongside the datapath. The internal P register provides accumulator feedback.

Variant D is specific to Xilinx 7-series devices and supports signed operand widths up to 18 bits and accumulator widths up to 48 bits.

| Feature | A | B | C | D |
|---|---|---|---|---|
| Arithmetic input registers | No | Yes | Yes | Yes |
| Product register | No | No | Yes | Yes |
| Accumulator register | Yes | Yes | Yes | Yes |
| MAC latency (cycles) | 1 | 2 | 3 | 3 |
| Forwarding latency (cycles) | 1 | 1 | 1 | 1 |
| Initiation interval (cycles) | 1 | 1 | 1 | 1 |

## Verification

A Python golden reference model implements signed arithmetic, control semantics and fixed-width wraparound.

A shared SystemVerilog testbench verifies all four variants using a latency-aware scoreboard. Variants A–C are simulated using Verilator, while Variant D uses Vivado XSim with the UNISIM library.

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
| D | 13 | 10,000 | PASS |

Reset during in-flight operations and accumulator overflow were
not explicitly tested.

## Synthesis Results

- Device: `xc7a100tcsg324-1`
- Clock constraint: 10 ns (100 MHz)
- Tool: Vivado

| Metric | A | B | C | D |
| -- | -- | -- | -- | -- |
| LUTs | 34 | 34 | 34 | 3 |
| FFs | 48 | 50 | 52 | 20 |
| DSP48E1 | 2 | 2 | 2 | 1 |
| Register-to-register setup slack (ns) | +4.112 | +3.944 | +5.738 | +7.936 |
| Estimated Fmax (MHz) | 169.8 | 165.1 | 234.6 | 484.5 |

Estimated Fmax = 1000 / (clock period - register-to-register setup slack).

Timing results are register-to-register synthesis estimates, not post-route measurements. The clock constraint was applied after synthesis for timing analysis. Fabric FF counts exclude registers internal to DSP48E1 primitives.

Variants A–C each inferred two DSP48E1 primitives, while Variant D uses one.

Inspection of Variant C's synthesized netlist revealed that Vivado duplicated the multiplier to implement two separate arithmetic paths:

- Standalone multiplication: P = A × B.
- Multiply-accumulate: P = A × B + C.

External LUT logic selects between these results according to the clear and enable signals.

Variant D explicitly instantiates the DSP48E1 and uses its internal accumulator feedback and configurable ALU input selection to implement the same control semantics using one DSP.

### Analysis

- DSP inference: Explicit instantiation in Variant D reduces DSP usage from two slices to one per PE, a 50% reduction compared with Variant C.
- Timing improvement: Variant D achieves approximately 2.07× the estimated Fmax of Variant C while maintaining the same MAC latency, forwarding latency and initiation interval.
- Resource trade-offs: Variant D reduces LUT usage by 91.2% and fabric FF usage by 61.5% compared with Variant C, at the cost of portability across FPGA families.

## Key Takeaways

- Increasing pipeline depth does not necessarily reduce throughput.
- Control signals must remain aligned with their corresponding data.
- Accumulator feedback must remain within a single-cycle stage
  for consecutive accumulation in this architecture.
- Operand forwarding can operate independently of local accumulation.
- Understanding FPGA primitives can improve resource utilization and timing beyond what is achieved through RTL inference alone.
