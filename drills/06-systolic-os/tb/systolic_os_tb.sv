`timescale 1ns/1ps
module systolic_os_tb #(
    parameter P = 4,
    parameter DATA_W = 8,
    parameter ACC_W = 32,
    parameter DIM_W = 16
);
    logic clk, rstn;
    always #5 clk = ~clk;

    logic start;
    logic [DIM_W-1:0] m, n, k;

    logic busy, done;

    logic signed [DATA_W-1:0] a_in [P];
    logic signed [DATA_W-1:0] b_in [P];

    logic input_valid, input_ready;

    logic [DIM_W-1:0] tile_row, tile_col;
    logic [$clog2(P+1)-1:0] row_active, col_active;

    logic signed [ACC_W-1:0] c_out [P][P];
    logic tile_valid, tile_ready;

    systolic_os #(
        .P(P),
        .DATA_W(DATA_W),
        .ACC_W(ACC_W),
        .DIM_W(DIM_W)
    ) dut (.*);

    int file;
    int num_cases;
    int scan_result;
    int tile_rows, tile_cols;
    int expected_rows, expected_cols;

    logic signed [ACC_W-1:0] expected [P][P];

    initial begin
        clk = 1'b0;
        rstn = 1'b0;
        start = 1'b0;

        input_valid = 1'b0;
        tile_ready = 1'b0;

        m = '0;
        n = '0;
        k = '0;

        a_in = '{default: '0};
        b_in = '{default: '0};

        repeat (12) @(negedge clk);
        rstn = 1'b1;

        file = $fopen("vectors.txt", "r");

        if (file == 0)
            $fatal(1, "Failed to open vectors.txt");

        if ($fscanf(file, "%d", num_cases) != 1)
            $fatal(1, "Failed to read case count");

        // Test case loop
        for (int t = 0; t < num_cases; ++t) begin
            scan_result = $fscanf(file, "%d %d %d", m, n, k);

            if (scan_result != 3)
                $fatal(1, "Malformed case header");

            if (m < 1 || n < 1 || k < 1)
                $fatal(1, "Invalid dimensions");

            tile_rows = (m - 1) / P + 1;
            tile_cols = (n - 1) / P + 1;

            // Start transaction
            @(negedge clk);
            start = 1'b1;

            @(negedge clk);
            start = 1'b0;

            // Process output tiles
            for (int r = 0; r < tile_rows; r++) begin
                for (int c = 0; c < tile_cols; c++) begin

                    // Send K operand vectors
                    for (int step = 0; step < k; step++) begin
                        @(negedge clk);
                        input_valid = 1'b0;

                        // Randomized input bubbles
                        repeat ($urandom_range(3, 0))
                            @(negedge clk);

                        for (int i = 0; i < P; i++) begin
                            if ($fscanf(file, "%d", a_in[i]) != 1)
                                $fatal(1, "Failed to read A operand");
                        end

                        for (int i = 0; i < P; i++) begin
                            if ($fscanf(file, "%d", b_in[i]) != 1)
                                $fatal(1, "Failed to read B operand");
                        end

                        input_valid = 1'b1;

                        // Wait for input handshake
                        do begin
                            @(posedge clk);
                        end while (!input_ready);
                    end

                    @(negedge clk);
                    input_valid = 1'b0;
                    tile_ready = 1'b0;

                    wait (tile_valid);

                    // Calculate expected active dimensions
                    expected_rows = (P < (m - r * P)) ? P : m - r * P;
                    expected_cols = (P < (n - c * P)) ? P : n - c * P;

                    // Verify tile coordinates
                    assert (tile_row == r && tile_col == c)
                        else $fatal(1, "Case %0d: Expected tile [%0d][%0d], got [%0d][%0d]",
                                        t, r, c, tile_row, tile_col);

                    // Verify active dimensions
                    assert (row_active == expected_rows && col_active == expected_cols)
                        else $fatal(1, "Case %0d: Incorrect active dimensions", t);

                    // Verify control signals
                    assert (tile_valid && busy && !input_ready && !done)
                        else $fatal(1, "Incorrect control while output is valid");

                    // Read and verify expected results
                    for (int i = 0; i < P; i++) begin
                        for (int j = 0; j < P; j++) begin
                            if ($fscanf(file, "%d", expected[i][j]) != 1)
                                $fatal(1, "Failed to read expected result");

                            if (i < expected_rows &&
                                j < expected_cols) begin

                                assert (c_out[i][j] === expected[i][j])
                                    else $fatal(1, "Case %0d: Tile[%0d][%0d] PE[%0d][%0d]: expected %0d, got %0d",
                                                    t, r, c, i, j, expected[i][j], c_out[i][j]);
                            end
                        end
                    end

                    // Randomized output backpressure
                    repeat ($urandom_range(5, 0)) begin
                        @(negedge clk);

                        assert (tile_valid && busy && !input_ready && !done)
                            else $fatal(1, "Incorrect control during backpressure");

                        assert (tile_row == r && tile_col == c)
                            else $fatal(1, "Tile coordinates changed during backpressure");

                        assert (row_active == expected_rows && col_active == expected_cols)
                            else $fatal(1, "Active dimensions changed during backpressure");

                        for (int i = 0; i < expected_rows; i++) begin
                            for (int j = 0; j < expected_cols; j++) begin
                                assert (c_out[i][j] === expected[i][j])
                                    else $fatal(1, "Case %0d: Output changed during backpressure at PE[%0d][%0d]",
                                                    t, i, j);
                            end
                        end
                    end

                    // Accept output tile
                    @(negedge clk);
                    tile_ready = 1'b1;

                    @(posedge clk); #1;

                    // Done must only assert after the final tile
                    assert (done === ((r == tile_rows - 1) && (c == tile_cols - 1)))
                        else $fatal(1, "Case %0d: Incorrect done signal", t);
                end
            end

            assert (busy === 1'b0)
                else $fatal(1, "Case %0d: DUT remained busy after completion", t);

            $display("PASS: Case %0d (M=%0d, N=%0d, K=%0d)", t, m, n, k);
        end

        $fclose(file);

        $display("PASS: All %0d cases", num_cases);
        $finish;
    end

    // Simulation timeout
    initial begin
        #10_000_000;
        $fatal(1, "TIMEOUT after 10,000,000 ns");
    end
endmodule
