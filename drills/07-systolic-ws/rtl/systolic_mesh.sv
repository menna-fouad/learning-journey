`timescale 1ns/1ps
module systolic_ws_mesh #(
    parameter P = 4,
    parameter DATA_W = 8,
    parameter ACC_W = 32
)(
    input logic clk,
    input logic rstn,

    // Weight loading
    input logic [P-1:0] weight_load,
    input logic signed [DATA_W-1:0] weight_in [P],

    // Skewed activations
    input logic signed [DATA_W-1:0] a_in [P],
    input logic [P-1:0] a_valid_in,

    // Bottom-row results
    output logic signed [ACC_W-1:0] psum_out [P],
    output logic [P-1:0] psum_valid_out
);
    logic a_valid_out [P][P];
    logic signed [DATA_W-1:0] a_out [P][P];

    logic psum_valid_pe [P][P];
    logic signed [ACC_W-1:0] psum_pe [P][P];

    generate
        for (genvar i = 0; i < P; ++i) begin : gen_row
            for (genvar j = 0; j < P; ++j) begin : gen_col
                systolic_ws_pe #(
                    .DATA_W(DATA_W),
                    .ACC_W(ACC_W)
                ) PE (
                    .clk(clk),
                    .rstn(rstn),
                    .weight_load(weight_load[i]),
                    .weight_in(weight_in[j]),
                    .a_valid_in((j == 0) ? a_valid_in[i] : a_valid_out[i][j - 1]),
                    .a_in((j == 0) ? a_in[i] : a_out[i][j - 1]),
                    .a_valid_out(a_valid_out[i][j]),
                    .a_out(a_out[i][j]),
                    .psum_valid_in((i == 0) ? 1'b1 : psum_valid_pe[i-1][j]),
                    .psum_in((i == 0) ? '0 : psum_pe[i-1][j]),
                    .psum_valid_out(psum_valid_pe[i][j]),
                    .psum_out(psum_pe[i][j])
                );
            end
        end

        for (genvar j = 0; j < P; j++) begin : gen_output
            assign psum_out[j] = psum_pe[P-1][j];
            assign psum_valid_out[j] = psum_valid_pe[P-1][j];
        end
    endgenerate
endmodule
