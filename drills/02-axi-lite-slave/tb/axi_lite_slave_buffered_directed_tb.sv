`timescale 1ns/1ps
module axi_lite_slave_buffered_directed_tb;
    logic clk;
    always #5 clk = ~clk;
    logic [31:0] status_in;

    import axi_lite_pkg::*;
    axi_lite_if bus(clk);

    axi_lite_slave_buffered dut (
        .clk(clk),
        .reset(bus.reset),
        .awaddr(bus.awaddr),
        .awprot(bus.awprot),
        .awvalid(bus.awvalid),
        .awready(bus.awready),
        .wdata(bus.wdata),
        .wstrb(bus.wstrb),
        .wvalid(bus.wvalid),
        .wready(bus.wready),
        .bresp(bus.bresp),
        .bvalid(bus.bvalid),
        .bready(bus.bready),
        .araddr(bus.araddr),
        .arprot(bus.arprot),
        .arvalid(bus.arvalid),
        .arready(bus.arready),
        .rdata(bus.rdata),
        .rresp(bus.rresp),
        .rvalid(bus.rvalid),
        .rready(bus.rready),
        .status_in(status_in)
    );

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
        @(negedge clk); bus.reset = 1'b1;

        bus.awvalid = 1'b0;
        bus.wvalid = 1'b0;
        bus.arvalid = 1'b0;

        bus.bready = 1'b0;
        bus.rready = 1'b0;

        status_in = '0;
        repeat (3) @(negedge clk);
        check(bus.awready == 1'b0, "Reset: AWREADY");
        check(bus.wready  == 1'b0, "Reset: WREADY");
        check(bus.arready == 1'b0, "Reset: ARREADY");
        check(bus.bvalid  == 1'b0, "Reset: BVALID");
        check(bus.rvalid  == 1'b0, "Reset: RVALID");

        bus.reset = 1'b0;
        @(negedge clk);
        check(bus.awready == 1'b1, "Post-reset: AWREADY");
        check(bus.wready  == 1'b1, "Post-reset: WREADY");
        check(bus.arready == 1'b1, "Post-reset: ARREADY");
        check(bus.bvalid  == 1'b0, "Post-reset: BVALID");
        check(bus.rvalid  == 1'b0, "Post-reset: RVALID");
    endtask

    // for back-to-back writes test
    logic [31:0] data [8] = '{32'h11111111, 32'h22222222, 32'h33333333, 32'h44444444,
                              32'h55555555, 32'h66666666, 32'h77777777, 32'h88888888};

    logic [4:0] addresses [8] = '{SCRATCH, STATUS, CTRL, COUNT, STATUS, SCRATCH, COUNT, CTRL};
    logic [31:0] responses [8] = '{32'h88888888, 32'hAAAAAAAA, 32'hBBBBBB00, 32'h00000000,
                                   32'hAAAAAAAA, 32'h88888888, 32'h00000000, 32'hBBBBBB00};

    initial begin
        logic [31:0] r_data;
        logic [1:0] wr_resp, r_resp;

        int count_before, count_after;
        int cycle_before, cycle_after;

        clk = 1'b0;
        bus.reset = 1'b1;

        bus.awaddr = '0;
        bus.awprot = '0;
        bus.wdata = '0;
        bus.wstrb = '0;
        bus.araddr = '0;
        bus.arprot = '0;
        status_in = '0;

        apply_reset();

        bus.axi_read(CTRL, r_data, r_resp, 0, 3'b000);
        check_read(r_data, 32'b0, r_resp, 2'b00, "Post-reset: CTRL register");

        bus.axi_read(STATUS, r_data, r_resp, 0, 3'b000);
        check_read(r_data, 32'b0, r_resp, 2'b00, "Post-reset: STATUS register");

        bus.axi_read(SCRATCH, r_data, r_resp, 0, 3'b000);
        check_read(r_data, 32'b0, r_resp, 2'b00, "Post-reset: SCRATCH register");

        bus.axi_read(COUNT, r_data, r_resp, 0, 3'b000);
        check_read(r_data, 32'b0, r_resp, 2'b00, "Post-reset: COUNT register");

        // Write to SCRATCH and read value written
        bus.axi_write(SCRATCH, 32'hAABBCCDD, 4'b1111, wr_resp);
        check_write(wr_resp, OKAY, "SCRATCH: Full-word write");

        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hAABBCCDD, r_resp, OKAY, "SCRATCH: Full-word readback");

        // Overwrite parts of SCRATCH and read updated value
        bus.axi_write(SCRATCH, 32'h11223344, 4'b1001, wr_resp);
        check_write(wr_resp, OKAY, "SCRATCH: Partial write");

        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'h11BBCC44, r_resp, OKAY, "SCRATCH: Partial write readback");

        // Write to control and read value written
        bus.axi_write(CTRL, 32'hEEFF0000, 4'b1111, wr_resp);
        check_write(wr_resp, OKAY, "CTRL: Full-word write");

        bus.axi_read(CTRL, r_data, r_resp);
        check_read(r_data, 32'hEEFF0000, r_resp, OKAY, "CTRL: Readback");

        // Drive status_in and check STATUS register
        @(negedge clk); status_in = 32'hAAAAAAAA;

        bus.axi_read(STATUS, r_data, r_resp);
        check_read(r_data, 32'hAAAAAAAA, r_resp, OKAY, "STATUS: External input readback");

        // Check SCRATCH retains its value
        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'h11BBCC44, r_resp, OKAY, "SCRATCH: Unaffected by CTRL write");

        // Test different arrivals for AW and W
        bus.axi_write(SCRATCH, 32'hAAAAAAAA, 4'b1111, wr_resp, 0, 3);
        check_write(wr_resp, OKAY, "AW first (3 cycles): Write response");
        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hAAAAAAAA, r_resp, OKAY, "AW first (3 cycles): Readback");

        bus.axi_write(SCRATCH, 32'hBBBBBBBB, 4'b1111, wr_resp, 10, 0);
        check_write(wr_resp, OKAY, "W first (10 cycles): Write response");
        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hBBBBBBBB, r_resp, OKAY, "W first (10 cycles): Readback");

        bus.axi_write(SCRATCH, 32'hCCCCCCCC, 4'b1111, wr_resp, 3, 0);
        check_write(wr_resp, OKAY, "W first (3 cycles): Write response");
        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hCCCCCCCC, r_resp, OKAY, "W first (3 cycles): Readback");

        bus.axi_write(SCRATCH, 32'hDDDDDDDD, 4'b1111, wr_resp, 0, 10);
        check_write(wr_resp, OKAY, "AW first (10 cycles): Write response");
        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hDDDDDDDD, r_resp, OKAY, "AW first (10 cycles): Readback");

        // AW arrives before W
        bus.send_aw(SCRATCH);

        repeat (5) begin
            @(negedge clk);
            check(bus.bvalid === 1'b0, "AW first: BVALID must be low");
            check(bus.awready === 1'b1, "AW first: AWREADY must be high");
            check(bus.wready === 1'b1, "AW first: WREADY must be high");
        end

        bus.send_w(32'hFFFFFFFF, 4'b1111);
        bus.recv_b(wr_resp);
        check_write(wr_resp, OKAY, "AW first: Write response");

        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hFFFFFFFF, r_resp, OKAY, "AW first: SCRATCH readback");

        // W arrives before AW
        bus.send_w(32'h12345678, 4'b1111);

        repeat (5) begin
            @(negedge clk);
            check(bus.bvalid === 1'b0, "W first: BVALID must be low");
            check(bus.awready === 1'b1, "W first: AWREADY must be high");
            check(bus.wready === 1'b1, "W first: WREADY must be high");
        end

        bus.send_aw(SCRATCH);
        bus.recv_b(wr_resp);
        check_write(wr_resp, OKAY, "W first: Write response");

        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'h12345678, r_resp, OKAY, "W first: SCRATCH readback");

        // Test SCRATCH byte-lane writes
        bus.axi_write(SCRATCH, 32'hAABBCCDD, 4'b1111, wr_resp);
        check_write(wr_resp, OKAY, "WSTRB: Initial write response");
        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hAABBCCDD, r_resp, OKAY, "WSTRB: Initial readback");

        bus.axi_write(SCRATCH, 32'h11223344, 4'b0001, wr_resp);
        check_write(wr_resp, OKAY, "WSTRB 0001: Write response");
        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hAABBCC44, r_resp, OKAY, "WSTRB 0001: Byte 0 updated");

        bus.axi_write(SCRATCH, 32'h55667788, 4'b0010, wr_resp);
        check_write(wr_resp, OKAY, "WSTRB 0010: Write response");
        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hAABB7744, r_resp, OKAY, "WSTRB 0010: Byte 1 updated");

        bus.axi_write(SCRATCH, 32'h99DDEEFF, 4'b0100, wr_resp);
        check_write(wr_resp, OKAY, "WSTRB 0100: Write response");
        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hAADD7744, r_resp, OKAY, "WSTRB 0100: Byte 2 updated");

        bus.axi_write(SCRATCH, 32'h12345678, 4'b1000, wr_resp);
        check_write(wr_resp, OKAY, "WSTRB 1000: Write response");
        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'h12DD7744, r_resp, OKAY, "WSTRB 1000: Byte 3 updated");

        bus.axi_write(SCRATCH, 32'hFFFFFFFF, 4'b0000, wr_resp);
        check_write(wr_resp, OKAY, "WSTRB 0000: Write response");
        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'h12DD7744, r_resp, OKAY, "WSTRB 0000: All bytes preserved");

        bus.axi_write(SCRATCH, 32'h87654321, 4'b0110, wr_resp);
        check_write(wr_resp, OKAY, "WSTRB 0110: Write response");
        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'h12654344, r_resp, OKAY, "WSTRB 0110: Bytes 1 and 2 updated");

        // Test CTRL strobe restrictions
        bus.axi_write(CTRL, 32'hAABBCC00, 4'b1111, wr_resp);
        check_write(wr_resp, OKAY, "CTRL WSTRB 1111: Write accepted");
        bus.axi_read(CTRL, r_data, r_resp);
        check_read(r_data, 32'hAABBCC00, r_resp, OKAY, "CTRL WSTRB 1111: Readback");

        // Reject single-byte write
        bus.axi_write(CTRL, 32'h112233FC, 4'b0001, wr_resp);
        check_write(wr_resp, SLVERR, "CTRL WSTRB 0001: Write rejected");
        bus.axi_read(CTRL, r_data, r_resp);
        check_read(r_data, 32'hAABBCC00, r_resp, OKAY, "CTRL WSTRB 0001: Value preserved");

        // Reject multi-byte partial write
        bus.axi_write(CTRL, 32'h55667788, 4'b1110, wr_resp);
        check_write(wr_resp, SLVERR, "CTRL WSTRB 1110: Write rejected");
        bus.axi_read(CTRL, r_data, r_resp);
        check_read(r_data, 32'hAABBCC00, r_resp, OKAY, "CTRL WSTRB 1110: Value preserved");

        // Reject zero-strobe write
        bus.axi_write(CTRL, 32'h99887744, 4'b0000, wr_resp);
        check_write(wr_resp, SLVERR, "CTRL WSTRB 0000: Write rejected");
        bus.axi_read(CTRL, r_data, r_resp);
        check_read(r_data, 32'hAABBCC00, r_resp, OKAY, "CTRL WSTRB 0000: Value preserved");

        // Test unaligned write address
        bus.axi_write(5'h01, 32'h11111111, 4'b1111, wr_resp);
        check_write(wr_resp, SLVERR, "Invalid write: Unaligned address 0x01");

        // Test unmapped write address
        bus.axi_write(5'h10, 32'h22222222, 4'b1111, wr_resp);
        check_write(wr_resp, SLVERR, "Invalid write: Unmapped address 0x10");

        // Test unaligned read address
        bus.axi_read(5'h0B, r_data, r_resp);
        check_read(r_data, 32'b0, r_resp, SLVERR, "Invalid read: Unaligned address 0x0B");

        // Test unmapped read address
        bus.axi_read(5'h14, r_data, r_resp);
        check_read(r_data, 32'b0, r_resp, SLVERR, "Invalid read: Unmapped address 0x14");

        // Verify valid registers remain unaffected
        bus.axi_read(CTRL, r_data, r_resp);
        check_read(r_data, 32'hAABBCC00, r_resp, OKAY, "Invalid access: CTRL preserved");

        bus.axi_read(STATUS, r_data, r_resp);
        check_read(r_data, 32'hAAAAAAAA, r_resp, OKAY, "Invalid access: STATUS preserved");

        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'h12654344, r_resp, OKAY, "Invalid access: SCRATCH preserved");

        bus.axi_read(COUNT, r_data, r_resp);
        check_read(r_data, 32'b0, r_resp, OKAY, "Invalid access: COUNT preserved");

        bus.axi_write(STATUS, 32'hFFFFFFFF, 4'b1111, wr_resp);
        check_write(wr_resp, OKAY, "Writing to STATUS (read-only) still returns OKAY");
        bus.axi_read(STATUS, r_data, r_resp);
        check_read(r_data, 32'hAAAAAAAA, r_resp, OKAY, "STATUS value preserved");

        bus.axi_write(STATUS, 32'h55555555, 4'b0101, wr_resp);
        check_write(wr_resp, OKAY, "Writing to STATUS (read-only) still returns OKAY");
        bus.axi_read(STATUS, r_data, r_resp);
        check_read(r_data, 32'hAAAAAAAA, r_resp, OKAY, "STATUS value preserved");

        bus.axi_write(COUNT, 32'hFFFFFFFF, 4'b1111, wr_resp);
        check_write(wr_resp, OKAY, "Writing to COUNT (read-only) still returns OKAY");
        bus.axi_read(COUNT, r_data, r_resp);
        check_read(r_data, 32'h0, r_resp, OKAY, "COUNT value preserved");

        bus.axi_write(COUNT, 32'h55555555, 4'b1010, wr_resp);
        check_write(wr_resp, OKAY, "Writing to COUNT (read-only) still returns OKAY");
        bus.axi_read(COUNT, r_data, r_resp);
        check_read(r_data, 32'h0, r_resp, OKAY, "COUNT value preserved");

        @(negedge clk) bus.bready = 1'b0;
        fork
            bus.send_aw(SCRATCH);
            bus.send_w(32'h12345678, 4'b1111);
        join

        do begin
            @(posedge clk);
        end while (!bus.bvalid);


        repeat (10) begin
            @(negedge clk);
            check(bus.bvalid === 1'b1, "Even while BREADY is low, BVALID must remain high");
            check(bus.bresp === wr_resp, "BRESP must remain stable");
            check(bus.awready === 1'b1, "AW channel can still accept one more write address");
            check(bus.wready === 1'b1, "W channel can still accept one more piece of write data");
        end

        bus.recv_b(wr_resp);
        check_write(wr_resp, OKAY, "Write was successful");
        check(bus.bvalid === 1'b0, "BVALID deasserts after handshake");
        check(bus.awready === 1'b1, "AW channel is ready to accept a new write address");
        check(bus.wready === 1'b1, "W channel is ready to accept new write data");

        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'h12345678, r_resp, OKAY, "SCRATCH contains data written to it");

        @(negedge clk); bus.rready = 1'b0;
        bus.send_ar(SCRATCH);

        do begin
            @(posedge clk);
        end while (!bus.rvalid);

        r_data = bus.rdata;
        r_resp = bus.rresp;

        repeat (10) begin
            @(negedge clk);
            check(bus.rvalid === 1'b1, "Even while RREADY is low, RVALID must remain high");
            check(bus.rdata === r_data, "RDATA must remain stable");
            check(bus.rresp === r_resp, "RRESP must remain stable");
            check(bus.arready === 1'b1, "AR channel can still accept one more read address");
        end

        bus.recv_r(r_data, r_resp);
        check_read(r_data, 32'h12345678, r_resp, OKAY, "Read was successful");
        check(bus.rvalid === 1'b0, "RVALID deasserts after handshake");
        check(bus.arready === 1'b1, "AR channel is ready to accept a new read address");

        // Test STATUS sampling
        @(negedge clk);
        status_in = 32'h11223344;
        bus.rready = 1'b0;

        bus.send_ar(STATUS);

        while (!bus.rvalid) @(negedge clk);

        // Change external status while response is pending
        @(negedge clk);
        status_in = 32'h55667788;

        repeat (5) begin
            @(negedge clk);
            check(bus.rvalid === 1'b1, "STATUS sampling: RVALID remains high");
            check(bus.rdata === 32'h11223344, "STATUS sampling: Captured data remains stable");
            check(bus.rresp === OKAY, "STATUS sampling: RRESP remains OKAY");
        end

        bus.recv_r(r_data, r_resp);
        check_read(r_data, 32'h11223344, r_resp, OKAY, "STATUS: Original sampled value");

        // New read should capture updated status
        bus.axi_read(STATUS, r_data, r_resp);
        check_read(r_data, 32'h55667788, r_resp, OKAY, "STATUS: Updated sampled value");

        // Read while a write response is pending
        @(negedge clk);
        bus.bready = 1'b0;

        fork
            bus.send_aw(SCRATCH);
            bus.send_w(32'hAABBCCDD, 4'b1111);
        join

        while (!bus.bvalid) @(negedge clk);

        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hAABBCCDD, r_resp, OKAY,
                "Concurrent access: Read succeeds while B channel is stalled");

        check(bus.bvalid === 1'b1, "Pending write response remains valid");
        check(bus.bresp === OKAY, "Pending write response remains unchanged");

        bus.recv_b(wr_resp);
        check_write(wr_resp, OKAY, "Pending write completes successfully");

        // Read and write execution on the same rising edge
        fork
            bus.send_aw(SCRATCH);
            bus.send_w(32'h55667788, 4'b1111);
            bus.send_ar(SCRATCH);
        join

        fork
            bus.recv_b(wr_resp);
            bus.recv_r(r_data, r_resp);
        join

        check_write(wr_resp, OKAY, "Concurrent write successful");
        check_read(r_data, 32'hAABBCCDD, r_resp, OKAY, "Concurrent read returns old value");

        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'h55667788, r_resp, OKAY, "Subsequent read returns new value");

        // Checking counter enable and disable

        bus.axi_write(CTRL, 32'd1, 4'b1111, wr_resp, 3, 0);
        bus.axi_read(COUNT, r_data, r_resp);

        cycle_before = bus.ar_handshake_cycle;
        count_before = r_data;

        repeat (10) @(negedge clk);

        bus.axi_read(COUNT, r_data, r_resp);
        cycle_after = bus.ar_handshake_cycle;
        count_after = r_data;

        check(count_after - count_before == cycle_after - cycle_before, "The difference in COUNT should equal the difference in cycles");

        bus.axi_write(CTRL, 32'd0, 4'b1111, wr_resp, 3, 0);
        
        repeat (10) @(negedge clk);
        bus.axi_read(COUNT, count_before, r_resp);

        repeat (10) @(negedge clk);
        bus.axi_read(COUNT, count_after, r_resp);

        check(count_after > 0, "Count must be greater than 0");
        check(count_after === count_before, "COUNT must remain unchanged when disabled");

        bus.axi_write(CTRL, 32'd2, 4'b1111, wr_resp, 3, 0); // Clear counter
        check_write(wr_resp, OKAY, "CTRL write successful");
        
        bus.axi_read(COUNT, r_data, r_resp);
        check_read(r_data, 32'd0, r_resp, OKAY, "COUNT should be 0 after clearing it");

        bus.axi_read(CTRL, r_data, r_resp);
        check_read(r_data, 32'd0, r_resp, OKAY, "CTRL should also be 0 since reset is a command that runs once and isn't persistent");

        repeat (10) @(negedge clk);
        bus.axi_read(COUNT, r_data, r_resp);
        check_read(r_data, 32'd0, r_resp, OKAY, "COUNT should still be 0");

        // Check COUNT behaviour when cleared while enabled
        bus.axi_write(CTRL, 32'd1, 4'b1111, wr_resp, 3, 0); // Clear counter
        check_write(wr_resp, OKAY, "CTRL write successful");

        repeat (10) @(negedge clk);
        bus.axi_read(COUNT, r_data, r_resp);
        check(r_data > 0, "Count must be greater than 0");

        bus.axi_write(CTRL, 32'd3, 4'b1111, wr_resp, 3, 0); // Clear counter
        check_write(wr_resp, OKAY, "CTRL write successful");

        bus.axi_read(COUNT, r_data, r_resp);
        check_read(r_data, (bus.ar_handshake_cycle - bus.write_handshake - 1), r_resp, OKAY, "Check COUNT has the correct value");

        bus.axi_read(CTRL, r_data, r_resp);
        check_read(r_data, 32'd1, r_resp, OKAY, "CTRL should be 1 since reset isn't sticky");

        repeat (10) @(negedge clk);

        bus.axi_read(COUNT, r_data, r_resp);
        check_read(r_data, bus.ar_handshake_cycle - bus.write_handshake - 1, r_resp, OKAY, "COUNT continues incrementing after clear");
        
        // Verify rejected partial CTRL write does not affect COUNT
        bus.axi_read(COUNT, r_data, r_resp);
        check(r_resp === OKAY, "COUNT read successful");
        count_before = r_data;
        cycle_before = bus.ar_handshake_cycle;

        // Attempt to disable and clear COUNT with a partial write
        bus.axi_write(CTRL, 32'd2, 4'b0001, wr_resp);
        check_write(wr_resp, SLVERR, "CTRL partial write rejected");

        bus.axi_read(COUNT, r_data, r_resp);
        check(r_resp === OKAY, "COUNT read successful");
        count_after = r_data;
        cycle_after = bus.ar_handshake_cycle;

        check(count_after - count_before == cycle_after - cycle_before,
            "COUNT continues incrementing despite rejected CTRL write");

        // Verify CTRL remains unchanged
        bus.axi_read(CTRL, r_data, r_resp);
        check_read(r_data, 32'd1, r_resp, OKAY,
                "CTRL preserved after rejected partial write");

        // Disable counter before subsequent tests
        bus.axi_write(CTRL, 32'd0, 4'b1111, wr_resp);
        check_write(wr_resp, OKAY, "Counter successfully disabled");

        // Reset with a buffered AW transaction
        bus.send_aw(CTRL);
        check(bus.awready === 1'b1, "AW address buffered, but there's still one more slot ready");

        apply_reset();

        // Send W alone to verify that the old AW was discarded
        bus.send_w(32'h12345678, 4'b1111);

        repeat (5) begin
            @(negedge clk);
            check(bus.bvalid === 1'b0, "Reset: Stale AW discarded");
        end

        // Complete a fresh transaction
        bus.send_aw(SCRATCH);
        bus.recv_b(wr_resp);
        check_write(wr_resp, OKAY, "Post-reset write successful");

        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'h12345678, r_resp, OKAY, "Post-reset SCRATCH read");


        // Reset with a pending write response
        @(negedge clk);
        bus.bready = 1'b0;

        fork
            bus.send_aw(SCRATCH);
            bus.send_w(32'hAABBCCDD, 4'b1111);
        join

        while (!bus.bvalid) @(negedge clk);

        apply_reset();

        // Verify that the register was cleared
        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'd0, r_resp, OKAY, "Reset: SCRATCH cleared");


        // Reset with a pending read response
        @(negedge clk);
        status_in = 32'h11223344;
        bus.rready = 1'b0;

        bus.send_ar(STATUS);

        while (!bus.rvalid) @(negedge clk);

        apply_reset();

        // Issue a fresh read with a different STATUS value
        @(negedge clk);
        status_in = 32'h55667788;

        bus.axi_read(STATUS, r_data, r_resp);
        check_read(r_data, 32'h55667788, r_resp, OKAY, "Reset: Fresh read returns new STATUS value");

        // Write buffer saturation
        @(negedge clk); bus.bready = 0;
        fork
            bus.send_w(32'hAAAAAAAA, 4'b1111);
            bus.send_aw(SCRATCH);
        join

        do begin
            @(posedge clk);
        end while (!bus.bvalid);

        // Both slots are still empty since this write has been executed
        check(bus.awready === 1'b1, "AWREADY should still be high");
        check(bus.wready === 1'b1, "WREADY should still be high");

        fork
            bus.send_w(32'hBBBBBBBB, 4'b1111);
            bus.send_aw(SCRATCH);
        join

        // One slots is now empty since this write occupies one slot
        // while it waits for the previous write's response to be accepted
        check(bus.awready === 1'b1, "AWREADY should still be high");
        check(bus.wready === 1'b1, "WREADY should still be high");

        fork
            bus.send_w(32'hCCCCCCCC, 4'b1111);
            bus.send_aw(SCRATCH);
        join

        // Both slots are now full, so the AW/W buffers aren't ready to accept new data
        check(bus.awready === 1'b0, "AWREADY should be low, both slots are full");
        check(bus.wready === 1'b0, "WREADY should be low, both slots are full");

        repeat (5) begin
            @(negedge clk);
            check(bus.awready === 1'b0, "AWREADY should still be low while BRESP hans't been accepted");
            check(bus.wready === 1'b0, "WREADY should still be low while BRESP hans't been accepted");
        end

        // check only A has been written
        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hAAAAAAAA, r_resp, OKAY, "First write is A");

        fork
            bus.send_aw(SCRATCH);
            bus.send_w(32'hDDDDDDDD, 4'b1111);
            begin
                repeat (5) begin
                    @(negedge clk);
                    check(bus.awready === 1'b0, "AWREADY should still be low while BRESP hans't been accepted");
                    check(bus.wready === 1'b0, "WREADY should still be low while BRESP hans't been accepted");
                end
                bus.recv_b(wr_resp);
            end
        join

        check_write(wr_resp, OKAY, "Write response should be OKAY");

        // consuming response A and executing write B happen on the same rising edge. 
        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hBBBBBBBB, r_resp, OKAY, "When receiving response A, writing B executes");

        bus.recv_b(wr_resp);
        check_write(wr_resp, OKAY, "Write response should be OKAY");

        // consuming response B and executing write C happen on the same rising edge. 
        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hCCCCCCCC, r_resp, OKAY, "When receiving response B, writing C executes");

        bus.recv_b(wr_resp);
        check_write(wr_resp, OKAY, "Write response should be OKAY");
        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hDDDDDDDD, r_resp, OKAY, "Final value of SCRATCH should be D");

        bus.recv_b(wr_resp);
        check_write(wr_resp, OKAY, "Write response should be OKAY");
        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'hDDDDDDDD, r_resp, OKAY, "Final value of SCRATCH should be D");

        check(bus.awready === 1'b1, "AW buffer drained");
        check(bus.wready === 1'b1, "W buffer drained");
        check(bus.bvalid === 1'b0, "All write responses consumed");

        // Test back-to-back write responses
        fork
            begin
                @(negedge clk);
                bus.bready = 1'b1;
                bus.awvalid = 1'b1;
                bus.wvalid = 1'b1;

                foreach (data[i]) begin
                    bus.awaddr = SCRATCH;
                    bus.awprot = 3'b000;
                    bus.wdata = data[i];
                    bus.wstrb = 4'b1111;

                    @(posedge clk);
                    check(bus.awready === 1'b1, "AW channel sustained throughput");
                    check(bus.wready === 1'b1, "W channel sustained throughput");

                    @(negedge clk);
                end

                bus.awvalid = 1'b0;
                bus.wvalid = 1'b0;
            end
            begin
                do
                    @(posedge clk);
                while (!bus.bvalid);
                check(bus.bresp === OKAY, "Once BVALID is high, BRESP must be OKAY");

                repeat (7) begin
                    @(posedge clk);
                    check(bus.bvalid === 1'b1, "BVALID must remain high");
                    check(bus.bresp === OKAY, "BRESP must be OKAY");
                end

                @(posedge clk);
                check(bus.bvalid === 1'b0, "No additional write responses");
            end
        join

        @(negedge clk);
        bus.bready = 1'b0;
        check(bus.awready === 1'b1, "AW channel is ready to accept new addresses");
        check(bus.wready === 1'b1, "W channel is ready to accept new data");

        bus.axi_read(SCRATCH, r_data, r_resp);
        check_read(r_data, 32'h88888888, r_resp, OKAY, "Check final SCRATCH value after back-to-back writes");

        // Test read buffer saturation
        bus.axi_write(SCRATCH, 32'h88888888, 4'b1111, wr_resp);
        bus.axi_write(CTRL, 32'hBBBBBB00, 4'b1111, wr_resp);
        @(negedge clk);
        status_in = 32'hAAAAAAAA;
        bus.rready = 0;
        bus.send_ar(SCRATCH);

        do begin
            @(posedge clk);
        end while (!bus.rvalid);

        // Both slots are still empty since this write has been executed
        check(bus.arready === 1'b1, "ARREADY should still be high");

        bus.send_ar(STATUS);

        // One slots is now empty since this read request occupies one slot
        // while it waits for the previous write's response to be accepted
        check(bus.arready === 1'b1, "ARREADY should still be high");

        bus.send_ar(CTRL);

        // Both slots are now full, so the AR buffer isn't ready to accept new requests
        check(bus.arready === 1'b0, "ARREADY should be low, both slots are full");

        repeat (5) begin
            @(negedge clk);
            check(bus.arready === 1'b0, "ARREADY should still be low while RRESP hans't been accepted");
        end

        fork
            bus.send_ar(COUNT);
            begin
                @(negedge clk);
                repeat (5) begin
                    @(posedge clk);
                    check(bus.arready === 1'b0, "ARREADY should still be low while RRESP hans't been accepted");
                    check(bus.arvalid === 1'b1, "ARVALID should stay stable while RRESP hans't been accepted");
                    check(bus.araddr === COUNT, "ARADDR remains stable while stalled");
                    check(bus.rvalid === 1'b1, "RVALID should stay stable while RRESP hans't been accepted");
                    check(bus.rdata === 32'h88888888, "RDATA should stay stable for SCRATCH's value while RREADY is low");
                    check(bus.rresp === OKAY, "RRESP should stay stable for SCRATCH's value while RREADY is low");
                end
                bus.recv_r(r_data, r_resp);
                check_read(r_data, 32'h88888888, r_resp, OKAY, "Read from SCRATCH should be received with response OKAY");
            end
        join

        bus.recv_r(r_data, r_resp);
        check_read(r_data, 32'hAAAAAAAA, r_resp, OKAY, "Data from STATUS read should be received");

        bus.recv_r(r_data, r_resp);
        check_read(r_data, 32'hBBBBBB00, r_resp, OKAY, "Data from CONTROL read should be received");

        bus.recv_r(r_data, r_resp);
        check_read(r_data, 0, r_resp, OKAY, "COUNT read should be received as 0 since its updates are disabled");

        check(bus.arready === 1'b1, "AR buffer drained");
        check(bus.rvalid === 1'b0, "All read responses consumed");

        // Test back-to-back read responses
        fork
            begin
                @(negedge clk);
                bus.rready = 1'b1;
                bus.arvalid = 1'b1;

                foreach (addresses[i]) begin
                    bus.araddr = addresses[i];
                    bus.arprot = 3'b000;

                    @(posedge clk);
                    check(bus.arready === 1'b1, "AR channel sustained throughput");

                    @(negedge clk);
                end

                bus.arvalid = 1'b0;
            end
            begin
                do
                    @(posedge clk);
                while (!bus.rvalid);
                check_read(bus.rdata, responses[0], bus.rresp, OKAY, "First expected data must be returned with OKAY response");
                
                for (int i = 1; i < 8; i++) begin
                    @(posedge clk);
                    check(bus.rvalid === 1'b1, "RVALID must remain high");
                    check_read(bus.rdata, responses[i], bus.rresp, OKAY,
                                $sformatf("Read response %0d must match expected data", i + 1));
                end

                @(posedge clk);
                check(bus.rvalid === 1'b0, "No additional read responses");
            end
        join

        @(negedge clk);
        bus.rready = 1'b0;
        check(bus.arready === 1'b1, "AR channel is ready to accept new read requests");

        if (errors > 0)
            $fatal(1, "FAILED | %0d errors", errors);
        else begin
            $display("ALL %0d TESTS PASSED", tests);
            $finish;
        end
    end

    initial begin
        repeat (100_000) @(posedge clk);
        $fatal(1, "TIMEOUT after 100,000 cycles");
    end
endmodule
