`timescale 1ns/1ps
module sync_fifo # (
    parameter W = 8,
    parameter DEPTH = 8
) (
    input logic clk,
    input logic rstn,

    input logic wr_en,
    input logic [W-1:0] wr_data,
    output logic wr_ready,

    input logic rd_en,
    output logic [W-1:0] rd_data,
    output logic rd_valid,

    output logic full,
    output logic empty,
    output logic [$clog2(DEPTH):0] count
);
    // wrap-around pointers for full and empty FIFO detection
    localparam PTR_W  = $clog2(DEPTH) + 1;

    logic [W-1:0] data [DEPTH-1:0];
    logic [PTR_W-1:0] wr_ptr;
    logic [PTR_W-1:0] rd_ptr;

    logic wr_fire, rd_fire;
    logic bypass;

    assign wr_fire = wr_en && wr_ready;
    assign rd_fire = rd_en && rd_valid;

    // bypass write and read when queue is empty, simply read whats being written
    assign bypass = empty && wr_fire && rd_fire;

    always_ff @(posedge clk) begin
        if (!rstn) begin
            // reset points, no need to reset data
            wr_ptr <= '0;
            rd_ptr <= '0;
        end else begin
            if (wr_fire && !bypass) begin
                data[wr_ptr[PTR_W-2:0]] <= wr_data;
                wr_ptr <= wr_ptr + 1;
            end

            if (rd_fire && !bypass) begin
                rd_ptr <= rd_ptr + 1;
            end
        end
    end

    assign wr_ready = rstn && (!full || rd_en);
    assign rd_data = empty ? wr_data : data[rd_ptr[PTR_W-2:0]];
    assign rd_valid = rstn && (!empty || wr_en);

    assign full = (wr_ptr[PTR_W-1] ^ rd_ptr[PTR_W-1]) && (wr_ptr[PTR_W-2:0] == rd_ptr[PTR_W-2:0]);
    assign empty = wr_ptr == rd_ptr;
    assign count = wr_ptr - rd_ptr;

    `ifndef SYNTHESIS
        initial begin
            assert (W > 0)
                else $fatal(1, "Width W must be greater than 0");
            
            assert (DEPTH >= 2 && ((DEPTH & (DEPTH - 1)) == 0))
                else $fatal("Depth must be at least 2 and a power of 2");
        end
    `endif
endmodule
