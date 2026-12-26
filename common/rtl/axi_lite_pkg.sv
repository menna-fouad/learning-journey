`timescale 1ns/1ps
package axi_lite_pkg;
    localparam logic [4:0] CTRL = 5'b00000;
    localparam logic [4:0] STATUS = 5'b00100;
    localparam logic [4:0] SCRATCH = 5'b01000;
    localparam logic [4:0] COUNT = 5'b01100;

    localparam logic [1:0] OKAY = 2'b00;
    localparam logic [1:0] SLVERR = 2'b10;
endpackage
