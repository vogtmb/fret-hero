// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// tb_beat_counter.v -- self-checking testbench for beat_counter
// Uses a tiny CLK_HZ so the numbers are easy: CLK_HZ = 3200, BPM = 150
//   -> add 4800 per clock, tick at 48000 -> exactly one tick every 10 clocks.
// Checks: tick spacing, 32 ticks per row, pos counts ticks, run=0 freezes,
// clear returns to 0.
// ============================================================================
`timescale 1ns/1ps
module tb_beat_counter;
    reg clk = 0, rst = 1, clear = 0, run = 0;
    wire tick, row_tick;
    wire [14:0] pos;
    integer errors = 0;

    beat_counter #(.CLK_HZ(3200)) dut (
        .clk(clk), .rst(rst), .clear(clear), .run(run), .bpm(8'd150),
        .tick(tick), .row_tick(row_tick), .pos(pos));

    always #20 clk = ~clk;

    integer clks_since_tick = 0, ticks_since_row = 0, ticks_seen = 0, rows_seen = 0;
    reg [14:0] pos_before;

    always @(negedge clk) begin
        clks_since_tick = clks_since_tick + 1;
        if (tick) begin
            if (ticks_seen > 0 && clks_since_tick != 10) begin
                errors = errors + 1;
                $display("FAIL: %0d clocks between ticks, expected 10", clks_since_tick);
            end
            clks_since_tick = 0;
            ticks_seen      = ticks_seen + 1;
            ticks_since_row = ticks_since_row + 1;
            if (pos != ticks_seen[14:0]) begin
                errors = errors + 1;
                $display("FAIL: pos = %0d after %0d ticks", pos, ticks_seen);
            end
            if (row_tick) begin
                if (ticks_since_row != 32) begin
                    errors = errors + 1;
                    $display("FAIL: %0d ticks in a row, expected 32", ticks_since_row);
                end
                if (pos[4:0] != 5'd0) begin
                    errors = errors + 1;
                    $display("FAIL: row_tick with phase %0d", pos[4:0]);
                end
                ticks_since_row = 0;
                rows_seen = rows_seen + 1;
            end
        end else if (row_tick) begin
            errors = errors + 1;
            $display("FAIL: row_tick without tick");
        end
    end

    initial begin
        repeat (3) @(posedge clk);
        rst <= 0; run <= 1;
        repeat (10 * 32 * 3 + 5) @(posedge clk);       // three rows
        if (rows_seen != 3) begin errors = errors + 1; $display("FAIL: saw %0d rows, expected 3", rows_seen); end

        // pause
        run <= 0;
        @(negedge clk); pos_before = pos;
        repeat (200) @(posedge clk);
        @(negedge clk);
        if (pos != pos_before) begin errors = errors + 1; $display("FAIL: pos moved while paused"); end

        // clear
        clear <= 1; @(posedge clk); clear <= 0; @(negedge clk);
        if (pos != 0) begin errors = errors + 1; $display("FAIL: clear did not zero pos"); end

        if (errors == 0) $display("PASS: tb_beat_counter");
        else             $display("FAIL: tb_beat_counter (%0d errors)", errors);
        $finish;
    end
endmodule
