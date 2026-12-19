module axi_lite_slave_randomized_tb;
    logic clk;
    always #5 clk = ~clk;
    logic [31:0] status_in;

    import axi_lite_pkg::*;
    axi_lite_if bus(clk);

    axi_lite_slave dut (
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

        if (act_resp !== exp_resp) begin
            errors++;
            $display("%s", msg);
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
        if (act_data !== exp_data || act_resp !== exp_resp) begin
            errors++;
            $display("%s", msg);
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

    logic [31:0] control, scratch, count;

    typedef struct packed {
        logic [31:0] wdata;
        logic [3:0] wstrb;
    } w_channel;

    typedef struct packed {
        logic [31:0] rdata;
        logic [1:0] rresp;
    } r_channel;

    logic [4:0] aw_queue [$];   // awaddr
    w_channel w_queue [$];      // wdata, wstrb
    logic [1:0] b_queue [$];    // bresp
    r_channel r_queue [$];      // rdata, rresp

    int write_acc;      // accepted writes
    int write_comp;     // completed writes
    int read_acc;       // accepted reads
    int read_comp;      // completed reads

    logic count_en;
    logic [31:0] read_data;
    logic [1:0] read_resp;

    logic [4:0] aw_address;
    w_channel write_payload;
    logic write_err;
    logic [1:0] write_resp;
    logic clear_counter;
    logic [1:0] exp_bresp;
    r_channel exp_read;

    always @(posedge clk) begin
        if (bus.reset) begin
            control = 0;
            scratch = 0;
            count = 0;

            aw_queue.delete();
            w_queue.delete();
            b_queue.delete();
            r_queue.delete();

            write_acc = 0;
            write_comp = 0;
            read_acc = 0;
            read_comp = 0;
        end else begin
            count_en = control[0];
            clear_counter = 1'b0;

            if (bus.bvalid) begin
                check(b_queue.size() > 0, "Spurious BVALID");
                if (bus.bready && b_queue.size() > 0) begin
                    exp_bresp = b_queue.pop_front();
                    check_write(bus.bresp, exp_bresp, "Write response mismatch");
                    write_comp++;
                end
            end

            if (bus.rvalid) begin
                check(r_queue.size() > 0, "Spurious RVALID");
                if (bus.rready && r_queue.size() > 0) begin
                    exp_read = r_queue.pop_front();
                    check_read(bus.rdata, exp_read.rdata, bus.rresp, exp_read.rresp,
                                "Read response mismatch");
                    read_comp++;
                end
            end

            if (bus.arready && bus.arvalid) begin
                case (bus.araddr)
                    CTRL : begin
                        read_data = control;
                        read_resp = OKAY;
                    end
                    STATUS : begin
                        read_data = status_in;
                        read_resp = OKAY;
                    end
                    SCRATCH : begin
                        read_data = scratch;
                        read_resp = OKAY;
                    end
                    COUNT : begin
                        read_data = count;
                        read_resp = OKAY;
                    end
                    default : begin
                        read_data = '0;
                        read_resp = SLVERR;
                    end
                endcase

                r_queue.push_back('{rdata : read_data, rresp : read_resp});
                read_acc++;
            end

            if (bus.awready && bus.awvalid)
                aw_queue.push_back(bus.awaddr);

            if (bus.wvalid && bus.wready)
                w_queue.push_back('{wdata : bus.wdata, wstrb : bus.wstrb});

            assert (aw_queue.size() <= 1)
                else $error("There is more than one pending write address");

            assert (w_queue.size() <= 1)
                else $error("There is more than one pending write payload");

            if (w_queue.size() > 0 && aw_queue.size() > 0) begin
                aw_address = aw_queue.pop_front();
                write_payload = w_queue.pop_front();

                case (aw_address)
                    CTRL : if (&write_payload.wstrb) begin
                        control = write_payload.wdata & 32'hFFFFFFFD;
                        clear_counter = write_payload.wdata[1];
                    end

                    SCRATCH : begin
                        for (int i = 0; i < 4; ++i) begin
                            if (write_payload.wstrb[i])
                                scratch[i*8 +: 8] = write_payload.wdata[i*8 +: 8];
                        end
                    end

                    default : ; // do nothing
                endcase

                write_err = |{aw_address[4], aw_address[1:0]} ||
                            (aw_address == CTRL && ~&write_payload.wstrb);

                write_resp = write_err ? SLVERR : OKAY;

                b_queue.push_back(write_resp);
                write_acc++;
            end

            if (clear_counter)
                count = '0;
            else if (count_en)
                count++;

            assert (b_queue.size() <= 1)
                else $error("There is more than one pending write response (BRESP)");

            assert (r_queue.size() <= 1)
                else $error("There is more than one pending read response (RRESP)");
        end
    end

    // B channel valid data must stay table while bus.bready is low
    assert property (
        @(posedge clk) disable iff (bus.reset)
        (bus.bvalid && !bus.bready) |=> (bus.bvalid && $stable(bus.bresp))
    ) else $error("BVALID or BRESP dropped during stall");

    // R channel valid data must stay table while bus.rready is low
    assert property (
        @(posedge clk) disable iff (bus.reset)
        (bus.rvalid && !bus.rready) |=> (bus.rvalid && $stable(bus.rdata) && $stable(bus.rresp))
    ) else $error("RVALID or payload dropped during stall");

    // AW channel valid data must stay table while bus.awready is low
    assert property (
        @(posedge clk) disable iff (bus.reset)
        (bus.awvalid && !bus.awready) |=> (bus.awvalid && $stable(bus.awaddr) && $stable(bus.awprot))
    ) else $error("AWVALID or payload dropped during stall");

    // W channel valid data must stay table while bus.wready is low
    assert property (
        @(posedge clk) disable iff (bus.reset)
        (bus.wvalid && !bus.wready) |=> (bus.wvalid && $stable(bus.wdata) && $stable(bus.wstrb))
    ) else $error("WVALID or payload dropped during stall");

    // AR channel valid data must stay table while bus.arready is low
    assert property (
        @(posedge clk) disable iff (bus.reset)
        (bus.arvalid && !bus.arready) |=> (bus.arvalid && $stable(bus.araddr) && $stable(bus.arprot))
    ) else $error("ARVALID or payload dropped during stall");

    // AWREADY and WREADY must both be low whenever BVALID is high
    assert property (
        @(posedge clk) disable iff (bus.reset)
        (bus.bvalid) |-> (!bus.awready && !bus.wready)
    ) else $error("AWREADY and WREADY must both be low whenever BVALID is high");

    // ARREADY must be low whenever RVALID is high
    assert property (
        @(posedge clk) disable iff (bus.reset)
        (bus.rvalid) |-> !(bus.arready)
    ) else $error("ARREADY must be low whenever RVALID is high");

    function automatic logic [4:0] random_addr(input real p = 0.75);
        int rand_num;
        rand_num = $urandom_range(0, 999);

        if (rand_num <  int'(p * 1000))
            {random_addr[4], random_addr[1:0]} = 3'b000;
        else
            {random_addr[4], random_addr[1:0]} = 3'($urandom_range(1, 7));
        
        random_addr[3:2] = 2'($urandom_range(0, 3));
    endfunction

    function automatic logic [3:0] random_strb(
        input logic [4:0] addr,
        input real p = 0.75
    );
        if (addr == CTRL) begin
            if ($urandom_range(0, 999) < int'(p * 1000))
                random_strb = 4'b1111;
            else
                random_strb = 4'($urandom_range(0, 14));
        end else begin
            random_strb = 4'($urandom_range(0, 15));
        end
    endfunction

    task automatic generate_write(
        output logic [1:0] resp
    );
        logic [4:0] addr;
        logic [2:0] prot;
        logic [31:0] data;
        logic [3:0] strb;

        int aw_delay;
        int w_delay;
        int b_delay;

        // AW channel
        addr = random_addr();
        prot = 3'($urandom_range(0, 7));

        // W channel
        data = $urandom();
        strb = random_strb(addr);

        aw_delay = $urandom_range(0, 10);
        w_delay = $urandom_range(0, 10);
        b_delay = $urandom_range(0, 10);

        bus.axi_write(addr, data, strb, resp,
                        aw_delay, w_delay, b_delay, prot);

        repeat ($urandom_range(0, 5)) @(negedge clk);
    endtask

    task automatic generate_read(
        output logic [31:0] data,
        output logic [1:0] resp
    );
        // address, delay, protection
        logic [4:0] addr;
        logic [2:0] prot;
        int delay;

        addr = random_addr();
        prot = 3'($urandom_range(0, 7));
        delay = $urandom_range(0, 10);

        bus.axi_read(addr, data, resp, delay, prot);
        repeat ($urandom_range(0, 5)) @(negedge clk);
    endtask

    task automatic generate_status();
        forever begin
            @(negedge clk);
            status_in = $urandom();
        end
    endtask

    logic [31:0] gen_read_data;
    logic [1:0] gen_read_resp, gen_write_resp;

    initial begin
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

        fork
            begin
                fork
                    repeat (1000) generate_write(gen_write_resp);
                    repeat (1000) generate_read(gen_read_data, gen_read_resp);
                join
            end
            generate_status();
        join_any
        disable fork;

        check(aw_queue.size() === 0, "AW queue must be empty");
        check(w_queue.size() === 0, "W queue must be empty");
        check(b_queue.size() === 0, "B queue must be empty");
        check(r_queue.size() === 0, "R queue must be empty");

        check(write_acc === 1000, "1000 writes must be accepted");
        check(write_comp === 1000, "1000 writes must be completed");
        check(read_acc === 1000, "1000 reads must be accepted");
        check(read_comp === 1000, "1000 reads must be completed");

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
