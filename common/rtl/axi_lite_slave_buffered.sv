`timescale 1ns/1ps
module axi_lite_slave_buffered(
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
    import axi_lite_pkg::*; // response codes, and register addresses

    logic awready_raw;
    logic awready_buffer, awvalid_buffer;
    logic [7:0] awpayload_buffer;
    logic [4:0] awaddr_buffer;
    logic [2:0] awprot_buffer;

    logic wready_raw;
    logic wready_buffer, wvalid_buffer;
    logic [35:0] wpayload_buffer;
    logic [31:0] wdata_buffer;
    logic [3:0] wstrb_buffer;

    skid_buffer # (.W(8)) awbuffer (
        .clk(clk),
        .reset(reset),
        .in_valid(awvalid),
        .in_data({awaddr, awprot}),
        .in_ready(awready_raw),
        .out_ready(awready_buffer),
        .out_valid(awvalid_buffer),
        .out_data(awpayload_buffer)
    );

    assign {awaddr_buffer, awprot_buffer} = awpayload_buffer;
    assign awready_buffer = !reset && wvalid_buffer && (!bvalid || (bvalid && bready));
    assign awready = !reset && awready_raw;

    skid_buffer # (.W(36)) wbuffer (
        .clk(clk),
        .reset(reset),
        .in_valid(wvalid),
        .in_data({wdata, wstrb}),
        .in_ready(wready_raw),
        .out_ready(wready_buffer),
        .out_valid(wvalid_buffer),
        .out_data(wpayload_buffer)
    );

    assign {wdata_buffer, wstrb_buffer} = wpayload_buffer;
    assign wready_buffer = !reset && awvalid_buffer && (!bvalid || bready);
    assign wready = !reset && wready_raw;

    logic arready_raw;
    logic arready_buffer, arvalid_buffer;
    logic [7:0] arpayload_buffer;
    logic [4:0] araddr_buffer;
    logic [2:0] arprot_buffer;

    skid_buffer # (.W(8)) arbuffer (
        .clk(clk),
        .reset(reset),
        .in_valid(arvalid),
        .in_data({araddr, arprot}),
        .in_ready(arready_raw),
        .out_ready(arready_buffer),
        .out_valid(arvalid_buffer),
        .out_data(arpayload_buffer)
    );

    assign {araddr_buffer, arprot_buffer} = arpayload_buffer;
    assign arready_buffer = !reset && (!rvalid || rready);
    assign arready = !reset && arready_raw;

    logic [31:0] control_reg;
    logic [31:0] scratch_reg;
    logic [31:0] count_reg;

    logic aw_handshake;
    logic w_handshake;
    logic write_execute;

    assign aw_handshake = awvalid_buffer && awready_buffer;
    assign w_handshake  = wvalid_buffer && wready_buffer;
    assign write_execute = aw_handshake && w_handshake;

    logic w_slave_error, w_unaligned_addr, w_valid_addr;

    assign w_slave_error = awaddr_buffer[4];
    assign w_unaligned_addr = |awaddr_buffer[1:0];
    assign w_valid_addr = !(w_slave_error || w_unaligned_addr);

    always_ff @(posedge clk) begin
        if (reset) begin
            bvalid <= '0;
            bresp <= '0;
            control_reg <= '0;
            scratch_reg <= '0;
        end else if (write_execute) begin
            case (awaddr_buffer)
                CTRL : begin
                    if (&wstrb_buffer) begin
                        control_reg <= wdata_buffer & 32'hFFFFFFFD;
                    end
                end

                SCRATCH : begin
                    for (int i = 0; i < 4; ++i) begin
                        if (wstrb_buffer[i]) begin
                            scratch_reg[i*8 +:8] <= wdata_buffer[i*8 +:8];
                        end
                    end
                end

                default : ; // do nothing
            endcase

            bresp <= (w_valid_addr && !(awaddr_buffer == CTRL && ~&wstrb_buffer)) ? OKAY : SLVERR;
            bvalid <= 1'b1;
        end else if (bready) begin
            bvalid <= 1'b0;
        end
    end

    always_ff @(posedge clk) begin
        if (reset || (write_execute && awaddr_buffer == CTRL && &wstrb_buffer && wdata_buffer[1])) begin
            count_reg <= '0;
        end else if(control_reg[0]) begin
            count_reg <= count_reg + 1;
        end
    end

    logic ar_handshake;
    logic r_handshake;

    assign ar_handshake = arvalid_buffer && arready_buffer;
    assign r_handshake = rvalid && rready;

    logic r_slave_error, r_unaligned_addr, r_valid_addr;

    assign r_slave_error = araddr_buffer[4];
    assign r_unaligned_addr = |araddr_buffer[1:0];
    assign r_valid_addr = !(r_slave_error || r_unaligned_addr);

    always_ff @(posedge clk) begin
        if (reset) begin
            rvalid <= '0;
            rdata <= '0;
            rresp <= '0;
        end else if (ar_handshake) begin
            case (araddr_buffer)
                CTRL : rdata <= control_reg;
                STATUS : rdata <= status_in;
                SCRATCH : rdata <= scratch_reg;
                COUNT : rdata <= count_reg;
                default : rdata <= '0;
            endcase

            rresp <= r_valid_addr ? OKAY : SLVERR;
            rvalid <= 1'b1;
        end else if (r_handshake) begin
            rvalid <= 1'b0;
        end
    end
endmodule
