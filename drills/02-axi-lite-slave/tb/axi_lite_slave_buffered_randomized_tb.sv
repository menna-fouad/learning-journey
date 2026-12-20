module axi_lite_slave_buffered_randomized_tb;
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
        logic [4:0] awaddr;
        logic [2:0] awprot;
    } aw_channel;

    typedef struct packed {
        logic [31:0] wdata;
        logic [3:0] wstrb;
    } w_channel;

    typedef struct packed {
        logic [4:0] araddr;
        logic [2:0] arprot;
    } ar_channel;

    typedef struct packed {
        logic [31:0] rdata;
        logic [1:0] rresp;
    } r_channel;

    aw_channel aw_queue [$];    // awaddr, awprot
    w_channel w_queue [$];      // wdata, wstrb
    logic [1:0] b_queue [$];    // bresp
    ar_channel ar_queue [$];    // araddr, arprot
    r_channel r_queue [$];      // rdata, rresp

    int aw_acc;         // accepted AW
    int w_acc;          // accepted W
    int write_acc;      // accepted writes
    int write_comp;     // completed writes
    int read_acc;       // accepted reads
    int read_comp;      // completed reads

    logic count_en;
    logic [31:0] read_data;
    logic [1:0] read_resp;

    aw_channel aw_payload;
    w_channel w_payload;
    logic write_err;
    logic [1:0] write_resp;

    logic clear_counter;
    logic [1:0] exp_bresp;
    r_channel exp_read;
    ar_channel ar_payload;

    always @(posedge clk) begin
        if (bus.reset) begin
            control = 0;
            scratch = 0;
            count = 0;

            aw_queue.delete();
            w_queue.delete();
            b_queue.delete();
            ar_queue.delete();
            r_queue.delete();

            aw_acc = 0;
            w_acc = 0;
            write_acc = 0;
            write_comp = 0;
            read_acc = 0;
            read_comp = 0;
        end else begin
            assert (bus.awready === (aw_queue.size() < 2))
                else $error("AWREADY must be low whenever the AW buffer is full");

            assert (bus.wready === (w_queue.size() < 2))
                else $error("WREADY must be low whenever the W buffer is full");
            
            assert (bus.arready === (ar_queue.size() < 2))
                else $error("ARREADY must be low whenever the AR buffer is full");
            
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

            if (ar_queue.size() > 0 && r_queue.size == 0) begin
                ar_payload = ar_queue.pop_front();
                case (ar_payload.araddr)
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
            end

            if (bus.arready && bus.arvalid) begin
                ar_queue.push_back('{araddr : bus.araddr, arprot : bus.arprot});
                read_acc++;
            end
            
            assert (ar_queue.size() <= 2)
                else $error("There is more pending read addresses than the 2 skid buffer slots available");

            if (w_queue.size() > 0 && aw_queue.size() > 0 && b_queue.size() == 0) begin
                aw_payload = aw_queue.pop_front();
                w_payload = w_queue.pop_front();

                case (aw_payload.awaddr)
                    CTRL : if (&w_payload.wstrb) begin
                        control = w_payload.wdata & 32'hFFFFFFFD;
                        clear_counter = w_payload.wdata[1];
                    end

                    SCRATCH : begin
                        for (int i = 0; i < 4; ++i) begin
                            if (w_payload.wstrb[i])
                                scratch[i*8 +: 8] = w_payload.wdata[i*8 +: 8];
                        end
                    end

                    default : ; // do nothing
                endcase

                write_err = |{aw_payload.awaddr[4], aw_payload.awaddr[1:0]} ||
                            (aw_payload.awaddr == CTRL && ~&w_payload.wstrb);

                write_resp = write_err ? SLVERR : OKAY;

                b_queue.push_back(write_resp);
            end

            if (bus.awready && bus.awvalid) begin
                aw_queue.push_back('{awaddr : bus.awaddr, awprot : bus.awprot});
                aw_acc++;
            end

            if (bus.wvalid && bus.wready) begin
                w_queue.push_back('{wdata : bus.wdata, wstrb : bus.wstrb});
                w_acc++;
            end

            write_acc = (aw_acc < w_acc) ? aw_acc : w_acc;

            assert (aw_queue.size() <= 2)
                else $error("There is more pending write addresses than the 2 skid buffer slots available");

            assert (w_queue.size() <= 2)
                else $error("There is more pending write payloads than the 2 skid buffer slots available");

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

    logic [4:0] write_addrs [1000];
    integer aw_i = 0;

    task automatic generate_aw();
        logic [4:0] addr;
        logic [2:0] prot;
        int delay;

        addr = write_addrs[aw_i];
        prot = 3'($urandom_range(0, 7));
        aw_i++;

        delay = $urandom_range(0, 10);

        repeat (delay) @(negedge clk);
        bus.send_aw(addr, prot);

        repeat ($urandom_range(0, 5)) @(negedge clk);
    endtask

    int w_i = 0;

    task automatic generate_w();
        logic [31:0] data;
        logic [3:0] strb;
        int delay;

        data = $urandom();
        strb = random_strb(write_addrs[w_i]);
        w_i++;

        delay = $urandom_range(0, 10);

        repeat (delay) @(negedge clk);
        bus.send_w(data, strb);

        repeat ($urandom_range(0, 5)) @(negedge clk);
    endtask

    task automatic consume_bresp();
        int b_delay;
        logic [1:0] resp;

        b_delay = $urandom_range(0, 10);

        repeat (b_delay) @(negedge clk);
        bus.recv_b(resp);
    endtask

    task automatic generate_ar();
        // address, delay, protection
        logic [4:0] addr;
        logic [2:0] prot;
        int delay;

        addr = random_addr();
        prot = 3'($urandom_range(0, 7));
        delay = $urandom_range(0, 10);

        repeat (delay) @(negedge clk);
        bus.send_ar(addr, prot);

        repeat ($urandom_range(0, 5)) @(negedge clk);
    endtask

    task automatic consume_rresp();
        int delay;
        logic [31:0] data;
        logic [1:0] resp;

        delay = $urandom_range(0, 10);

        repeat (delay) @(negedge clk);
        bus.recv_r(data, resp);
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

        foreach (write_addrs[i]) begin
            write_addrs[i] = random_addr();
        end

        apply_reset();

        fork
            begin
                fork
                    repeat (1000) generate_aw();
                    repeat (1000) generate_w();
                    repeat (1000) consume_bresp();
                    repeat (1000) generate_ar();
                    repeat (1000) consume_rresp();
                join
            end
            generate_status();
        join_any
        disable fork;

        check(aw_queue.size() === 0, "AW queue must be empty");
        check(w_queue.size() === 0, "W queue must be empty");
        check(b_queue.size() === 0, "B queue must be empty");
        check(ar_queue.size() === 0, "AR queue must be empty");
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
