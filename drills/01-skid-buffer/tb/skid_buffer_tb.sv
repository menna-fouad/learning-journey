module skid_buffer_tb;
    logic clk, reset;

    logic in_valid, in_ready;
    logic [7:0] in_data;

    logic out_ready, out_valid;
    logic [7:0] out_data;

    skid_buffer dut(.*);

    always #5 clk = ~clk;

    int fail = 0;
    int tests = 0;

    task automatic check(
        input logic [7:0] exp_odata,
        input logic exp_ovalid,
        input logic exp_iready
    );
        tests++;

        if ((out_valid !== exp_ovalid) ||
            (in_ready !== exp_iready) ||
            (exp_ovalid && (out_data !== exp_odata))) begin
            fail++;
            $display("FAIL check %0d at %0t", tests, $time);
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

        @(negedge clk);
        @(negedge clk);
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

        if (fail > 0)
            $fatal(1, "FAILED %0d/%0d tests", fail, tests);
        else begin
            $display("ALL %0d TESTS PASSED", tests);
            $finish;
        end
    end
endmodule
