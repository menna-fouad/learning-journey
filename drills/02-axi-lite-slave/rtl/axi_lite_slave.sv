`timescale 1ns/1ps
module axi_lite_slave(
    input logic clk,
    input logic reset,

    // Write address channel (AW)
    input logic [4:0] awaddr,
    input logic [2:0] awprot,
    input logic awvalid,
    output logic awready,

    // Write data channel (W)
    input logic [31:0] wdata,
    input logic [3:0] wstrb,
    input logic wvalid,
    output logic wready,

    // Write response channel (B)
    output logic [1:0] bresp,
    output logic bvalid,
    input logic bready,

    // Read address channel (AR)
    input logic [4:0] araddr,
    input logic [2:0] arprot,
    input logic arvalid,
    output logic arready,

    // Read response channel (R)
    output logic [31:0] rdata,
    output logic [1:0] rresp,
    output logic rvalid,
    input logic rready,

    // External status
    input logic [31:0] status_in
);
    localparam logic [1:0] OKAY   = 2'b00;
    localparam logic [1:0] SLVERR = 2'b10;
    ...
endmodule
