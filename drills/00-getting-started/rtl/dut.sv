// Warm-up DUT: D register
`timescale 1ns/1ps
module dut #(
    parameter int W = 8
) (
    input logic clk,
    input logic rst,
    input logic en,
    input logic [W-1:0] d,
    output logic [W-1:0] q
);
    always_ff @(posedge clk)
        q <= rst ? '0 : d;
endmodule
