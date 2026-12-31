`timescale 1ns/1ps
module mac_pe_tb #(
    parameter DATA_W = 8,
    parameter ACC_W  = 32,
    parameter VARIANT = 3
);
    localparam LATENCY = (VARIANT <= 3) ? VARIANT : 3;

    logic clk;
    logic rstn;

    logic clear, en;
    logic signed [DATA_W-1:0] a, b;

    logic signed [DATA_W-1:0] a_out, b_out;
    logic signed [ACC_W-1:0] acc_out;

    always #5 clk = ~clk;

    generate
        if (VARIANT == 1) begin : gen_a
            mac_pe_a #(
                .DATA_W(DATA_W),
                .ACC_W(ACC_W)
            ) dut (.*);
        end else if (VARIANT == 2) begin : gen_b
            mac_pe_b #(
                .DATA_W(DATA_W),
                .ACC_W(ACC_W)
            ) dut (.*);
        end else if (VARIANT == 3) begin : gen_c
            mac_pe_c #(
                .DATA_W(DATA_W),
                .ACC_W(ACC_W)
            ) dut (.*);
        end else if (VARIANT == 4) begin
            mac_pe_d #(
                .DATA_W(DATA_W),
                .ACC_W(ACC_W)
            ) dut (.*);
        end else begin : gen_invalid
            initial $fatal(1, "Invalid MAC variant");
        end
    endgenerate

    logic signed [ACC_W-1:0] expected_queue[$];

    logic signed [DATA_W-1:0] a_val, b_val;
    logic en_val, clear_val;

    logic signed [ACC_W-1:0] expected_val;
    logic signed [ACC_W-1:0] expected_acc;

    int file;
    int stimulus;
    int num_vectors = 0;
    int num_checked = 0;

    initial begin
        clk = 1'b0;
        rstn = 1'b0;
        
        clear = 1'b0;
        en = 1'b0;
        a = '0;
        b = '0;

        repeat (12) @(negedge clk);
        rstn = 1'b1;

        file = $fopen("vectors.txt", "r");
        if (file == 0)
            $fatal(1, "Failed to open vectors.txt");
        
        while (!$feof(file)) begin
            stimulus = $fscanf(file, "%d %d %d %d %d",
                               a_val, b_val, en_val, clear_val, expected_val);
            
            if (stimulus == 5) begin
                @(negedge clk);

                clear = clear_val;
                en = en_val;
                a = DATA_W'(a_val);
                b = DATA_W'(b_val);

                expected_queue.push_back(expected_val);
                num_vectors++;

                @(posedge clk); #1;

                assert (a_out === a && b_out === b)
                    else $fatal(1, "Incorrect operand forwarding");

                if (expected_queue.size() >= LATENCY) begin
                    expected_acc = expected_queue.pop_front();

                    assert (acc_out === expected_acc)
                        else $fatal(1,
                            "Incorrect accumulation: expected %0d, got %0d",
                            expected_acc, acc_out);

                    num_checked++;
                end else begin
                    assert (acc_out === '0)
                        else $fatal(1, "Premature accumulator update");
                end
            end else if (!$feof(file) || stimulus > 0) begin
                $fatal(1, "Malformed test vector");
            end
        end

        $fclose(file);

        while (expected_queue.size() > 0) begin
            @(negedge clk);

            clear = 1'b0;
            en = 1'b0;
            a = '0;
            b = '0;

            @(posedge clk);
            #1;

            expected_acc = expected_queue.pop_front();

            assert (acc_out === expected_acc)
                else $fatal(1, "Pipeline drain: expected %0d, got %0d",
                                expected_acc, acc_out);

            num_checked++;
        end

        assert (num_vectors == num_checked && num_vectors > 0)
            else $fatal(1, "Incorrect number of vectors checked");

        $display("PASS: Variant %0d — %0d vectors verified",
                VARIANT, num_checked);

        $finish;
    end
endmodule
