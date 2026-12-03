// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// tb_bin2bcd.v -- self-checking testbench for bin2bcd
// Feeds a list of numbers and compares each digit with the value worked out
// by the simulator using / and %.
// ============================================================================
`timescale 1ns/1ps
module tb_bin2bcd;
    reg clk = 0, rst = 1;
    reg  [19:0] bin = 0;
    wire [23:0] bcd;
    integer errors = 0;

    bin2bcd #(.WIDTH(20), .DIGITS(6)) dut (.clk(clk), .rst(rst), .bin(bin), .bcd(bcd));
    always #20 clk = ~clk;

    task check_value;
        input integer value;
        integer v, d;
        begin
            bin = value;
            repeat (50) @(posedge clk);       // two full conversions
            @(negedge clk);
            v = value;
            for (d = 0; d < 6; d = d + 1) begin
                if (bcd[4*d +: 4] != (v % 10)) begin
                    errors = errors + 1;
                    $display("FAIL: %0d digit %0d = %0d", value, d, bcd[4*d +: 4]);
                end
                v = v / 10;
            end
        end
    endtask

    initial begin
        repeat (3) @(posedge clk); rst <= 0;
        check_value(0);      check_value(7);      check_value(10);
        check_value(99);     check_value(100);    check_value(4095);
        check_value(65536);  check_value(123456); check_value(999999);
        check_value(500000); check_value(909090);
        if (errors == 0) $display("PASS: tb_bin2bcd");
        else             $display("FAIL: tb_bin2bcd (%0d errors)", errors);
        $finish;
    end
endmodule
