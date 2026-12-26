module dma_top # (
    parameter ADDR_W = 32,
    parameter logic [8:0] MAX_BURST = 16,
    parameter FIFO_DEPTH = 16,
    parameter ID_W = 4
) (
    input logic clk,
    input logic rstn,

    // AXI4-Lite channels (CPU side)
    // AXI4-Lite AW channel
    input logic s_awvalid,
    output logic s_awready,
    input logic [ADDR_W-1:0] s_awaddr,
    input logic [2:0] s_awprot,

    // AXI4-Lite W channel
    input logic s_wvalid,
    output logic s_wready,
    input logic [31:0] s_wdata,
    input logic [3:0] s_wstrb,

    // AXI4-Lite B channel
    output logic s_bvalid,
    input logic s_bready,
    output logic [1:0] s_bresp,

    // AXI4-Lite AR channel
    input logic s_arvalid,
    output logic s_arready,
    input logic [ADDR_W-1:0] s_araddr,
    input logic [2:0] s_arprot,

    // AXI4-Lite R channel
    output logic s_rvalid,
    input logic s_rready,
    output logic [31:0] s_rdata,
    output logic [1:0] s_rresp,

    // Interrupt signal
    output logic irq,

    // AXI4 channels (memory model side)
    // AW channel
    output logic m_awvalid,
    input logic m_awready,
    output logic [ID_W-1:0] m_awid,
    output logic [31:0] m_awaddr,
    output logic [7:0] m_awlen,
    output logic [2:0] m_awsize,
    output logic [1:0] m_awburst,

    // W channel
    output logic m_wvalid,
    input logic m_wready,
    output logic [31:0] m_wdata,
    output logic [3:0] m_wstrb,
    output logic m_wlast,

    // B channel
    input logic m_bvalid,
    output logic m_bready,
    input logic [ID_W-1:0] m_bid,
    input logic [1:0] m_bresp,

    // AR channel
    output logic m_arvalid,
    input logic m_arready,
    output logic [ID_W-1:0] m_arid,
    output logic [31:0] m_araddr,
    output logic [7:0] m_arlen,
    output logic [2:0] m_arsize,
    output logic [1:0] m_arburst,

    // R channel
    input logic m_rvalid,
    output logic m_rready,
    input logic [ID_W-1:0] m_rid,
    input logic [1:0] m_rresp,
    input logic [31:0] m_rdata,
    input logic m_rlast
);
    logic start;
    logic [31:0] src_addr, dst_addr;
    logic [31:0] length;
    
    logic soft_reset;
    logic engine_rstn;

    logic wr_done, wr_busy, wr_error;
    logic rd_done, rd_busy, rd_error;

    assign engine_rstn = rstn && !soft_reset;

    dma_regs # (.ADDR_W(ADDR_W)) reg_file (
        .clk(clk),
        .rstn(rstn),
        .awvalid(s_awvalid),
        .awready(s_awready),
        .awaddr(s_awaddr),
        .awprot(s_awprot),
        .wvalid(s_wvalid),
        .wready(s_wready),
        .wdata(s_wdata),
        .wstrb(s_wstrb),
        .bvalid(s_bvalid),
        .bready(s_bready),
        .bresp(s_bresp),
        .arvalid(s_arvalid),
        .arready(s_arready),
        .araddr(s_araddr),
        .arprot(s_arprot),
        .rvalid(s_rvalid),
        .rready(s_rready),
        .rdata(s_rdata),
        .rresp(s_rresp),
        .start(start),
        .src_addr(src_addr),
        .dst_addr(dst_addr),
        .length(length),
        .soft_reset(soft_reset),
        .wr_done(wr_done),
        .wr_error(wr_error),
        .rd_error(rd_error),
        .irq(irq)
    );

    logic rd_stream_valid, rd_stream_ready;
    logic rd_stream_error;
    logic [31:0] rd_stream_data;

    logic wr_stream_valid, wr_stream_ready;
    logic wr_stream_error;
    logic [31:0] wr_stream_data;

    logic full, empty;
    logic [$clog2(FIFO_DEPTH):0] count;

    sync_fifo # (.W(33), .DEPTH(FIFO_DEPTH)) fifo (
        .clk(clk),
        .rstn(engine_rstn),
        .wr_en(rd_stream_valid),
        .wr_data({rd_stream_error, rd_stream_data}),
        .wr_ready(rd_stream_ready),
        .rd_en(wr_stream_ready),
        .rd_data({wr_stream_error, wr_stream_data}),
        .rd_valid(wr_stream_valid),
        .full(full),
        .empty(empty),
        .count(count)
    );
    
    dma_write_engine # (
        .MAX_BURST(MAX_BURST),
        .ID_W(ID_W)
    ) write_engine (
        .clk(clk),
        .rstn(engine_rstn),
        .start(start),
        .dst_addr(dst_addr),
        .length(length),
        .busy(wr_busy),
        .done(wr_done),
        .error(wr_error),
        .stream_valid(wr_stream_valid),
        .stream_ready(wr_stream_ready),
        .stream_data(wr_stream_data),
        .stream_error(wr_stream_error),
        .awvalid(m_awvalid),
        .awready(m_awready),
        .awid(m_awid),
        .awaddr(m_awaddr),
        .awlen(m_awlen),
        .awsize(m_awsize),
        .awburst(m_awburst),
        .wvalid(m_wvalid),
        .wready(m_wready),
        .wdata(m_wdata),
        .wstrb(m_wstrb),
        .wlast(m_wlast),
        .bvalid(m_bvalid),
        .bready(m_bready),
        .bid(m_bid),
        .bresp(m_bresp)
    );

    dma_read_engine # (
        .MAX_BURST(MAX_BURST),
        .ID_W(ID_W)
    ) read_engine (
        .clk(clk),
        .rstn(engine_rstn),
        .start(start),
        .src_addr(src_addr),
        .length(length),
        .busy(rd_busy),
        .done(rd_done),
        .error(rd_error),
        .stream_valid(rd_stream_valid),
        .stream_ready(rd_stream_ready),
        .stream_data(rd_stream_data),
        .stream_error(rd_stream_error),
        .arvalid(m_arvalid),
        .arready(m_arready),
        .arid(m_arid),
        .araddr(m_araddr),
        .arlen(m_arlen),
        .arsize(m_arsize),
        .arburst(m_arburst),
        .rvalid(m_rvalid),
        .rready(m_rready),
        .rid(m_rid),
        .rdata(m_rdata),
        .rresp(m_rresp),
        .rlast(m_rlast)
    );
endmodule