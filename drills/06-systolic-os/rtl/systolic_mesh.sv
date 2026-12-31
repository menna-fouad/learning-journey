`timescale 1ns/1ps
module systolic_mesh #(
    parameter P = 4,
    parameter DATA_W = 8,
    parameter ACC_W = 32
) (
    input logic clk,
    input logic rstn,

    // Skewed operands
    input logic signed [DATA_W-1:0] a_in [P],
    input logic signed [DATA_W-1:0] b_in [P],

    // Skewed A metadata
    input logic [P-1:0] a_valid_in,
    input logic [P-1:0] a_first_in,
    input logic [P-1:0] a_last_in,

    // Skewed B metadata
    input logic [P-1:0] b_valid_in,
    input logic [P-1:0] b_first_in,
    input logic [P-1:0] b_last_in,

    // Active PE mask
    input logic pe_active [P][P],

    // Accumulator results
    output logic signed [ACC_W-1:0] c_out [P][P],

    // Completion signals
    output logic pe_done [P][P]
);
    logic signed [DATA_W-1:0] a_out [P][P];
    logic signed [DATA_W-1:0] b_out [P][P];

    logic a_valid_out [P][P];
    logic a_first_out [P][P];
    logic a_last_out [P][P];

    logic b_valid_out [P][P];
    logic b_first_out [P][P];
    logic b_last_out [P][P];

    generate
        for (genvar i = 0; i < P; ++i) begin : gen_row
            for (genvar j = 0; j < P; ++j) begin : gen_col
                systolic_pe # (
                    .DATA_W(DATA_W),
                    .ACC_W(ACC_W)
                ) pe (
                    .clk(clk),
                    .rstn(rstn),
                    .pe_active(pe_active[i][j]),
                    .a_in((j == 0) ? a_in[i] : a_out[i][j-1]),
                    .b_in((i == 0) ? b_in[j] : b_out[i-1][j]),
                    .a_valid_in((j == 0) ? a_valid_in[i] : a_valid_out[i][j-1]),
                    .a_first_in((j == 0) ? a_first_in[i] : a_first_out[i][j-1]),
                    .a_last_in((j == 0) ? a_last_in[i] : a_last_out[i][j-1]),
                    .b_valid_in((i == 0) ? b_valid_in[j] : b_valid_out[i-1][j]),
                    .b_first_in((i == 0) ? b_first_in[j] : b_first_out[i-1][j]),
                    .b_last_in((i == 0) ? b_last_in[j] : b_last_out[i-1][j]),
                    .a_out(a_out[i][j]),
                    .b_out(b_out[i][j]),
                    .a_valid_out(a_valid_out[i][j]),
                    .a_first_out(a_first_out[i][j]),
                    .a_last_out(a_last_out[i][j]),
                    .b_valid_out(b_valid_out[i][j]),
                    .b_first_out(b_first_out[i][j]),
                    .b_last_out(b_last_out[i][j]),
                    .acc_out(c_out[i][j]),
                    .pe_done(pe_done[i][j])
                );
            end
        end
    endgenerate
endmodule
