`timescale 1ns/1ps
interface axi_lite_if(input logic clk);
    import axi_lite_pkg::*;

    logic reset;

    // Write address channel (AW)
    logic [4:0] awaddr;
    logic [2:0] awprot;
    logic awvalid, awready;

    // Write data channel (W)
    logic [31:0] wdata;
    logic [3:0] wstrb;
    logic wvalid, wready;

    // Write response channel (B)
    logic [1:0] bresp;
    logic bvalid, bready;

    // Read address channel (AR)
    logic [4:0] araddr;
    logic [2:0] arprot;
    logic arvalid, arready;

    // Read response channel (R)
    logic [31:0] rdata;
    logic [1:0] rresp;
    logic rvalid, rready;

    // External status
    logic [31:0] status_in;

    int cycle_count = 0;

    always @(posedge clk)
        cycle_count <= cycle_count + 1;
    
    int aw_handshake;

    task automatic send_aw(
        input logic [4:0] addr,
        input logic [2:0] prot = 3'b000
    );
        @(negedge clk);
        awaddr = addr;
        awprot = prot;
        awvalid = 1'b1;

        do begin
            @(posedge clk);
        end while (!awready);

        aw_handshake = cycle_count;

        @(negedge clk); awvalid = 1'b0;
    endtask

    int w_handshake;

    task automatic send_w(
        input logic [31:0] data,
        input logic [3:0] strb
    );
        @(negedge clk);
        wdata = data;
        wstrb = strb;
        wvalid = 1'b1;

        do begin
            @(posedge clk);
        end while (!wready);
        w_handshake = cycle_count;

        @(negedge clk); wvalid = 1'b0;
    endtask

    task automatic recv_b(
        output logic [1:0] resp
    );
        @(negedge clk); bready = 1'b1;

        do begin
            @(posedge clk);
        end while (!bvalid);

        resp = bresp;
        @(negedge clk); bready = 1'b0;
    endtask

    int ar_handshake_cycle;

    task automatic send_ar(
        input logic [4:0] addr,
        input logic [2:0] prot = 3'b000
    );
        @(negedge clk);
        araddr = addr;
        arprot = prot;
        arvalid = 1'b1;

        do begin
            @(posedge clk);
        end while (!arready);

        ar_handshake_cycle = cycle_count;

        @(negedge clk); arvalid = 1'b0;
    endtask

    task automatic recv_r(
        output logic [31:0] data,
        output logic [1:0] resp
    );
        @(negedge clk); rready = 1'b1;

        do begin
            @(posedge clk);
        end while (!rvalid);

        data = rdata;
        resp = rresp;

        @(negedge clk); rready = 1'b0;
    endtask

    int write_handshake;

    task automatic axi_write(
        input logic [4:0] addr,
        input logic [31:0] data,
        input logic [3:0] strb,
        output logic [1:0] resp,
        input int unsigned aw_delay = 0,
        input int unsigned w_delay = 0,
        input int unsigned b_delay = 0,
        input logic [2:0] prot = 3'b000
    );
        fork
            begin
                repeat (aw_delay) @(negedge clk);
                send_aw(addr, prot);
            end

            begin
                repeat (w_delay) @(negedge clk);
                send_w(data, strb);
            end
        join

        write_handshake = (w_handshake > aw_handshake) ? w_handshake : aw_handshake;

        repeat (b_delay) @(negedge clk);
        recv_b(resp);
    endtask

    task automatic axi_read(
        input logic [4:0] addr,
        output logic [31:0] data,
        output logic [1:0] resp,
        input int unsigned r_delay = 0,
        input logic [2:0] prot = 3'b000
    );
        send_ar(addr, prot);

        repeat (r_delay) @(negedge clk);
        recv_r(data, resp);
    endtask
endinterface
