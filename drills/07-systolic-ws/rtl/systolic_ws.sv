`timescale 1ns/1ps
module systolic_ws #(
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

    // Weight input stream
    input logic signed [DATA_W-1:0] weight_in [P],
    input logic weight_valid,
    output logic weight_ready,

    // Activation input stream
    input logic signed [DATA_W-1:0] a_in [P],
    input logic input_valid,
    output logic input_ready,

    // Tile coordinates
    output logic [DIM_W-1:0] tile_m,
    output logic [DIM_W-1:0] tile_n,
    output logic [DIM_W-1:0] tile_k,

    // Active tile dimensions
    output logic [$clog2(P+1)-1:0] row_active,
    output logic [$clog2(P+1)-1:0] col_active,
    output logic [$clog2(P+1)-1:0] k_active,

    // Output tile
    output logic signed [ACC_W-1:0] c_out [P][P],
    output logic tile_valid,
    input logic tile_ready
);
    localparam IDX_DEPTH = (P > 1) ? $clog2(P) : 1;

    logic [P-1:0] weight_load;
    logic [P-1:0] skew_valid;
    logic [P-1:0] psum_valid;

    logic buffer_en, buffer_first;
    logic [IDX_DEPTH-1:0] buffer_row_idx;

    systolic_ctrl #(
        .P(P),
        .DIM_W(DIM_W),
        .IDX_DEPTH(IDX_DEPTH)
    ) control (
        .clk(clk),
        .rstn(rstn),
        .start(start),
        .m(m),
        .n(n),
        .k(k),
        .busy(busy),
        .done(done),
        .weight_valid(weight_valid),
        .weight_ready(weight_ready),
        .weight_load(weight_load),
        .input_valid(input_valid),
        .input_ready(input_ready),
        .skew_valid(skew_valid),
        .psum_valid(psum_valid),
        .buffer_en(buffer_en),
        .buffer_first(buffer_first),
        .buffer_row_idx(buffer_row_idx),
        .tile_m(tile_m),
        .tile_n(tile_n),
        .tile_k(tile_k),
        .row_active(row_active),
        .col_active(col_active),
        .k_active(k_active),
        .tile_valid(tile_valid),
        .tile_ready(tile_ready)
    );

    logic signed [DATA_W-1:0] skew_data_out [P];
    logic [P-1:0] skew_valid_out;

    skew_network #(
        .P(P),
        .DATA_W(DATA_W),
        .REVERSE(1'b0)
    ) skew_input_network (
        .clk(clk),
        .rstn(rstn),
        .data_in(a_in),
        .valid_in(skew_valid),
        .data_out(skew_data_out),
        .valid_out(skew_valid_out)
    );

    logic signed [ACC_W-1:0] psum_out [P];
    logic [P-1:0] psum_valid_out;

    systolic_ws_mesh #(
        .P(P),
        .DATA_W(DATA_W),
        .ACC_W(ACC_W)
    ) mesh (
        .clk(clk),
        .rstn(rstn),
        .weight_load(weight_load),
        .weight_in(weight_in),
        .a_in(skew_data_out),
        .a_valid_in(skew_valid_out),
        .psum_out(psum_out),
        .psum_valid_out(psum_valid_out)
    );

    logic signed [ACC_W-1:0] psum_deskew_out [P];

    skew_network #(
        .P(P),
        .DATA_W(ACC_W),
        .REVERSE(1'b1)
    ) skew_output_network (
        .clk(clk),
        .rstn(rstn),
        .data_in(psum_out),
        .valid_in(psum_valid_out),
        .data_out(psum_deskew_out),
        .valid_out(psum_valid)
    );

    psum_buffer #(
        .P(P),
        .ACC_W(ACC_W),
        .IDX_DEPTH(IDX_DEPTH)
    ) buffer_inst (
        .clk(clk),
        .rstn(rstn),
        .en(buffer_en),
        .first(buffer_first),
        .row_idx(buffer_row_idx),
        .data_in(psum_deskew_out),
        .c_out(c_out)
    );
endmodule
