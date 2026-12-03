// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// tb_divider.v -- self-checking testbench for divider
// Checks hits*100/total style divisions against the simulator's own "/".
// ============================================================================
`timescale 1ns/1ps
module tb_divider;
    reg clk = 0, rst = 1, start = 0;
    reg  [16:0] dividend = 0;
    reg  [9:0]  divisor = 1;
    wire [16:0] quotient;
    wire done;
    integer errors = 0;

    divider #(.N(17), .D(10)) dut (.clk(clk), .rst(rst), .start(start),
        .dividend(dividend), .divisor(divisor), .quotient(quotient), .done(done));
    always #20 clk = ~clk;

    task check_div;
        input integer a;
        input integer b;
        begin
            @(negedge clk);
            dividend = a; divisor = b; start = 1;
            @(negedge clk);
            start = 0;
            if (done) begin errors = errors + 1; $display("FAIL: done still high after start"); end
            repeat (20) @(posedge clk);
            @(negedge clk);
            if (!done) begin errors = errors + 1; $display("FAIL: not done after 20 clocks"); end
            if (quotient != (a / b)) begin
                errors = errors + 1;
                $display("FAIL: %0d / %0d = %0d, expected %0d", a, b, quotient, a / b);
            end
        end
    endtask

    initial begin
        repeat (3) @(posedge clk); rst <= 0;
        check_div(0, 5);          check_div(100, 1);        check_div(12400, 124);
        check_div(8700, 124);     check_div(100, 3);        check_div(102300, 1023);
        check_div(33200, 332);    check_div(33100, 332);    check_div(99, 100);
        check_div(131071, 1);     check_div(5000, 1023);
        if (errors == 0) $display("PASS: tb_divider");
        else             $display("FAIL: tb_divider (%0d errors)", errors);
        $finish;
    end
endmodule
