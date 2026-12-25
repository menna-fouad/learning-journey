module dma_write_engine #(
    parameter logic [8:0] MAX_BURST = 16,
    parameter int ID_W = 4
)(
    input logic clk,
    input logic rstn,

    // DMA interface
    input logic start,
    input logic [31:0] dst_addr,
    input logic [31:0] length,
    output logic busy,
    output logic done,
    output logic error,

    // Stream (FIFO) interface
    input logic stream_valid,
    output logic stream_ready,
    input logic [31:0] stream_data,
    input logic stream_error,

    // AXI4 AW channel
    output logic awvalid,
    input logic awready,
    output logic [ID_W-1:0] awid,
    output logic [31:0] awaddr,
    output logic [7:0] awlen,
    output logic [2:0] awsize,
    output logic [1:0] awburst,

    // AXI4 W channel
    output logic wvalid,
    input logic wready,
    output logic [31:0] wdata,
    output logic [3:0] wstrb,
    output logic wlast,

    // AXI4 B channel
    input logic bvalid,
    output logic bready,
    input logic [ID_W-1:0] bid,
    input logic [1:0] bresp
);
    import dma_pkg::*;

    logic [10:0] burst_bytes;
    logic [31:0] bytes_left;
    logic [31:0] next_addr;
    logic [31:0] next_bytes_left;
    logic final_burst;
    burst_plan plan;

    logic sending;
    logic [7:0] beat_idx;
    logic [2:0] outstanding;
    logic all_data_sent;

    assign next_addr = !busy ? dst_addr : awaddr + 32'(burst_bytes);
    assign next_bytes_left = !busy ? length : bytes_left - 32'(burst_bytes);
    assign final_burst = (bytes_left == 32'(burst_bytes)); // final_burst = ~|next_bytes_left;
    assign plan = plan_burst(next_addr, next_bytes_left, MAX_BURST);

    always_ff @(posedge clk) begin
        if (!rstn) begin
            busy <= 1'b0;
            awvalid <= 1'b0;
            error <= 1'b0;
            done <= 1'b0;
            sending <= 1'b0;
            all_data_sent <= 1'b0;
            outstanding <= '0;
        end else begin
            if (start && !busy) begin
                busy <= 1'b1;
                awvalid <= 1'b1;
                awaddr <= dst_addr;
                awlen <= 8'(plan.beats - 9'd1);
                bytes_left <= next_bytes_left;
                burst_bytes <= plan.burst_bytes;
                all_data_sent <= 1'b0;
                error <= 1'b0;
            end else if (awvalid && awready) begin
                awvalid <= 1'b0;
                sending <= 1'b1;
                beat_idx <= '0;
            end else if (wvalid && wready && wlast && !final_burst) begin
                awvalid <= 1'b1;
                awaddr <= next_addr;
                awlen <= 8'(plan.beats - 9'd1);
                bytes_left <= next_bytes_left;
                burst_bytes <= plan.burst_bytes;
            end

            if (wready && wvalid) begin
                if (wlast)
                    sending <= 1'b0;
                else
                    beat_idx <= beat_idx + 8'd1;
            end

            case ({awvalid && awready, bvalid && bready})
                2'b10: outstanding <= outstanding + 3'd1;
                2'b01: outstanding <= outstanding - 3'd1;
                default: ;
            endcase

            if ((wvalid && wready && stream_error) || (bvalid && bready && bresp != 2'b00)) begin
                error <= 1'b1;
            end

            if (wvalid && wready && wlast && final_burst) begin
                all_data_sent <= 1'b1;
            end
            
            if (all_data_sent && bready && bvalid && outstanding == 3'd1) begin
                done <= 1'b1;
                busy <= 1'b0;
            end else begin
                done <= 1'b0;
            end
        end
    end

    assign awid = '0;
    assign awsize = 3'b010;
    assign awburst = 2'b01;

    assign wvalid = stream_valid && sending;
    assign wdata = stream_data;
    assign wstrb = stream_error ? 4'b0000 : calc_wstrb(awaddr, burst_bytes, beat_idx);
    assign wlast = sending && (beat_idx == awlen);

    assign stream_ready = wready && sending;
    assign bready = busy;
endmodule
