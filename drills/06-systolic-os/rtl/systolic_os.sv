`timescale 1ns/1ps
module systolic_os #(
    parameter P = 4,
    parameter DATA_W = 8,
    parameter ACC_W = 32,
    parameter DIM_W = 16
) (
    input logic clk,
    input logic rstn,

    // Operation request
    input logic start,
    input logic [DIM_W-1:0] m, n, k,

    output logic busy,
    output logic done,

    // Unskewed input operand vectors
    input logic signed [DATA_W-1:0] a_in [P],
    input logic signed [DATA_W-1:0] b_in [P],

    input logic input_valid,
    output logic input_ready,

    // Output tile information
    output logic [DIM_W-1:0] tile_row,
    output logic [DIM_W-1:0] tile_col,

    output logic [$clog2(P+1)-1:0] row_active,
    output logic [$clog2(P+1)-1:0] col_active,

    // Output tile
    output logic signed [ACC_W-1:0] c_out [P][P],

    output logic tile_valid,
    input logic tile_ready
);
    logic skew_valid, skew_first, skew_last;
    logic pe_active [P][P];
    logic pe_done [P][P];

    systolic_ctrl #(.P(P), .DIM_W(DIM_W)) control (
        .clk(clk),
        .rstn(rstn),
        .start(start),
        .m(m),
        .n(n),
        .k(k),
        .busy(busy),
        .done(done),
        .input_valid(input_valid),
        .input_ready(input_ready),
        .skew_valid(skew_valid),
        .skew_first(skew_first),
        .skew_last(skew_last),
        .pe_active(pe_active),
        .pe_done(pe_done),
        .tile_row(tile_row),
        .tile_col(tile_col),
        .row_active(row_active),
        .col_active(col_active),
        .tile_valid(tile_valid),
        .tile_ready(tile_ready)
    );

    logic signed [DATA_W-1:0] a_skew [P];
    logic signed [DATA_W-1:0] b_skew [P];

    logic [P-1:0] a_valid_skew, a_first_skew, a_last_skew;
    logic [P-1:0] b_valid_skew, b_first_skew, b_last_skew;

    skew_network #(.P(P), .DATA_W(DATA_W)) network (
        .clk(clk),
        .rstn(rstn),
        .a_in(a_in),
        .b_in(b_in),
        .input_valid(skew_valid),
        .input_first(skew_first),
        .input_last(skew_last),
        .row_active(row_active),
        .col_active(col_active),
        .a_out(a_skew),
        .b_out(b_skew),
        .a_valid_out(a_valid_skew),
        .a_first_out(a_first_skew),
        .a_last_out(a_last_skew),
        .b_valid_out(b_valid_skew),
        .b_first_out(b_first_skew),
        .b_last_out(b_last_skew)
    );

    systolic_mesh #(.P(P), .DATA_W(DATA_W), .ACC_W(ACC_W)) mesh (
        .clk(clk),
        .rstn(rstn),
        .a_in(a_skew),
        .b_in(b_skew),
        .a_valid_in(a_valid_skew),
        .a_first_in(a_first_skew),
        .a_last_in(a_last_skew),
        .b_valid_in(b_valid_skew),
        .b_first_in(b_first_skew),
        .b_last_in(b_last_skew),
        .pe_active(pe_active),
        .c_out(c_out),
        .pe_done(pe_done)
    );
endmodule
