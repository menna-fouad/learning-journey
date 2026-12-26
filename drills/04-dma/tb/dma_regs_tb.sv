module dma_regs_tb;
    localparam ADDR_W = 32;

    logic clk, rstn;
    always #5 clk = ~clk;

    // AXI4-Lite AW channel
    logic awvalid, awready;
    logic [ADDR_W-1:0] awaddr;
    logic [2:0] awprot;

    // AXI4-Lite W channel
    logic wvalid, wready;
    logic [31:0] wdata;
    logic [3:0] wstrb;

    // AXI4-Lite B channel
    logic bvalid, bready;
    logic [1:0] bresp;

    // AXI4-Lite AR channel
    logic arvalid, arready;
    logic [ADDR_W-1:0] araddr;
    logic [2:0] arprot;

    // AXI4-Lite R channel
    logic rvalid, rready;
    logic [31:0] rdata;
    logic [1:0] rresp;

    // DMA command interface
    logic start, soft_reset;
    logic [31:0] src_addr, dst_addr;
    logic [31:0] length;

    // Engine status && Interrupt
    logic wr_done, wr_error;
    logic rd_error;
    logic irq;

    dma_regs #(.ADDR_W(ADDR_W)) dut (.*);

    localparam logic [ADDR_W-1:0] DMACR = 'h00;
    localparam logic [ADDR_W-1:0] DMASR = 'h04;
    localparam logic [ADDR_W-1:0] SA = 'h18;
    localparam logic [ADDR_W-1:0] DA = 'h48;
    localparam logic [ADDR_W-1:0] LENGTH = 'h28;

    localparam logic [1:0] OKAY = 2'b00;
    localparam logic [1:0] SLVERR = 2'b10;

    int tests = 0;
    int errors = 0;

    task automatic send_aw(
        input logic [ADDR_W-1:0] addr
    );
        @(negedge clk);
        awaddr = addr;
        awvalid = 1'b1;

        do begin
            @(posedge clk);
        end while (!awready);

        @(negedge clk); awvalid = 1'b0;
    endtask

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

    task automatic send_ar(
        input logic [ADDR_W-1:0] addr
    );
        @(negedge clk);
        araddr = addr;
        arvalid = 1'b1;

        do begin
            @(posedge clk);
        end while (!arready);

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

    task automatic axi_write(
        input logic [ADDR_W-1:0] addr,
        input logic [31:0] data,
        input logic [3:0] strb,
        output logic [1:0] resp,
        input int unsigned aw_delay = 0,
        input int unsigned w_delay = 0,
        input int unsigned b_delay = 0
    );
        fork
            begin
                repeat (aw_delay) @(negedge clk);
                send_aw(addr);
            end

            begin
                repeat (w_delay) @(negedge clk);
                send_w(data, strb);
            end
        join

        repeat (b_delay) @(negedge clk);
        recv_b(resp);
    endtask

    task automatic axi_read(
        input logic [ADDR_W-1:0] addr,
        output logic [31:0] data,
        output logic [1:0] resp,
        input int unsigned r_delay = 0
    );
        send_ar(addr);

        repeat (r_delay) @(negedge clk);
        recv_r(data, resp);
    endtask
    
    task automatic check(
        input logic condition,
        input string msg
    );
        tests++;
        if (condition !== 1'b1) begin
            errors++;
            $display("%s", msg);
        end
    endtask

    task automatic check_write(
        input logic [1:0] act_resp,
        input logic [1:0] exp_resp,
        input string msg
    );
        tests++;
        $display("%s", msg);

        if (act_resp !== exp_resp) begin
            errors++;
            $display("FAIL | expected response = %0b got = %0b", exp_resp, act_resp);
        end
    endtask

    task automatic check_read(
        input logic [31:0] act_data,
        input logic [31:0] exp_data,
        input logic [1:0] act_resp,
        input logic [1:0] exp_resp,
        input string msg
    );
        tests++;
        $display("%s", msg);

        if (act_data !== exp_data || act_resp !== exp_resp) begin
            errors++;
            $display("FAIL | expected data = %0h resp = %0b, got data = %0h resp = %0b", exp_data, exp_resp, act_data, act_resp);
        end
    endtask

    task automatic write_and_check(
        input logic [ADDR_W-1:0] addr,
        input logic [31:0] data,
        input logic [3:0] strb,
        input logic [1:0] exp_resp,
        input string msg
    );
        logic [1:0] resp;

        axi_write(addr, data, strb, resp);
        check_write(resp, exp_resp, msg);
    endtask

    task automatic read_and_check(
        input logic [ADDR_W-1:0] addr,
        input logic [31:0] exp_data,
        input logic [1:0] exp_resp,
        input string msg
    );
        logic [31:0] data;
        logic [1:0] resp;

        axi_read(addr, data, resp);
        check_read(data, exp_data, resp, exp_resp, msg);
    endtask

    task automatic apply_reset;
        @(negedge clk); rstn = 1'b0;

        awvalid = 1'b0;
        wvalid = 1'b0;
        arvalid = 1'b0;

        bready = 1'b0;
        rready = 1'b0;

        // Engine status
        wr_done = 1'b0;
        wr_error = 1'b0;
        rd_error = 1'b0;

        repeat (3) @(negedge clk);
        check(awready === 1'b0, "Reset: AWREADY");
        check(wready  === 1'b0, "Reset: WREADY");
        check(arready === 1'b0, "Reset: ARREADY");
        check(bvalid  === 1'b0, "Reset: BVALID");
        check(rvalid  === 1'b0, "Reset: RVALID");

        check(start === 1'b0, "Reset: start transaction");
        check(src_addr === '0 && dst_addr === '0 && length === '0,
            "Reset: DMA Engine payload");
        check(soft_reset  == 1'b0, "Reset: soft_reset must be low");
        check(irq  == 1'b0, "Reset: Interrupt Request must be low");

        rstn = 1'b1;
        @(negedge clk);
        check(awready == 1'b1, "Post-reset: AWREADY");
        check(wready  == 1'b1, "Post-reset: WREADY");
        check(arready == 1'b1, "Post-reset: ARREADY");
        check(bvalid  == 1'b0, "Post-reset: BVALID");
        check(rvalid  == 1'b0, "Post-reset: RVALID");
    endtask

    initial begin
        clk = 1'b0;
        rstn = 1'b0;

        awaddr = '0;
        awprot = '0;
        wdata = '0;
        wstrb = '0;
        araddr = '0;
        arprot = '0;

        apply_reset();

        // Reset
        read_and_check(DMACR, 32'h00000002, OKAY, "Reset: DMACR");
        read_and_check(DMASR, 32'h00000003, OKAY, "Reset: DMASR");
        read_and_check(SA, 32'h00000000, OKAY, "Reset: SA");
        read_and_check(DA, 32'h00000000, OKAY, "Reset: DA");
        read_and_check(LENGTH, 32'h00000000, OKAY, "Reset: LENGTH");

        // SA and DA read/write
        write_and_check(SA, 'h11223344, '1, OKAY, "Full write to SA");
        read_and_check(SA, 'h11223344, OKAY, "Read SA");

        write_and_check(DA, 'h55667788, '1, OKAY, "Full write to DA");
        read_and_check(DA, 'h55667788, OKAY, "Read DA");

        write_and_check(SA, 'hAABBCCDD, 4'b1001, OKAY, "Partial write to SA");
        read_and_check(SA, 'hAA2233DD, OKAY, "Read SA");

        write_and_check(DA, 'hAABBCCDD, '0, OKAY, "Write to DA with wstrb = 0");
        read_and_check(DA, 'h55667788, OKAY, "Read DA");

        // DMACR writable and reserved bits
        write_and_check(DMACR, 'hFFFFFFFA, '1, OKAY, "Full write to DMACR");
        read_and_check(DMACR, 'h00005002, OKAY, "Read DMACR");

        write_and_check(DMACR, '0, 4'b0001, OKAY, "Write to DMACR bit 1 does nothing");
        read_and_check(DMACR, 'h00005002, OKAY, "Read DMACR");

        write_and_check(DMACR, '0, 4'b0010, OKAY, "Clear DMACR IOC_IrqEn & Err_IrqEn");
        read_and_check(DMACR, 'h00000002, OKAY, "Read DMACR");

        // DMASR writable and reserved bits
        write_and_check(DMASR, 'hFFFFFFFF, '1, OKAY, "Wrtie to DMASR");
        read_and_check(DMASR, 'h00000003, OKAY, "Only DMASR bits 0 & 1 (HALTED & IDLE) get set to 1");

        // Invlaid addresses
        write_and_check('h0C, 'h12345678, '1, SLVERR, "Wrtie to invalid address");
        read_and_check('h0C, '0, SLVERR, "Read to invalid address");

        // Test valid transfer launch
        write_and_check(SA, 'h1001, '1, OKAY, "Update SA");
        write_and_check(DA, 'h2001, '1, OKAY, "Update DA");
        write_and_check(DMACR, 'h01, '1, OKAY, "Set RS in DMACR to 1");
        read_and_check(DMASR, 'h02, OKAY, "DMASR shows the DMA is idle but not halted");
        
        fork
            write_and_check(LENGTH, 'd100, '1, OKAY, "Set LENGTH to 100 bytes");

            begin
                do begin
                    @(negedge clk);
                end while (!start);

                check(start === 1'b1, "Start asserted");
                check(src_addr === 32'h1001, "Correct source address");
                check(dst_addr === 32'h2001, "Correct destination address");
                check(length === 32'd100, "Correct transfer length");

                @(negedge clk);
                check(start === 1'b0, "Start deasserted after one cycle");
            end
        join

        read_and_check(LENGTH, 'd100, OKAY, "Length should be 100");
        read_and_check(DMASR, 'h00, OKAY, "DMASR shows the DMA is neither idle not halted");

        // Active transfer protection
        write_and_check(SA, 'h3001, '1, SLVERR, "Reject SA write while active");
        read_and_check(SA, 'h1001, OKAY, "SA unchanged");

        write_and_check(DA, 'h4001, '1, SLVERR, "Reject DA write while active");
        read_and_check(DA, 'h2001, OKAY, "DA unchanged");

        write_and_check(LENGTH, 'd200, '1, SLVERR, "Reject LENGTH write while active");
        read_and_check(LENGTH, 'd100, OKAY, "LENGTH unchanged");

        write_and_check(SA, 'h3001, '0, OKAY, "Zero-strobe SA write while active");
        read_and_check(SA, 'h1001, OKAY, "SA unchanged");

        write_and_check(LENGTH, 'd200, '0, OKAY, "Zero-strobe LENGTH write while active");
        read_and_check(LENGTH, 'd100, OKAY, "LENGTH unchanged");

        read_and_check(DMASR, 'h4010, OKAY, "Invalid command error and interrupt pending");

        write_and_check(DMACR, '0, '1, OKAY, "Clear RS while active");
        read_and_check(DMACR, 'h02, OKAY, "RS cleared");
        read_and_check(DMASR, 'h4010, OKAY, "DMA remains active");

        check(src_addr === 32'h1001 && dst_addr === 32'h2001 &&
              length === 32'd100, "Active command unchanged");

        write_and_check(DMACR, 'h4000, '1, OKAY, "Enable error interrupt");
        check(irq === 1'b1, "Pending error interrupt asserted");

        write_and_check(DMACR, '0, '1, OKAY, "Disable error interrupt");
        check(irq === 1'b0, "Error interrupt deasserted");
        read_and_check(DMASR, 'h4010, OKAY, "Error interrupt remains pending");

        // Transfer completion
        write_and_check(DMACR, 'h1000, '1, OKAY, "Enable completion interrupt");

        @(negedge clk);
        wr_done = 1'b1;
        @(negedge clk);
        wr_done = 1'b0;

        read_and_check(DMASR, 'h5013, OKAY, "DMA halted and idle with IOC pending");
        check(irq === 1'b1, "Completion interrupt asserted");

        write_and_check(DMASR, 'h1000, 4'b0010, OKAY, "Clear IOC interrupt");
        read_and_check(DMASR, 'h4013, OKAY, "IOC cleared");
        check(irq === 1'b0, "Completion interrupt deasserted");

        write_and_check(DMASR, 'h4000, 4'b0010, OKAY, "Clear error interrupt");
        read_and_check(DMASR, 'h0013, OKAY, "Error interrupt cleared but error status retained");

        // Invalid transfer launches
        apply_reset();

        write_and_check(SA, 'h1000, '1, OKAY, "Update SA");
        write_and_check(DA, 'h2000, '1, OKAY, "Update DA");

        write_and_check(LENGTH, 'd100, '1, SLVERR, "Reject launch while disabled");
        read_and_check(DMASR, 'h4013, OKAY, "Disabled launch error");
        read_and_check(LENGTH, '0, OKAY, "LENGTH unchanged");

        write_and_check(DMACR, 'h01, '1, OKAY, "Enable DMA");

        write_and_check(LENGTH, '0, '1, SLVERR, "Reject zero-length transfer");
        read_and_check(LENGTH, '0, OKAY, "LENGTH unchanged");

        write_and_check(LENGTH, 'd100, 4'b0011, SLVERR, "Reject partial LENGTH write");
        read_and_check(LENGTH, '0, OKAY, "LENGTH unchanged");

        write_and_check(LENGTH, 'd100, '0, OKAY, "Zero-strobe LENGTH write");
        read_and_check(LENGTH, '0, OKAY, "LENGTH unchanged");

        write_and_check(DA, 'h2001, '1, OKAY, "Set mismatched destination offset");
        write_and_check(LENGTH, 'd100, '1, SLVERR, "Reject mismatched offsets");

        write_and_check(DA, 'h2000, '1, OKAY, "Restore destination offset");
        write_and_check(SA, 'hFFFFFFFC, '1, OKAY, "Set source near address limit");
        write_and_check(LENGTH, 'd8, '1, SLVERR, "Reject source address overflow");

        write_and_check(SA, 'h1000, '1, OKAY, "Restore source address");
        write_and_check(DA, 'hFFFFFFFC, '1, OKAY, "Set destination near address limit");
        write_and_check(LENGTH, 'd8, '1, SLVERR, "Reject destination address overflow");

        read_and_check(LENGTH, '0, OKAY, "Rejected launches leave LENGTH unchanged");
        read_and_check(DMASR, 'h4012, OKAY, "DMA remains idle");

        // Engine errors and interrupt handling
        write_and_check(DA, 'h2000, '1, OKAY, "Restore destination address");
        write_and_check(DMACR, 'h5001, '1, OKAY, "Enable DMA and both interrupts");
        write_and_check(LENGTH, 'd100, '1, OKAY, "Launch valid transfer");

        read_and_check(DMASR, 'h4000, OKAY, "Valid launch clears error status");
        check(irq === 1'b1, "Previous error interrupt remains pending");

        write_and_check(DMASR, 'h4000, 4'b0010, OKAY, "Clear previous error interrupt");
        check(irq === 1'b0, "Error interrupt cleared");

        @(negedge clk);
        rd_error = 1'b1;

        @(negedge clk);
        check(irq === 1'b1, "Read engine error asserts interrupt");
        read_and_check(DMASR, 'h4020, OKAY, "DMA engine error recorded");

        write_and_check(DMASR, 'h4000, 4'b0001, OKAY, "W1C without correct byte strobe");
        read_and_check(DMASR, 'h4020, OKAY, "Error interrupt unchanged");

        write_and_check(DMASR, 'h4000, 4'b0010, OKAY, "Clear error interrupt");
        read_and_check(DMASR, 'h0020, OKAY, "Sticky engine error retained");
        check(irq === 1'b0, "Sticky engine error does not reassert interrupt");

        @(negedge clk);
        wr_done = 1'b1;
        @(negedge clk);
        wr_done = 1'b0;

        read_and_check(DMASR, 'h1022, OKAY, "Transfer completes despite engine error");
        check(irq === 1'b1, "Completion interrupt asserted");

        write_and_check(DMASR, 'h1000, 4'b0010, OKAY, "Clear completion interrupt");

        fork
            write_and_check(LENGTH, 'd100, '1, OKAY, "Launch another transfer");

            begin
                do begin
                    @(negedge clk);
                end while (!start);

                @(negedge clk);
                rd_error = 1'b0;
            end
        join

        read_and_check(DMASR, '0, OKAY, "New transfer clears previous engine error");

        @(negedge clk);
        wr_error = 1'b1;
        @(negedge clk);

        read_and_check(DMASR, 'h4020, OKAY, "Write engine error recorded");
        check(irq === 1'b1, "Write engine error asserts interrupt");

        @(negedge clk);
        wr_done = 1'b1;
        @(negedge clk);
        wr_done = 1'b0;
        wr_error = 1'b0;

        read_and_check(DMASR, 'h5022, OKAY, "Completion and error interrupts pending");

        // Immediate software reset
        fork
            write_and_check(DMACR, 'h04, '1, OKAY, "Request software reset while idle");

            begin
                do begin
                    @(negedge clk);
                end while (!soft_reset);

                check(soft_reset === 1'b1, "Software reset asserted");

                @(negedge clk);
                check(soft_reset === 1'b0, "Software reset deasserted after one cycle");
            end
        join

        read_and_check(DMACR, 'h02, OKAY, "Software reset: DMACR");
        read_and_check(DMASR, 'h03, OKAY, "Software reset: DMASR");
        read_and_check(SA, '0, OKAY, "Software reset: SA");
        read_and_check(DA, '0, OKAY, "Software reset: DA");
        read_and_check(LENGTH, '0, OKAY, "Software reset: LENGTH");
        check(irq === 1'b0, "Software reset clears interrupt");

        // Deferred software reset
        write_and_check(SA, 'h1000, '1, OKAY, "Update SA");
        write_and_check(DA, 'h2000, '1, OKAY, "Update DA");
        write_and_check(DMACR, 'h01, '1, OKAY, "Enable DMA");
        write_and_check(LENGTH, 'd100, '1, OKAY, "Launch transfer");

        write_and_check(DMACR, 'h05, '1, OKAY, "Request software reset while active");

        read_and_check(DMACR, 'h07, OKAY, "Software reset pending");
        read_and_check(DMASR, '0, OKAY, "DMA remains active");
        check(soft_reset === 1'b0, "Software reset deferred");

        write_and_check(DMACR, 'h01, '1, OKAY, "Attempt to clear pending reset");
        read_and_check(DMACR, 'h07, OKAY, "Reset request remains pending");

        repeat (5) begin
            @(negedge clk);
            check(soft_reset === 1'b0, "No reset while transfer active");
        end

        wr_done = 1'b1;
        @(negedge clk);
        wr_done = 1'b0;

        check(soft_reset === 1'b1, "Deferred reset asserted after completion");

        @(negedge clk);
        check(soft_reset === 1'b0, "Deferred reset deasserted after one cycle");

        read_and_check(DMACR, 'h02, OKAY, "Deferred reset: DMACR");
        read_and_check(DMASR, 'h03, OKAY, "Deferred reset: DMASR");
        read_and_check(SA, '0, OKAY, "Deferred reset: SA");
        read_and_check(DA, '0, OKAY, "Deferred reset: DA");
        read_and_check(LENGTH, '0, OKAY, "Deferred reset: LENGTH");
        check(irq === 1'b0, "Deferred reset clears interrupt");

        $display("Tests: %0d | Errors: %0d", tests, errors);

        if (errors != 0)
            $fatal(1, "TESTS FAILED");

        $display("ALL TESTS PASSED");
        $finish;
    end

    initial begin
        repeat (100_000) @(posedge clk);
        $fatal(1, "TIMEOUT after 100,000 cycles");
    end
endmodule
