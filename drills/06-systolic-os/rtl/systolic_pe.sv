`timescale 1ns/1ps
module systolic_pe # (
    parameter DATA_W = 8,
    parameter ACC_W = 32
) (
    input logic clk,
    input logic rstn,

    input logic pe_active,

    input logic signed [DATA_W-1:0] a_in,
    input logic signed [DATA_W-1:0] b_in,

    input logic a_valid_in,
    input logic a_first_in,
    input logic a_last_in,

    input logic b_valid_in,
    input logic b_first_in,
    input logic b_last_in,

    output logic signed [DATA_W-1:0] a_out,
    output logic signed [DATA_W-1:0] b_out,

    output logic a_valid_out,
    output logic a_first_out,
    output logic a_last_out,

    output logic b_valid_out,
    output logic b_first_out,
    output logic b_last_out,

    output logic signed [ACC_W-1:0] acc_out,
    output logic pe_done
);
    logic en, clear, last;
    
    assign en = a_valid_in && b_valid_in && pe_active;
    assign clear = en && a_first_in;
    assign last = en && a_last_in;

    mac_pe_c # (
        .DATA_W(DATA_W),
        .ACC_W(ACC_W)
    ) mac (
        .clk(clk),
        .rstn(rstn),
        .clear(clear),
        .en(en),
        .a(a_in),
        .b(b_in),
        .a_out(a_out),
        .b_out(b_out),
        .acc_out(acc_out)
    );

    always_ff @(posedge clk) begin
        if (!rstn) begin
            a_valid_out <= 1'b0;
            a_first_out <= 1'b0;
            a_last_out  <= 1'b0;

            b_valid_out <= 1'b0;
            b_first_out <= 1'b0;
            b_last_out  <= 1'b0;
        end else begin
            a_valid_out <= a_valid_in;
            a_first_out <= a_first_in;
            a_last_out  <= a_last_in;

            b_valid_out <= b_valid_in;
            b_first_out <= b_first_in;
            b_last_out  <= b_last_in;
        end
    end

    logic last_d1, last_d2;

    always_ff @(posedge clk) begin
        if (!rstn) begin
            last_d1 <= 1'b0;
            last_d2 <= 1'b0;
            pe_done <= 1'b0;
        end else begin
            last_d1 <= last;
            last_d2 <= last_d1;
            pe_done <= last_d2;
        end
    end
endmodule
