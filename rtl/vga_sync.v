// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// vga_sync.v  --  VGA timing generator, 640x480 @ 60 Hz
// ----------------------------------------------------------------------------
// RUBRIC: part of the "challenging peripheral" (VGA).
//
// PURPOSE
//   A VGA monitor draws the picture one pixel at a time, left to right, top to
//   bottom, 60 times per second. It does not know where a line or a frame
//   starts unless we tell it with two pulses:
//       HSYNC  - one pulse per line   ("start a new line")
//       VSYNC  - one pulse per frame  ("go back to the top")
//   This module produces those pulses and also tells the rest of the design
//   which pixel (x, y) is being drawn right now.
//
// HOW IT WORKS
//   Two counters. h_cnt counts pixels across a line; when it wraps, v_cnt
//   counts one more line. Each line and each frame is longer than the visible
//   picture, because the monitor needs quiet time around the sync pulse:
//
//     one line (800 pixel clocks):
//       |<-- 640 visible -->|<- 16 front porch ->|<- 96 sync ->|<- 48 back ->|
//     one frame (525 lines):
//       |<-- 480 visible -->|<- 10 front porch ->|<-  2 sync ->|<- 33 back ->|
//
//   800 * 525 = 420,000 clocks per frame. At 25 MHz that is 59.5 frames/s.
//   For this video mode both sync pulses are ACTIVE LOW (normally 1, pulse 0).
//
// PORTS
//   clk         in   25 MHz pixel clock
//   rst         in   synchronous reset, active high
//   x [9:0]     out  current column, 0..799 (visible when 0..639)
//   y [9:0]     out  current row,    0..524 (visible when 0..479)
//   hsync       out  horizontal sync, active low
//   vsync       out  vertical sync, active low
//   active      out  1 while (x, y) is inside the visible 640x480 picture
//   frame_tick  out  1 for exactly one clock per frame, at the first clock
//                    after the last visible line. The game uses this as its
//                    "once per frame" heartbeat (animation, flashes, ...).
//
// TIMING NOTE
//   x, y, hsync, vsync and active all describe the SAME clock cycle. Whatever
//   computes the pixel color takes one clock to do so, so fret_hero_core
//   delays hsync/vsync/active by one clock to keep them lined up with color.
// ============================================================================
module vga_sync #(
    // Horizontal timing, in pixel clocks
    parameter H_VISIBLE = 640,
    parameter H_FRONT   = 16,
    parameter H_SYNC    = 96,
    parameter H_BACK    = 48,
    // Vertical timing, in lines
    parameter V_VISIBLE = 480,
    parameter V_FRONT   = 10,
    parameter V_SYNC    = 2,
    parameter V_BACK    = 33
) (
    input  wire       clk,
    input  wire       rst,
    output wire [9:0] x,
    output wire [9:0] y,
    output wire       hsync,
    output wire       vsync,
    output wire       active,
    output wire       frame_tick
);

    localparam H_TOTAL      = H_VISIBLE + H_FRONT + H_SYNC + H_BACK;  // 800
    localparam V_TOTAL      = V_VISIBLE + V_FRONT + V_SYNC + V_BACK;  // 525
    localparam H_SYNC_START = H_VISIBLE + H_FRONT;                    // 656
    localparam H_SYNC_END   = H_VISIBLE + H_FRONT + H_SYNC;           // 752
    localparam V_SYNC_START = V_VISIBLE + V_FRONT;                    // 490
    localparam V_SYNC_END   = V_VISIBLE + V_FRONT + V_SYNC;           // 492

    reg [9:0] h_cnt;   // pixel position within the line
    reg [9:0] v_cnt;   // line position within the frame

    always @(posedge clk) begin
        if (rst) begin
            h_cnt <= 10'd0;
            v_cnt <= 10'd0;
        end else if (h_cnt == H_TOTAL - 1) begin
            // End of a line: go back to the left edge and move down one line.
            h_cnt <= 10'd0;
            if (v_cnt == V_TOTAL - 1)
                v_cnt <= 10'd0;            // end of the frame: back to the top
            else
                v_cnt <= v_cnt + 10'd1;
        end else begin
            h_cnt <= h_cnt + 10'd1;
        end
    end

    assign x = h_cnt;
    assign y = v_cnt;

    // Active-low sync pulses: 0 only while the counter is inside the sync zone.
    assign hsync = ~((h_cnt >= H_SYNC_START) && (h_cnt < H_SYNC_END));
    assign vsync = ~((v_cnt >= V_SYNC_START) && (v_cnt < V_SYNC_END));

    assign active = (h_cnt < H_VISIBLE) && (v_cnt < V_VISIBLE);

    // First clock of the first non-visible line = "the frame was just drawn".
    assign frame_tick = (h_cnt == 10'd0) && (v_cnt == V_VISIBLE);

endmodule
