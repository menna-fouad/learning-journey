`timescale 1ns/1ps
module systolic_mesh_tb #(
    parameter P = 2,
    parameter DATA_W = 8,
    parameter ACC_W = 32
);
    logic clk, rstn;
    always #5 clk = ~clk;

    logic signed [DATA_W-1:0] a_in [P];
    logic signed [DATA_W-1:0] b_in [P];

    logic input_valid;
    logic input_first;
    logic input_last;

    logic signed [DATA_W-1:0] a_out [P];
    logic signed [DATA_W-1:0] b_out [P];

    logic [P-1:0] a_valid_out;
    logic [P-1:0] a_first_out;
    logic [P-1:0] a_last_out;

    logic [P-1:0] b_valid_out;
    logic [P-1:0] b_first_out;
    logic [P-1:0] b_last_out;

    logic pe_active [P][P];
    logic signed [ACC_W-1:0] c_out [P][P];
    logic pe_done [P][P];

    skew_network #(
        .P(P),
        .DATA_W(DATA_W)
    ) network (.*);

    systolic_mesh #(
        .P(P),
        .DATA_W(DATA_W),
        .ACC_W(ACC_W)
    ) mesh (
        .clk(clk),
        .rstn(rstn),
        .a_in(a_out),
        .b_in(b_out),
        .a_valid_in(a_valid_out),
        .a_first_in(a_first_out),
        .a_last_in(a_last_out),
        .b_valid_in(b_valid_out),
        .b_first_in(b_first_out),
        .b_last_in(b_last_out),
        .pe_active(pe_active),
        .c_out(c_out),
        .pe_done(pe_done)
    );

    int file;
    int num_cases;
    int m, n, k;
    int row_active, col_active;
    int scan_result;

    logic signed [ACC_W-1:0] expected [P][P];
    initial begin
        clk = 1'b0;
        rstn = 1'b0;

        input_valid = 1'b0;
        input_first = 1'b0;
        input_last  = 1'b0;

        a_in = '{default: '0};
        b_in = '{default: '0};
        pe_active = '{default: '{default: 1'b0}};

        repeat (3) @(negedge clk);
        rstn = 1'b1;

        file = $fopen("vectors.txt", "r");
        if (file == 0)
            $fatal(1, "Failed to open vectors.txt");

        if ($fscanf(file, "%d", num_cases) != 1)
            $fatal(1, "Failed to read case count");

        for (int t = 0; t < num_cases; t++) begin
            scan_result = $fscanf(file, "%d %d %d", m, n, k);

            if (scan_result != 3)
                $fatal(1, "Malformed case header");

            if (m > P || n > P || m < 1 || n < 1 || k < 1)
                $fatal(1, "Invalid single-tile dimensions");

            row_active = m;
            col_active = n;

            // Configure active PEs
            for (int i = 0; i < P; i++) begin
                for (int j = 0; j < P; j++) begin
                    pe_active[i][j] = (i < row_active && j < col_active);
                end
            end

            // Send K operand vectors
            for (int step = 0; step < k; step++) begin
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
                input_first = (step == 0);
                input_last  = (step == k-1);
            end

            @(negedge clk);
            input_valid = 1'b0;
            input_first = 1'b0;
            input_last  = 1'b0;

            // Wait for the last active PE, with timeout
            begin
                int timeout;
                timeout = 0;

                while (!pe_done[row_active-1][col_active-1]) begin
                    @(negedge clk);
                    timeout++;

                    if (timeout > 2*P + 3)
                        $fatal(1, "Case %0d: Completion timeout", t);
                end
            end

            // Read expected results and compare active PEs
            for (int i = 0; i < P; i++) begin
                for (int j = 0; j < P; j++) begin
                    if ($fscanf(file, "%d", expected[i][j]) != 1)
                        $fatal(1, "Failed to read expected result");

                    if (pe_active[i][j]) begin
                        assert (c_out[i][j] === expected[i][j])
                            else $fatal(1, "Case %0d: PE[%0d][%0d]: expected %0d, got %0d",
                                            t, i, j, expected[i][j], c_out[i][j]);
                    end
                end
            end

            $display("PASS: Case %0d (M=%0d, N=%0d, K=%0d)", t, m, n, k);
        end

        $fclose(file);
        $display("PASS: All %0d cases", num_cases);
        $finish;
    end
endmodule
