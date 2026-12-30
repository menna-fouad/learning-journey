`timescale 1ns/1ps
module mac_pe_a # (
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
    always_ff @(posedge clk) begin
        if (!rstn) begin
            a_out <= '0;
            b_out <= '0;
            acc_out <= '0;
        end else begin
            a_out <= a;
            b_out <= b;

            case ({clear, en})
                2'b01 : acc_out <= acc_out + ACC_W'(a * b);
                2'b10 : acc_out <= '0;
                2'b11 : acc_out <= ACC_W'(a * b);
                default : ;
            endcase
        end
    end
endmodule
