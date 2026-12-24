module dma_read_engine # (
    parameter logic [8:0] MAX_BURST = 16,
    parameter int ID_W = 4
) (
    input logic clk,
    input logic rstn,
    
    // DMA interface
    input logic start,
    input logic [31:0] src_addr,
    input logic [31:0] length,
    output logic busy,
    output logic done,
    output logic error,

    // Streaming (FIFO) output
    output logic stream_valid,
    input logic stream_ready,
    output logic [31:0] stream_data,
    output logic stream_error,

    // AXI4 AR channel
    output logic arvalid,
    input logic arready,
    output logic [ID_W-1:0] arid,
    output logic [31:0] araddr,
    output logic [7:0] arlen,
    output logic [2:0] arsize,
    output logic [1:0] arburst,

    // AXI4 R channel
    input logic rvalid,
    output logic rready,
    input logic [ID_W-1:0] rid,
    input logic [31:0] rdata,
    input logic [1:0] rresp,
    input logic rlast
);
    import dma_pkg::*;

    logic [10:0] burst_bytes;
    logic [31:0] bytes_left;

    logic [31:0] next_addr;
    logic [31:0] next_bytes_left;
    logic final_burst;

    burst_plan plan;

    assign next_addr = !busy ? src_addr : araddr + 32'(burst_bytes);
    assign next_bytes_left = !busy ? length : bytes_left - 32'(burst_bytes);
    assign plan = plan_burst(next_addr, next_bytes_left, MAX_BURST);
    assign final_burst = (bytes_left == 32'(burst_bytes));

    always_ff @(posedge clk) begin
        if (!rstn) begin
            busy <= 1'b0;
            arvalid <= 1'b0;
            error <= 1'b0;
            done <= 1'b0;
        end else begin
            if (start && !busy) begin
                busy <= 1'b1;
                arvalid <= 1'b1;
                araddr <= src_addr;
                arlen <= 8'(plan.beats - 9'd1);
                bytes_left <= next_bytes_left;
                burst_bytes <= plan.burst_bytes;
                error <= 1'b0;
            end else if (arvalid && arready) begin
                arvalid <= 1'b0;
            end else if (rvalid && rready && rlast) begin
                if (final_burst) begin
                    busy <= 1'b0;
                    bytes_left <= '0;
                end else begin
                    arvalid <= 1'b1;
                    araddr <= next_addr;
                    arlen <= 8'(plan.beats - 9'd1);
                    bytes_left <= next_bytes_left;
                    burst_bytes <= plan.burst_bytes;
                end
            end

            if (rvalid && rready && stream_error) begin
                error <= 1'b1;
            end

            if (rvalid && rready && rlast && final_burst) begin
                done <= 1'b1;
            end else begin
                done <= 1'b0;
            end
        end
    end

    assign arid = '0;
    assign arsize = 3'b010;
    assign arburst = 2'b01; // INCR burst

    logic receiving;

    assign receiving = busy && !arvalid;
    assign stream_valid = rvalid && receiving;
    assign stream_data = rdata;
    assign stream_error = (rresp != 2'b00); // RRESP is not OKAY
    assign rready = stream_ready && receiving;
endmodule
