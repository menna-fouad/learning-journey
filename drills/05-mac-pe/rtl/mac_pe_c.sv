`timescale 1ns/1ps
module mac_pe_c # (
    parameter DATA_W = 8,
    parameter ACC_W = 32
) (
    input logic clk,
    input logic rstn,

    input logic clear,
    input logic en,
    input logic signed [DATA_W-1:0] a,
    input logic signed [DATA_W-1:0] b,

    output logic signed [DATA_W-1:0] a_out,
    output logic signed [DATA_W-1:0] b_out,
    output logic signed [ACC_W-1:0] acc_out
);
    logic clear_in, en_in;

    always_ff @(posedge clk) begin
        if (!rstn) begin
            a_out <= '0;
            b_out <= '0;
            clear_in <= 1'b0;
            en_in <= 1'b0;
        end else begin
            a_out <= a;
            b_out <= b;
            clear_in <= clear;
            en_in <= en;
        end
    end

    (* use_dsp = "yes" *) logic signed [DATA_W*2-1:0] mul;
    logic clear_mul, en_mul;

    always_ff @(posedge clk) begin
        if (!rstn) begin
            mul <= '0;
            clear_mul <= 1'b0;
            en_mul <= 1'b0;
        end else begin
            mul <= a_out * b_out;
            clear_mul <= clear_in;
            en_mul <= en_in;
        end
    end

    always_ff @(posedge clk) begin
        if (!rstn) begin
            acc_out <= '0;
        end else begin
            case ({clear_mul, en_mul})
                2'b01 : acc_out <= acc_out + ACC_W'(mul);
                2'b10 : acc_out <= '0;
                2'b11 : acc_out <= ACC_W'(mul);
                default : ;
            endcase
        end
    end
endmodule
