module skid_buffer_tb;
    logic clk, reset;

    logic in_valid, in_ready;
    logic [7:0] in_data;

    logic out_ready, out_valid;
    logic [7:0] out_data;

    skid_buffer dut(.*);

    always #5 clk = ~clk;

    int errors = 0;

    // montior

    logic [7:0] expected [$];
    logic [7:0] exp_data;
    int accepted;
    int delivered;
    int delivered_start, delivered_target;
    bit check_throughput;

    logic o_stalled, i_stalled;
    logic [7:0] o_data_prev, i_data_prev;

    always @(posedge clk) begin
        if (reset) begin
            expected.delete();

            o_stalled <= 1'b0;
            i_stalled <= 1'b0;

            accepted <= 0;
            delivered <= 0;
        end else begin
            if (check_throughput && delivered > delivered_start && delivered < delivered_target) begin
                assert (out_valid && out_ready)
                    else $fatal(1, "Throughput gap at %0t: delivered=%0d target=%0d",
                                $time, delivered, delivered_target);
            end
            if (o_stalled && !(out_valid && out_data === o_data_prev)) begin
                $display("FAIL | out_valid/out_data changed during a stall");
                errors++;
            end

            if (i_stalled && !(in_valid && in_data === i_data_prev)) begin
                $display("FAIL | Testbench changed in_valid/in_data during a stall");
                errors++;
            end

            // spurious valid (check first before popping)
            if (expected.size() == 0 && out_valid) begin
                $display("FAIL | Spurious out_valid when expected buffer is empty");
                errors++;
            end

            // scoreboard (pop first then push)
            if (out_ready && out_valid && expected.size() > 0) begin
                exp_data = expected.pop_front();
                delivered++;
                if (exp_data !== out_data) begin
                    $display("FAIL | exp_data=%0h, out_data=%0h", exp_data, out_data);
                    errors++;
                end
            end

            if (in_valid && in_ready) begin
                expected.push_back(in_data);
                accepted++;
            end

            o_stalled <= out_valid && !out_ready;
            i_stalled <= in_valid && !in_ready;
            o_data_prev <= out_data;
            i_data_prev <= in_data;
        end
    end

    // drivers
    logic rand_en; // enable randomized tests
    real probs[4] = '{0.10, 0.50, 0.90, 1.00};

    real p_out = 0.50; // 50% probability
    always @(negedge clk) begin
        if (rand_en)
            out_ready <= ($urandom_range(0, 999) < int'(p_out * 1000));
    end
    
    real p_in = 0.50;
    always @(negedge clk) begin
        if (rand_en && !i_stalled) begin
            if (($urandom_range(0, 999) < int'(p_in * 1000))) begin
                in_valid <= 1'b1;
                in_data <= reset ? 8'h00 : in_data + 1;
            end else begin
                in_valid <= 1'b0;
                in_data <= in_data;
            end
        end
    end

    localparam int WATCHDOG_LIMIT = 500_000;
    bit run_active;
    int run_cycles;

    always @(posedge clk) begin
        if (run_active) begin
            run_cycles <= run_cycles + 1;
            if (run_cycles + 1 >= WATCHDOG_LIMIT)
                $fatal(1, "Watchdog timeout: random=%0b accepted=%0d delivered=%0d queued=%0d",
                       rand_en, accepted, delivered, expected.size());
        end else begin
            run_cycles <= 0;
        end
    end

    task run_randomized_test(
        input real prob_in, prob_out,
        input int n_transfers
    );
        int target;
        target = accepted + n_transfers;

        check_throughput = (prob_in == 1.0 && prob_out == 1.0);
        delivered_start = delivered;
        delivered_target = target;

        run_active = 1'b1;
        @(posedge clk);
        rand_en = 1'b1;
        p_in = prob_in;
        p_out = prob_out;

        wait ((accepted >= target) || (errors >= 5));

        rand_en = 1'b0;
        @(negedge clk);
        in_valid = 1'b0;
        out_ready = 1'b1;

        if (errors > 0)
            $fatal(1, "FAILED at p_in=%0.2f p_out=%0.2f: %0d errors (accepted=%0d delivered=%0d queued=%0d)",
                   prob_in, prob_out, errors, accepted, delivered, expected.size());

        while (expected.size() != 0 && errors == 0)
            @(negedge clk);

        if (errors > 0)
            $fatal(1, "FAILED during drain at p_in=%0.2f p_out=%0.2f : %0d errors (accepted=%0d delivered=%0d queued=%0d)",
                   prob_in, prob_out, errors, accepted, delivered, expected.size());

        run_active = 1'b0;

        $display("p_in=%0.2f p_out=%0.2f | accepted=%0d delivered=%0d",
                prob_in, prob_out, accepted, delivered);

        if (accepted != target || delivered != target)
            $fatal(1, "Count mismatch: target=%0d accepted=%0d delivered=%0d",
                    target, accepted, delivered);
        if (out_valid !== 1'b0)
            $fatal(1, "Output still valid after drain");
        
        $display("target=%0d accepted=%0d delivered=%0d",
                target, accepted, delivered);
    endtask

    task automatic check(
        input logic [7:0] exp_odata,
        input logic exp_ovalid,
        input logic exp_iready
    );
        if ((out_valid !== exp_ovalid) ||
            (in_ready !== exp_iready) ||
            (exp_ovalid && (out_data !== exp_odata))) begin
            errors++;
            $display("FAIL check at %0t", $time);
            $display("expected: out_valid=%b in_ready=%b out_data=%h",
                    exp_ovalid, exp_iready, exp_odata);
            $display("     got: out_valid=%b in_ready=%b out_data=%h",
                    out_valid, in_ready, out_data);
        end
    endtask

    initial begin
        clk = 0; reset = 1;
        in_valid = 1'b0;
        in_data = 8'b0;
        out_ready = 1'b0;

        repeat (2) @(negedge clk);
        check('0, 1'b0, 1'b1);

        reset = 0;
        in_valid = 1'b1;
        in_data = 8'hAA;
        @(negedge clk);
        check(8'hAA, 1'b1, 1'b1);

        in_valid = 1'b1;
        in_data = 8'hBB;
        @(negedge clk);
        check(8'hAA, 1'b1, 1'b0);

        in_valid = 1'b1;
        in_data = 8'hCC;
        @(negedge clk);
        check(8'hAA, 1'b1, 1'b0);

        out_ready = 1'b1;
        @(negedge clk);
        check(8'hBB, 1'b1, 1'b1);

        @(negedge clk);
        check(8'hCC, 1'b1, 1'b1);
        in_valid = 1'b0;

        @(negedge clk);
        check(8'hCC, 1'b0, 1'b1);

        foreach (probs[i]) begin
            foreach (probs[j]) begin
                run_randomized_test(probs[i], probs[j], 10_000);
                @(posedge clk);
                @(negedge clk);
            end
        end

        check_throughput = 0;

        // reset mid-stream directed test
        @(negedge clk); out_ready = 1'b0;
        
        in_valid = 1'b1; in_data = 8'hAA;
        @(negedge clk); check(8'hAA, 1'b1, 1'b1);

        in_valid = 1'b1; in_data = 8'hBB;
        @(negedge clk); check(8'hAA, 1'b1, 1'b0);

        reset = 1'b1; // reset while buffer is full
        in_valid = 0;
        @(negedge clk); check(8'hxx, 1'b0, 1'b1);

        // check that the scoreboard also cleared its contents
        if (expected.size() != 0 || accepted != 0 || delivered != 0)
            $fatal(1, "Reset did not clear scoreboard: queued=%0d accepted=%0d delivered=%0d",
                expected.size(), accepted, delivered);

        reset = 1'b0;
        out_ready = 1'b1;
        in_valid = 1'b1; in_data = 8'hCC;
        @(negedge clk); check(8'hCC, 1'b1, 1'b1);

        in_valid = 1'b0;
        @(negedge clk); check(8'hxx, 1'b0, 1'b1);

        if (errors > 0)
            $fatal(1, "FAILED | %0d errors", errors);
        else begin
            $display("ALL TESTS PASSED");
            $finish;
        end
    end
endmodule
