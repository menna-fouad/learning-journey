`timescale 1ns/1ps
module axi_lite_slave_tb;
    // DUT instantiation
    logic clk, reset;

    always #5 clk = ~clk;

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

    localparam logic [4:0] CTRL = 5'b00000;
    localparam logic [4:0] STATUS = 5'b00100;
    localparam logic [4:0] SCRATCH = 5'b01000;
    localparam logic [4:0] COUNT = 5'b01100;

    localparam logic [1:0] OKAY = 2'b00;
    localparam logic [1:0] SLVERR = 2'b10;

    axi_lite_slave dut (.*);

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

    int tests = 0;
    int errors = 0;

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

    task automatic apply_reset;
        @(negedge clk); reset = 1'b1;

        awvalid = 1'b0;
        wvalid = 1'b0;
        arvalid = 1'b0;

        bready = 1'b0;
        rready = 1'b0;

        status_in = 1'b0;

        repeat (3) @(negedge clk);
        check(awready == 1'b0, "Reset: AWREADY");
        check(wready  == 1'b0, "Reset: WREADY");
        check(arready == 1'b0, "Reset: ARREADY");
        check(bvalid  == 1'b0, "Reset: BVALID");
        check(rvalid  == 1'b0, "Reset: RVALID");

        reset = 1'b0;
        @(negedge clk);
        check(awready == 1'b1, "Post-reset: AWREADY");
        check(wready  == 1'b1, "Post-reset: WREADY");
        check(arready == 1'b1, "Post-reset: ARREADY");
        check(bvalid  == 1'b0, "Post-reset: BVALID");
        check(rvalid  == 1'b0, "Post-reset: RVALID");
    endtask

    initial begin
        logic [31:0] wr_data, r_data;
        logic [1:0] wr_resp, r_resp;

        int count_before, count_after;
        int cycle_before, cycle_after;

        clk = 1'b0;
        reset = 1'b1;

        awaddr = '0;
        awprot = '0;
        wdata = '0;
        wstrb = '0;
        araddr = '0;
        arprot = '0;
        status_in = 1'b0;

        apply_reset();

        axi_read(CTRL, r_data, r_resp, 0, 3'b000);
        check_read(r_data, 32'b0, r_resp, 2'b00, "Post-reset: CTRL register");

        axi_read(STATUS, r_data, r_resp, 0, 3'b000);
        check_read(r_data, 32'b0, r_resp, 2'b00, "Post-reset: STATUS register");

        axi_read(SCRATCH, r_data, r_resp, 0, 3'b000);
        check_read(r_data, 32'b0, r_resp, 2'b00, "Post-reset: SCRATCH register");

        axi_read(COUNT, r_data, r_resp, 0, 3'b000);
        check_read(r_data, 32'b0, r_resp, 2'b00, "Post-reset: COUNT register");

        // Write to SCRATCH and read value written
        axi_write(SCRATCH, 32'hAABBCCDD, 4'b1111, wr_resp);
        check_write(wr_resp, OKAY, "SCRATCH: Full-word write");

        axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hAABBCCDD, r_resp, OKAY, "SCRATCH: Full-word readback");

        // Overwrite parts of SCRATCH and read updated value
        axi_write(SCRATCH, 32'h11223344, 4'b1001, wr_resp);
        check_write(wr_resp, OKAY, "SCRATCH: Partial write");

        axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'h11BBCC44, r_resp, OKAY, "SCRATCH: Partial write readback");

        // Write to control and read value written
        axi_write(CTRL, 32'hEEFF0000, 4'b1111, wr_resp);
        check_write(wr_resp, OKAY, "CTRL: Full-word write");

        axi_read(CTRL, r_data, r_resp);
        check_read(r_data, 32'hEEFF0000, r_resp, OKAY, "CTRL: Readback");

        // Drive status_in and check STATUS register
        @(negedge clk); status_in = 32'hAAAAAAAA;

        axi_read(STATUS, r_data, r_resp);
        check_read(r_data, 32'hAAAAAAAA, r_resp, OKAY, "STATUS: External input readback");

        // Check SCRATCH retains its value
        axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'h11BBCC44, r_resp, OKAY, "SCRATCH: Unaffected by CTRL write");

        // Test different arrivals for AW and W
        axi_write(SCRATCH, 32'hAAAAAAAA, 4'b1111, wr_resp, 0, 3);
        check_write(wr_resp, OKAY, "AW first (3 cycles): Write response");
        axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hAAAAAAAA, r_resp, OKAY, "AW first (3 cycles): Readback");

        axi_write(SCRATCH, 32'hBBBBBBBB, 4'b1111, wr_resp, 10, 0);
        check_write(wr_resp, OKAY, "W first (10 cycles): Write response");
        axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hBBBBBBBB, r_resp, OKAY, "W first (10 cycles): Readback");

        axi_write(SCRATCH, 32'hCCCCCCCC, 4'b1111, wr_resp, 3, 0);
        check_write(wr_resp, OKAY, "W first (3 cycles): Write response");
        axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hCCCCCCCC, r_resp, OKAY, "W first (3 cycles): Readback");

        axi_write(SCRATCH, 32'hDDDDDDDD, 4'b1111, wr_resp, 0, 10);
        check_write(wr_resp, OKAY, "AW first (10 cycles): Write response");
        axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hDDDDDDDD, r_resp, OKAY, "AW first (10 cycles): Readback");

        // AW arrives before W
        send_aw(SCRATCH);

        repeat (5) begin
            @(negedge clk);
            check(bvalid === 1'b0, "AW first: BVALID must be low");
            check(awready === 1'b0, "AW first: AWREADY must be low");
            check(wready === 1'b1, "AW first: WREADY must be high");
        end

        send_w(32'hFFFFFFFF, 4'b1111);
        recv_b(wr_resp);
        check_write(wr_resp, OKAY, "AW first: Write response");

        axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hFFFFFFFF, r_resp, OKAY, "AW first: SCRATCH readback");

        // W arrives before AW
        send_w(32'h12345678, 4'b1111);

        repeat (5) begin
            @(negedge clk);
            check(bvalid === 1'b0, "W first: BVALID must be low");
            check(awready === 1'b1, "W first: AWREADY must be high");
            check(wready === 1'b0, "W first: WREADY must be low");
        end

        send_aw(SCRATCH);
        recv_b(wr_resp);
        check_write(wr_resp, OKAY, "W first: Write response");

        axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'h12345678, r_resp, OKAY, "W first: SCRATCH readback");

        // Test SCRATCH byte-lane writes
        axi_write(SCRATCH, 32'hAABBCCDD, 4'b1111, wr_resp);
        check_write(wr_resp, OKAY, "WSTRB: Initial write response");
        axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hAABBCCDD, r_resp, OKAY, "WSTRB: Initial readback");

        axi_write(SCRATCH, 32'h11223344, 4'b0001, wr_resp);
        check_write(wr_resp, OKAY, "WSTRB 0001: Write response");
        axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hAABBCC44, r_resp, OKAY, "WSTRB 0001: Byte 0 updated");

        axi_write(SCRATCH, 32'h55667788, 4'b0010, wr_resp);
        check_write(wr_resp, OKAY, "WSTRB 0010: Write response");
        axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hAABB7744, r_resp, OKAY, "WSTRB 0010: Byte 1 updated");

        axi_write(SCRATCH, 32'h99DDEEFF, 4'b0100, wr_resp);
        check_write(wr_resp, OKAY, "WSTRB 0100: Write response");
        axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hAADD7744, r_resp, OKAY, "WSTRB 0100: Byte 2 updated");

        axi_write(SCRATCH, 32'h12345678, 4'b1000, wr_resp);
        check_write(wr_resp, OKAY, "WSTRB 1000: Write response");
        axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'h12DD7744, r_resp, OKAY, "WSTRB 1000: Byte 3 updated");

        axi_write(SCRATCH, 32'hFFFFFFFF, 4'b0000, wr_resp);
        check_write(wr_resp, OKAY, "WSTRB 0000: Write response");
        axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'h12DD7744, r_resp, OKAY, "WSTRB 0000: All bytes preserved");

        axi_write(SCRATCH, 32'h87654321, 4'b0110, wr_resp);
        check_write(wr_resp, OKAY, "WSTRB 0110: Write response");
        axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'h12654344, r_resp, OKAY, "WSTRB 0110: Bytes 1 and 2 updated");

        // Test CTRL strobe restrictions
        axi_write(CTRL, 32'hAABBCC00, 4'b1111, wr_resp);
        check_write(wr_resp, OKAY, "CTRL WSTRB 1111: Write accepted");
        axi_read(CTRL, r_data, r_resp);
        check_read(r_data, 32'hAABBCC00, r_resp, OKAY, "CTRL WSTRB 1111: Readback");

        // Reject single-byte write
        axi_write(CTRL, 32'h112233FC, 4'b0001, wr_resp);
        check_write(wr_resp, SLVERR, "CTRL WSTRB 0001: Write rejected");
        axi_read(CTRL, r_data, r_resp);
        check_read(r_data, 32'hAABBCC00, r_resp, OKAY, "CTRL WSTRB 0001: Value preserved");

        // Reject multi-byte partial write
        axi_write(CTRL, 32'h55667788, 4'b1110, wr_resp);
        check_write(wr_resp, SLVERR, "CTRL WSTRB 1110: Write rejected");
        axi_read(CTRL, r_data, r_resp);
        check_read(r_data, 32'hAABBCC00, r_resp, OKAY, "CTRL WSTRB 1110: Value preserved");

        // Reject zero-strobe write
        axi_write(CTRL, 32'h99887744, 4'b0000, wr_resp);
        check_write(wr_resp, SLVERR, "CTRL WSTRB 0000: Write rejected");
        axi_read(CTRL, r_data, r_resp);
        check_read(r_data, 32'hAABBCC00, r_resp, OKAY, "CTRL WSTRB 0000: Value preserved");

        // Test unaligned write address
        axi_write(5'h01, 32'h11111111, 4'b1111, wr_resp);
        check_write(wr_resp, SLVERR, "Invalid write: Unaligned address 0x01");

        // Test unmapped write address
        axi_write(5'h10, 32'h22222222, 4'b1111, wr_resp);
        check_write(wr_resp, SLVERR, "Invalid write: Unmapped address 0x10");

        // Test unaligned read address
        axi_read(5'h0B, r_data, r_resp);
        check_read(r_data, 32'b0, r_resp, SLVERR, "Invalid read: Unaligned address 0x0B");

        // Test unmapped read address
        axi_read(5'h14, r_data, r_resp);
        check_read(r_data, 32'b0, r_resp, SLVERR, "Invalid read: Unmapped address 0x14");

        // Verify valid registers remain unaffected
        axi_read(CTRL, r_data, r_resp);
        check_read(r_data, 32'hAABBCC00, r_resp, OKAY, "Invalid access: CTRL preserved");

        axi_read(STATUS, r_data, r_resp);
        check_read(r_data, 32'hAAAAAAAA, r_resp, OKAY, "Invalid access: STATUS preserved");

        axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'h12654344, r_resp, OKAY, "Invalid access: SCRATCH preserved");

        axi_read(COUNT, r_data, r_resp);
        check_read(r_data, 32'b0, r_resp, OKAY, "Invalid access: COUNT preserved");

        axi_write(STATUS, 32'hFFFFFFFF, 4'b1111, wr_resp);
        check_write(wr_resp, OKAY, "Writing to STATUS (read-only) still returns OKAY");
        axi_read(STATUS, r_data, r_resp);
        check_read(r_data, 32'hAAAAAAAA, r_resp, OKAY, "STATUS value preserved");

        axi_write(STATUS, 32'h55555555, 4'b0101, wr_resp);
        check_write(wr_resp, OKAY, "Writing to STATUS (read-only) still returns OKAY");
        axi_read(STATUS, r_data, r_resp);
        check_read(r_data, 32'hAAAAAAAA, r_resp, OKAY, "STATUS value preserved");

        axi_write(COUNT, 32'hFFFFFFFF, 4'b1111, wr_resp);
        check_write(wr_resp, OKAY, "Writing to COUNT (read-only) still returns OKAY");
        axi_read(COUNT, r_data, r_resp);
        check_read(r_data, 32'h0, r_resp, OKAY, "COUNT value preserved");

        axi_write(COUNT, 32'h55555555, 4'b1010, wr_resp);
        check_write(wr_resp, OKAY, "Writing to COUNT (read-only) still returns OKAY");
        axi_read(COUNT, r_data, r_resp);
        check_read(r_data, 32'h0, r_resp, OKAY, "COUNT value preserved");

        @(negedge clk) bready = 1'b0;
        fork
            send_aw(SCRATCH);
            send_w(32'h12345678, 4'b1111);
        join

        do begin
            @(posedge clk);
        end while (!bvalid);

        @(negedge clk); wr_resp = bresp;
        repeat (10) begin
            @(negedge clk);
            check(bvalid === 1'b1, "Even while BREADY is low, BVALID must remain high");
            check(bresp === wr_resp, "BRESP must remain stable");
            check(awready === 1'b0, "AW channel cannot currently accept any more write addresses");
            check(wready === 1'b0, "W channel cannot currently accept any more write data");
        end

        recv_b(wr_resp);
        check_write(wr_resp, OKAY, "Write was successful");
        check(bvalid === 1'b0, "BVALID deasserts after handshake");
        check(awready === 1'b1, "AW channel is ready to accept a new write address");
        check(wready === 1'b1, "W channel is ready to accept new write data");

        axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'h12345678, r_resp, OKAY, "SCRATCH contains data written to it");

        @(negedge clk); rready = 1'b0;
        send_ar(SCRATCH);

        do begin
            @(posedge clk);
        end while (!rvalid);

        r_data = rdata;
        r_resp = rresp;

        repeat (10) begin
            @(negedge clk);
            check(rvalid === 1'b1, "Even while RREADY is low, RVALID must remain high");
            check(rdata === r_data, "RDATA must remain stable");
            check(rresp === r_resp, "RRESP must remain stable");
            check(arready === 1'b0, "AR channel cannot currently accept any more read addresses");
        end

        recv_r(r_data, r_resp);
        check_read(r_data, 32'h12345678, r_resp, OKAY, "Read was successful");
        check(rvalid === 1'b0, "RVALID deasserts after handshake");
        check(arready === 1'b1, "AR channel is ready to accept a new read address");

        // Test STATUS sampling at AR handshake
        @(negedge clk);
        status_in = 32'h11223344;
        rready = 1'b0;

        send_ar(STATUS);

        while (!rvalid) @(negedge clk);

        // Change external status while response is pending
        @(negedge clk);
        status_in = 32'h55667788;

        repeat (5) begin
            @(negedge clk);
            check(rvalid === 1'b1, "STATUS sampling: RVALID remains high");
            check(rdata === 32'h11223344, "STATUS sampling: Captured data remains stable");
            check(rresp === OKAY, "STATUS sampling: RRESP remains OKAY");
        end

        recv_r(r_data, r_resp);
        check_read(r_data, 32'h11223344, r_resp, OKAY, "STATUS: Original sampled value");

        // New read should capture updated status
        axi_read(STATUS, r_data, r_resp);
        check_read(r_data, 32'h55667788, r_resp, OKAY, "STATUS: Updated sampled value");

        // Read while a write response is pending
        @(negedge clk);
        bready = 1'b0;

        fork
            send_aw(SCRATCH);
            send_w(32'hAABBCCDD, 4'b1111);
        join

        while (!bvalid) @(negedge clk);

        axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hAABBCCDD, r_resp, OKAY,
                "Concurrent access: Read succeeds while B channel is stalled");

        check(bvalid === 1'b1, "Pending write response remains valid");
        check(bresp === OKAY, "Pending write response remains unchanged");

        recv_b(wr_resp);
        check_write(wr_resp, OKAY, "Pending write completes successfully");

        // Read and write execution on the same rising edge
        fork
            send_aw(SCRATCH);
            send_w(32'h55667788, 4'b1111);
            send_ar(SCRATCH);
        join

        fork
            recv_b(wr_resp);
            recv_r(r_data, r_resp);
        join

        check_write(wr_resp, OKAY, "Concurrent write successful");
        check_read(r_data, 32'hAABBCCDD, r_resp, OKAY, "Concurrent read returns old value");

        axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'h55667788, r_resp, OKAY, "Subsequent read returns new value");

        // Checking counter enable and disable

        axi_write(CTRL, 32'd1, 4'b1111, wr_resp, 3, 0);
        axi_read(COUNT, r_data, r_resp);

        cycle_before = ar_handshake_cycle;
        count_before = r_data;

        repeat (10) @(negedge clk);

        axi_read(COUNT, r_data, r_resp);
        cycle_after = ar_handshake_cycle;
        count_after = r_data;

        check(count_after - count_before == cycle_after - cycle_before, "The difference in COUNT should equal the difference in cycles");

        axi_write(CTRL, 32'd0, 4'b1111, wr_resp, 3, 0);
        
        repeat (10) @(negedge clk);
        axi_read(COUNT, count_before, r_resp);

        repeat (10) @(negedge clk);
        axi_read(COUNT, count_after, r_resp);

        check(count_after > 0, "Count must be greater than 0");
        check(count_after === count_before, "COUNT must remain unchanged when disabled");

        axi_write(CTRL, 32'd2, 4'b1111, wr_resp, 3, 0); // Clear counter
        check_write(wr_resp, OKAY, "CTRL write successful");
        
        axi_read(COUNT, r_data, r_resp);
        check_read(r_data, 32'd0, r_resp, OKAY, "COUNT should be 0 after clearing it");

        axi_read(CTRL, r_data, r_resp);
        check_read(r_data, 32'd0, r_resp, OKAY, "CTRL should also be 0 since reset is a command that runs once and isn't persistent");

        repeat (10) @(negedge clk);
        axi_read(COUNT, r_data, r_resp);
        check_read(r_data, 32'd0, r_resp, OKAY, "COUNT should still be 0");

        // Check COUNT behaviour when cleared while enabled
        axi_write(CTRL, 32'd1, 4'b1111, wr_resp, 3, 0); // Clear counter
        check_write(wr_resp, OKAY, "CTRL write successful");

        repeat (10) @(negedge clk);
        axi_read(COUNT, r_data, r_resp);
        check(r_data > 0, "Count must be greater than 0");

        axi_write(CTRL, 32'd3, 4'b1111, wr_resp, 3, 0); // Clear counter
        check_write(wr_resp, OKAY, "CTRL write successful");

        axi_read(COUNT, r_data, r_resp);
        check_read(r_data, (ar_handshake_cycle - write_handshake - 1), r_resp, OKAY, "Check COUNT has the correct value");

        axi_read(CTRL, r_data, r_resp);
        check_read(r_data, 32'd1, r_resp, OKAY, "CTRL should be 1 since reset isn't sticky");

        repeat (10) @(negedge clk);

        axi_read(COUNT, r_data, r_resp);
        check_read(r_data, ar_handshake_cycle - write_handshake - 1, r_resp, OKAY, "COUNT continues incrementing after clear");
        
        // Verify rejected partial CTRL write does not affect COUNT
        axi_read(COUNT, r_data, r_resp);
        check(r_resp === OKAY, "COUNT read successful");
        count_before = r_data;
        cycle_before = ar_handshake_cycle;

        // Attempt to disable and clear COUNT with a partial write
        axi_write(CTRL, 32'd2, 4'b0001, wr_resp);
        check_write(wr_resp, SLVERR, "CTRL partial write rejected");

        axi_read(COUNT, r_data, r_resp);
        check(r_resp === OKAY, "COUNT read successful");
        count_after = r_data;
        cycle_after = ar_handshake_cycle;

        check(count_after - count_before == cycle_after - cycle_before,
            "COUNT continues incrementing despite rejected CTRL write");

        // Verify CTRL remains unchanged
        axi_read(CTRL, r_data, r_resp);
        check_read(r_data, 32'd1, r_resp, OKAY,
                "CTRL preserved after rejected partial write");

        // Disable counter before subsequent tests
        axi_write(CTRL, 32'd0, 4'b1111, wr_resp);
        check_write(wr_resp, OKAY, "Counter successfully disabled");

        // Reset with a buffered AW transaction
        send_aw(CTRL);
        check(awready === 1'b0, "AW address buffered");

        apply_reset();

        // Send W alone to verify that the old AW was discarded
        send_w(32'h12345678, 4'b1111);

        repeat (5) begin
            @(negedge clk);
            check(bvalid === 1'b0, "Reset: Stale AW discarded");
        end

        // Complete a fresh transaction
        send_aw(SCRATCH);
        recv_b(wr_resp);
        check_write(wr_resp, OKAY, "Post-reset write successful");

        axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'h12345678, r_resp, OKAY, "Post-reset SCRATCH read");


        // Reset with a pending write response
        @(negedge clk);
        bready = 1'b0;

        fork
            send_aw(SCRATCH);
            send_w(32'hAABBCCDD, 4'b1111);
        join

        while (!bvalid) @(negedge clk);

        apply_reset();

        // Verify that the register was cleared
        axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'd0, r_resp, OKAY, "Reset: SCRATCH cleared");


        // Reset with a pending read response
        @(negedge clk);
        status_in = 32'h11223344;
        rready = 1'b0;

        send_ar(STATUS);

        while (!rvalid) @(negedge clk);

        apply_reset();

        // Issue a fresh read with a different STATUS value
        @(negedge clk);
        status_in = 32'h55667788;

        axi_read(STATUS, r_data, r_resp);
        check_read(r_data, 32'h55667788, r_resp, OKAY, "Reset: Fresh read returns new STATUS value");

        if (errors > 0)
            $fatal(1, "FAILED | %0d errors", errors);
        else begin
            $display("ALL %0d TESTS PASSED", tests);
            $finish;
        end

        $finish;
    end

    initial begin
        repeat (100_000) @(posedge clk);
        $fatal(1, "TIMEOUT after 100,000 cycles");
    end
endmodule
