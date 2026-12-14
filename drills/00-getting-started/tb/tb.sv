`timescale 1ns/1ps
module tb;
    localparam int W = 8;

    logic clk, rst;
    logic [W-1:0] d;
    logic [W-1:0] q;

    always #5 clk = ~clk;  // 10 ns period = 100 MHz

    dut #(.W(W)) u_dut (
        .clk(clk),
        .rst(rst),
        .d(d),
        .q(q)
    );

    logic [W-1:0] expected;
    always_ff @(posedge clk)
        expected <= rst ? '0 : d;

    int errors = 0;

    initial begin
        $dumpfile("wave.vcd");
        $dumpvars(0, tb);

        clk = 1'b0;
         rst = 1'b1;
        d = '0;

        repeat (3) @(negedge clk);
        rst = 1'b0;

        repeat (200) begin
            @(negedge clk);
            if (q !== expected) begin
                errors++;
                $display("ERROR | t = %0t q = %h expected = %h", $time, q, expected);
            end
            d = W'($urandom);
        end

        if (errors == 0) $display("PASS");
        else $fatal(1, "FAIL: %0d mismatches", errors);
        $finish;
    end
endmodule
