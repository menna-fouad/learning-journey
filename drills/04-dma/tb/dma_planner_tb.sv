module dma_planner_tb;
    import dma_pkg::*;

    task automatic check_plan(
        input logic [31:0] addr,
        input logic [31:0] bytes_left,
        input logic [8:0] max_burst,
        input logic [8:0] expected_beats,
        input logic [10:0] expected_bytes
    );
        burst_plan plan;

        plan = plan_burst(addr, bytes_left, max_burst);

        assert (plan.beats == expected_beats && plan.burst_bytes == expected_bytes)
            else $fatal(1, "addr=%h bytes_left=%0d max_burst=%0d: expected (%0d, %0d), got (%0d, %0d)",
                        addr, bytes_left, max_burst, expected_beats, expected_bytes,
                        plan.beats, plan.burst_bytes);
    endtask

    initial begin
        // Aligned transfers
        check_plan('h1000, 4, 16, 1,   4);
        check_plan('h1000, 64, 16, 16,  64);
        check_plan('h1000, 128, 16, 16,  64);
        check_plan('h1000, 1024, 256, 256, 1024);

        // Partial last beat
        check_plan('h1000, 1, 16, 1, 1);
        check_plan('h1000, 3, 16, 1, 3);
        check_plan('h1000, 5, 16, 2, 5);
        check_plan('h1000, 63, 16, 16, 63);

        // Unaligned transfers
        check_plan('h1001, 8, 16, 3, 8);
        check_plan('h1002, 8, 16, 3, 8);
        check_plan('h1003, 8, 16, 3, 8);
        check_plan('h1001, 64, 16, 16, 63);
        check_plan('h1002, 64, 16, 16, 62);
        check_plan('h1003, 64, 16, 16, 61);

        // 4 KB boundary
        check_plan('h0FFC, 64,  16, 1, 4);
        check_plan('h0FF0, 160, 16, 4, 16);
        check_plan('h0FF1, 100, 16, 4, 15);
        check_plan('h0FFF, 64, 16, 1, 1);
        check_plan('h1000, 64, 16, 16, 64);

        // Single-beat burst limit
        check_plan('h1000, 64, 1, 1, 4);
        check_plan('h1001, 64, 1, 1, 3);
        check_plan('h1002, 64, 1, 1, 2);
        check_plan('h1003, 64, 1, 1, 1);

        $display("All burst planner tests passed");

        assert (calc_wstrb(32'h1000, 11'd4, 8'd0) == 4'b1111)
            else $fatal(1, "Aligned full beat failed");

        assert (calc_wstrb(32'h1001, 11'd3, 8'd0) == 4'b1110)
            else $fatal(1, "Unaligned first beat failed");

        assert (calc_wstrb(32'h1002, 11'd1, 8'd0) == 4'b0100)
            else $fatal(1, "Single byte transfer failed");

        assert (calc_wstrb(32'h1001, 11'd8, 8'd0) == 4'b1110)
            else $fatal(1, "Partial first beat failed");

        assert (calc_wstrb(32'h1001, 11'd8, 8'd1) == 4'b1111)
            else $fatal(1, "Intermediate full beat failed");

        assert (calc_wstrb(32'h1001, 11'd8, 8'd2) == 4'b0001)
            else $fatal(1, "Partial final beat failed");

        assert (calc_wstrb(32'h1000, 11'd6, 8'd1) == 4'b0011)
            else $fatal(1, "Aligned burst with partial final beat failed");

        $display("All WSTRB tests passed");

        $finish;
    end
endmodule
