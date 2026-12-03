// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// tb_hit_checker.v -- self-checking testbench for hit_checker
// ----------------------------------------------------------------------------
// The testbench sets 'pos' directly (no beat counter) and plays the part of
// the chart ROM with a small array. Test chart (center tick = row * 32):
//   row  4  green           row 12  yellow
//   row  8  red             row 16  green + red chord
// Word format: bit 7 = green, 8 = red, 9 = yellow, 10 = blue.
// Cases: early hit, second press on a used note (wrong_press), late hit,
// press outside the window (wrong_press, then miss), press on an empty row,
// a chord, and judging switched off. HIT_WINDOW is the default 20 ticks.
// ============================================================================
`timescale 1ns/1ps
module tb_hit_checker;
    reg clk = 0, rst = 1, clear = 0, enable = 0;
    reg  [14:0] pos = 0;
    reg  [3:0]  fret_press = 0;
    wire [9:0]  cand_row;
    reg  [10:0] cand_word = 0;
    wire [3:0]  hit_mask, miss_mask;
    wire        wrong_press, flag_we;
    wire [9:0]  flag_addr;
    wire [3:0]  flag_data;
    integer errors = 0;

    hit_checker dut (
        .clk(clk), .rst(rst), .clear(clear), .enable(enable), .pos(pos),
        .fret_press(fret_press), .cand_row(cand_row), .cand_word(cand_word),
        .hit_mask(hit_mask), .miss_mask(miss_mask), .wrong_press(wrong_press),
        .flag_we(flag_we), .flag_addr(flag_addr), .flag_data(flag_data));

    always #20 clk = ~clk;

    // ---- stand-in for the chart ROM (one clock of delay, like the real one) ----
    reg [10:0] rom [0:1023];
    integer i;
    initial begin
        for (i = 0; i < 1024; i = i + 1) rom[i] = 11'h000;
        rom[4]  = 11'b0001_0000000;     // green
        rom[8]  = 11'b0010_0000000;     // red
        rom[12] = 11'b0100_0000000;     // yellow
        rom[16] = 11'b0011_0000000;     // green + red
    end
    always @(posedge clk) cand_word <= rom[cand_row];

    // ---- "sticky" recorders: remember every pulse until cleared ----
    reg [3:0] got_hit, got_miss, got_flag_data;
    reg [9:0] got_flag_addr;
    reg       got_over, got_flag;
    task clear_got;
        begin
            got_hit = 0; got_miss = 0; got_over = 0;
            got_flag = 0; got_flag_addr = 0; got_flag_data = 0;
        end
    endtask
    always @(negedge clk) begin
        got_hit  = got_hit  | hit_mask;
        got_miss = got_miss | miss_mask;
        if (wrong_press) got_over = 1;
        if (flag_we) begin got_flag = 1; got_flag_addr = flag_addr; got_flag_data = flag_data; end
    end

    task expect4;
        input [255:0] name; input [3:0] got; input [3:0] want;
        begin
            if (got !== want) begin
                errors = errors + 1;
                $display("FAIL: %0s = %b, expected %b (time %0t)", name, got, want, $time);
            end
        end
    endtask

    task set_pos;                 // move the song position, let things settle
        input integer p;
        begin
            @(negedge clk); pos = p;
            repeat (4) @(posedge clk);
        end
    endtask

    task press;                   // one-clock fret press
        input [3:0] lanes;
        begin
            @(negedge clk); fret_press = lanes;
            @(negedge clk); fret_press = 0;
            repeat (3) @(posedge clk);
        end
    endtask

    initial begin
        clear_got;
        repeat (3) @(posedge clk); rst <= 0; enable <= 1;

        // 1. early but inside the window: row 4 center is tick 128; 110 is 18 early
        set_pos(110); clear_got; press(4'b0001);
        expect4("early hit",           got_hit, 4'b0001);
        expect4("early hit wrong_press", {3'b0, got_over}, 4'b0000);
        expect4("flag written",        {3'b0, got_flag}, 4'b0001);
        expect4("flag data",           got_flag_data, 4'b0001);
        if (got_flag_addr !== 10'd4) begin errors = errors + 1; $display("FAIL: flag addr %0d, expected 4", got_flag_addr); end

        // 2. same note again: already used, so it is a wrong press
        clear_got; press(4'b0001);
        expect4("second press hit",       got_hit, 4'b0000);
        expect4("second press wrong_press", {3'b0, got_over}, 4'b0001);

        // 3. window closes with the note hit: no miss
        clear_got; set_pos(149);
        expect4("no miss after hit", got_miss, 4'b0000);

        // 4. late but inside: row 8 center 256, 18 late
        set_pos(274); clear_got; press(4'b0010);
        expect4("late hit", got_hit, 4'b0010);

        // 5. outside the window (25 early for row 12, center 384): wrong_press,
        //    then the note goes by unhit: miss
        set_pos(359); clear_got; press(4'b0100);
        expect4("outside: no hit",    got_hit, 4'b0000);
        expect4("outside: wrong_press", {3'b0, got_over}, 4'b0001);
        set_pos(384); clear_got; set_pos(405);
        expect4("miss reported", got_miss, 4'b0100);

        // 6. press where there is no note at all (row 14, tick 448)
        set_pos(448); clear_got; press(4'b1000);
        expect4("empty row: wrong_press", {3'b0, got_over}, 4'b0001);
        expect4("empty row: no hit",    got_hit, 4'b0000);

        // 7. chord on row 16 (tick 512): both lanes on the same clock
        set_pos(512); clear_got; press(4'b0011);
        expect4("chord hit",       got_hit, 4'b0011);
        expect4("chord wrong_press", {3'b0, got_over}, 4'b0000);

        // 8. judging off: nothing may be reported
        enable = 0; set_pos(110); set_pos(128); clear_got; press(4'b1111); set_pos(160);
        expect4("disabled: hit",  got_hit, 4'b0000);
        expect4("disabled: miss", got_miss, 4'b0000);

        if (errors == 0) $display("PASS: tb_hit_checker");
        else             $display("FAIL: tb_hit_checker (%0d errors)", errors);
        $finish;
    end
endmodule
