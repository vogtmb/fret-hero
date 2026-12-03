// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// tb_vga_sync.v  --  self-checking testbench for vga_sync
// ----------------------------------------------------------------------------
// Runs a little over two full frames and MEASURES the outputs like a monitor
// would, instead of peeking at the internal counters:
//   - clocks between HSYNC pulses          (expect 800)
//   - HSYNC pulse width, and that it is low (expect 96)
//   - column where HSYNC starts            (expect 656)
//   - clocks between VSYNC pulses          (expect 800*525 = 420000)
//   - VSYNC pulse width                    (expect 2 lines = 1600 clocks)
//   - row where VSYNC starts               (expect 490)
//   - visible pixels per frame             (expect 640*480 = 307200)
//   - frame_tick pulses per frame          (expect 1)
//   - 'active' never high outside x<640, y<480
// Prints PASS or FAIL.
// ============================================================================
`timescale 1ns/1ps

module tb_vga_sync;

    reg  clk = 1'b0;
    reg  rst = 1'b1;
    wire [9:0] x, y;
    wire hsync, vsync, active, frame_tick;

    vga_sync dut (
        .clk(clk), .rst(rst), .x(x), .y(y),
        .hsync(hsync), .vsync(vsync), .active(active), .frame_tick(frame_tick)
    );

    always #20 clk = ~clk;   // 40 ns period = 25 MHz

    integer errors = 0;

    // previous-cycle values, for edge detection
    reg hsync_q = 1'b1;
    reg vsync_q = 1'b1;

    integer h_period;        // clocks since the last HSYNC falling edge
    integer h_low;           // length of the current HSYNC low pulse
    integer v_period;        // clocks since the last VSYNC falling edge
    integer v_low;           // length of the current VSYNC low pulse
    integer active_count;    // visible pixels since the last VSYNC falling edge
    integer tick_count;      // frame_ticks since the last VSYNC falling edge
    integer h_edges_seen;    // HSYNC falling edges seen so far
    integer v_edges_seen;    // VSYNC falling edges seen so far
    integer frames_checked;

    task check;
        input [255:0] name;
        input integer got;
        input integer expected;
        begin
            if (got !== expected) begin
                errors = errors + 1;
                $display("FAIL: %0s = %0d, expected %0d (time %0t)",
                         name, got, expected, $time);
            end
        end
    endtask

    initial begin
        h_period = 0; h_low = 0; v_period = 0; v_low = 0;
        active_count = 0; tick_count = 0;
        h_edges_seen = 0; v_edges_seen = 0; frames_checked = 0;

        repeat (4) @(posedge clk);
        rst <= 1'b0;

        // 2 full frames measured between VSYNC edges needs 3 edges:
        // first edge at about line 490, then two more frames.
        repeat (420000 * 3) @(posedge clk);

        check("frames fully measured", frames_checked, 2);

        if (errors == 0) $display("PASS: tb_vga_sync");
        else             $display("FAIL: tb_vga_sync (%0d errors)", errors);
        $finish;
    end

    // Sample on the falling edge so the DUT outputs (which change on the
    // rising edge) are stable when we look at them.
    always @(negedge clk) begin
        if (!rst) begin
            // ---------- horizontal ----------
            h_period = h_period + 1;
            if (!hsync) h_low = h_low + 1;

            if (hsync_q && !hsync) begin                 // HSYNC falling edge
                check("hsync start column", x, 656);
                if (h_edges_seen > 0) check("hsync period", h_period, 800);
                h_period     = 0;
                h_edges_seen = h_edges_seen + 1;
            end
            if (!hsync_q && hsync) begin                 // HSYNC rising edge
                check("hsync low width", h_low, 96);
                h_low = 0;
            end

            // ---------- vertical ----------
            v_period = v_period + 1;
            if (!vsync)     v_low        = v_low + 1;
            if (active)     active_count = active_count + 1;
            if (frame_tick) tick_count   = tick_count + 1;

            if (vsync_q && !vsync) begin                 // VSYNC falling edge
                check("vsync start row", y, 490);
                if (v_edges_seen > 0) begin
                    check("vsync period",            v_period,     420000);
                    check("visible pixels / frame",  active_count, 307200);
                    check("frame_ticks / frame",     tick_count,   1);
                    frames_checked = frames_checked + 1;
                end
                v_period     = 0;
                active_count = 0;
                tick_count   = 0;
                v_edges_seen = v_edges_seen + 1;
            end
            if (!vsync_q && vsync) begin                 // VSYNC rising edge
                check("vsync low width", v_low, 1600);
                v_low = 0;
            end

            // ---------- active only inside the picture ----------
            if (active && !(x < 640 && y < 480)) begin
                errors = errors + 1;
                $display("FAIL: active high at x=%0d y=%0d", x, y);
            end
            if (!active && (x < 640 && y < 480)) begin
                errors = errors + 1;
                $display("FAIL: active low at x=%0d y=%0d", x, y);
            end

            // ---------- frame_tick position ----------
            if (frame_tick && !(x == 0 && y == 480)) begin
                errors = errors + 1;
                $display("FAIL: frame_tick at x=%0d y=%0d", x, y);
            end

            hsync_q = hsync;
            vsync_q = vsync;
        end
    end

endmodule
