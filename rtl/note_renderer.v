// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// note_renderer.v  --  draws the note highway and the scrolling notes
// ----------------------------------------------------------------------------
// RUBRIC: "challenging peripheral" (VGA) and "challenging algorithm".
//
// PURPOSE
//   Decides the highway color of every pixel. There is NO picture stored in
//   memory (no framebuffer). For the pixel (x, y) being drawn right now this
//   module works out, from the song position, WHICH CHART ROW that pixel is
//   showing, looks that row up in the chart ROM, and colors the pixel.
//
// THE KEY CALCULATION
//   Notes move 1 pixel per tick, and a note is on the hit line at the tick
//   it should be played. So a pixel that is d pixels ABOVE the hit line is
//   showing the chart d ticks in the FUTURE:
//
//        chart time of this pixel = pos + (HIT_Y - y)        [ticks]
//
//   A row is 32 ticks. Adding 16 first puts each row's note in the MIDDLE of
//   a 32-pixel band instead of at its edge:
//
//        p   = pos + 16 + HIT_Y - y
//        row = p / 32        which chart row this scanline shows (= p[14:5])
//        o   = p mod 32      0..31 inside the band; 16 = the note's center
//
//   Notice that row depends on y but not on x: one whole scanline shows one
//   chart row. So the ROM is read once per scanline (the address changes at
//   the start of the line; the data is back long before x reaches the
//   highway at x = 160).
//
// WHAT IS DRAWN (back to front)
//   lanes -> lane edges -> hit line -> fret markers -> notes
//   Notes already hit (hit_flags) are skipped. Notes that got past the hit
//   line without being hit are drawn dim.
//
// PORTS
//   x, y         in   pixel being drawn
//   show         in   1 = draw the highway (0 on menu screens: background only)
//   pos          in   song position in ticks, held steady for the whole frame
//   row_addr     out  chart row this scanline shows (to chart ROM + hit_flags)
//   row_word     in   chart word for that row
//   row_flags    in   hit flags for that row (bit per lane)
//   fret         in   frets held, by lane (lights the fret markers)
//   flash        in   lanes that were just hit (marker flashes white)
//   on_highway   out  1 = this pixel is inside the visible highway
//   rgb          out  pixel color {R,G,B}, combinational
// ============================================================================
module note_renderer #(
    // ---- geometry (pixels) ----
    parameter HWY_X0      = 160,   // left edge of the highway
    parameter LANE_W      = 80,    // width of one lane
    parameter EDGE_W      = 2,     // lane edge line thickness
    parameter HIT_Y       = 420,   // hit line, vertical center
    parameter HIT_HALF_T  = 2,     // hit line is 2*this thick
    parameter FRET_MARGIN = 12,    // lane edge to fret marker
    parameter FRET_HALF_H = 12,    // fret marker is 2*this tall
    parameter FRET_BORDER = 3,     // fret marker outline
    parameter NOTE_MARGIN = 10,    // lane edge to note
    parameter NOTE_HALF_H = 10,    // note is 2*this tall
    // ---- colors, 24-bit {R,G,B} ----
    parameter [23:0] COL_BG       = 24'h10_10_18,
    parameter [23:0] COL_EDGE     = 24'h50_50_50,
    parameter [23:0] COL_WHITE    = 24'hFF_FF_FF,
    parameter [23:0] COL_FRET_OFF = 24'h18_18_18,
    parameter [23:0] COL_GREEN    = 24'h00_C8_00,
    parameter [23:0] COL_RED      = 24'hE8_00_00,
    parameter [23:0] COL_YELLOW   = 24'hE8_D8_00,
    parameter [23:0] COL_BLUE     = 24'h00_60_FF
) (
    input  wire [9:0]  x,
    input  wire [9:0]  y,
    input  wire        show,
    input  wire [14:0] pos,

    output wire [9:0]  row_addr,
    input  wire [10:0] row_word,
    input  wire [3:0]  row_flags,

    input  wire [3:0]  fret,
    input  wire [3:0]  flash,

    output wire        on_highway,
    output reg  [23:0] rgb
);
    // ------------------------------------------------------------------
    // Step 1: which chart row does this scanline show?
    // 17 bits so that "before the start of the song" shows up as a
    // negative number (top bits set) instead of wrapping around.
    // ------------------------------------------------------------------
    localparam [16:0] P_OFFSET = HIT_Y + 16;

    wire [16:0] p         = {2'b00, pos} + P_OFFSET - {7'd0, y};
    wire        row_valid = (p[16:15] == 2'b00);
    wire [4:0]  o         = p[4:0];

    assign row_addr = p[14:5];

    // ------------------------------------------------------------------
    // Step 2: which lane is this pixel in, and how far across it?
    // (comparisons instead of dividing by 80)
    // ------------------------------------------------------------------
    reg        in_highway;
    reg [1:0]  lane;
    reg [9:0]  lane_x;       // 0 .. LANE_W-1

    always @(*) begin
        in_highway = (x >= HWY_X0) && (x < HWY_X0 + 4*LANE_W);
        if (x < HWY_X0 + LANE_W) begin
            lane   = 2'd0;
            lane_x = x - HWY_X0;
        end else if (x < HWY_X0 + 2*LANE_W) begin
            lane   = 2'd1;
            lane_x = x - (HWY_X0 + LANE_W);
        end else if (x < HWY_X0 + 3*LANE_W) begin
            lane   = 2'd2;
            lane_x = x - (HWY_X0 + 2*LANE_W);
        end else begin
            lane   = 2'd3;
            lane_x = x - (HWY_X0 + 3*LANE_W);
        end
    end

    assign on_highway = show && in_highway;

    // ------------------------------------------------------------------
    // Step 3: everything about this pixel's lane. The chart word holds one
    // note bit per lane in bits 7..10, so lane L's bit is row_word[7 + L].
    // ------------------------------------------------------------------
    reg [23:0] lane_color;

    always @(*) begin
        case (lane)
            2'd0:    lane_color = COL_GREEN;
            2'd1:    lane_color = COL_RED;
            2'd2:    lane_color = COL_YELLOW;
            default: lane_color = COL_BLUE;
        endcase
    end

    wire has_note   = row_word[7 + lane] && row_valid;
    wire was_hit    = row_flags[lane];
    wire lane_fret  = fret[lane];
    wire lane_flash = flash[lane];

    // dim = color / 8, half = color / 2 (shift each 8-bit channel right)
    wire [23:0] lane_dim  = { 3'b000, lane_color[23:19],
                              3'b000, lane_color[15:11],
                              3'b000, lane_color[7:3] };
    wire [23:0] lane_half = { 1'b0, lane_color[23:17],
                              1'b0, lane_color[15:9],
                              1'b0, lane_color[7:1] };

    // ------------------------------------------------------------------
    // Step 4: yes/no questions about this pixel
    // ------------------------------------------------------------------
    wire on_edge    = (lane_x < EDGE_W) || (lane_x >= LANE_W - EDGE_W);
    wire on_hitline = (y >= HIT_Y - HIT_HALF_T) && (y < HIT_Y + HIT_HALF_T);

    wire in_fret      = (lane_x >= FRET_MARGIN) &&
                        (lane_x <  LANE_W - FRET_MARGIN) &&
                        (y >= HIT_Y - FRET_HALF_H) &&
                        (y <  HIT_Y + FRET_HALF_H);
    wire in_fret_fill = (lane_x >= FRET_MARGIN + FRET_BORDER) &&
                        (lane_x <  LANE_W - FRET_MARGIN - FRET_BORDER) &&
                        (y >= HIT_Y - FRET_HALF_H + FRET_BORDER) &&
                        (y <  HIT_Y + FRET_HALF_H - FRET_BORDER);

    // ---- note: a box around o = 16 with its four corners nipped off ----
    wire box_x   = (lane_x >= NOTE_MARGIN) && (lane_x < LANE_W - NOTE_MARGIN);
    wire box_o   = (o >= 5'd16 - NOTE_HALF_H) && (o < 5'd16 + NOTE_HALF_H);
    wire near_lr = (lane_x < NOTE_MARGIN + 2) || (lane_x >= LANE_W - NOTE_MARGIN - 2);
    wire near_tb = (o < 5'd16 - NOTE_HALF_H + 2) || (o >= 5'd16 + NOTE_HALF_H - 2);
    wire corner  = near_lr && near_tb;
    wire in_note = has_note && !was_hit && box_x && box_o && !corner;

    // bright "gem" in the middle of the note
    wire in_gem  = (lane_x >= NOTE_MARGIN + 18) && (lane_x < LANE_W - NOTE_MARGIN - 18) &&
                   (o >= 5'd12) && (o < 5'd20);

    // a note that slid past the fret marker without being hit
    wire past_line = (y >= HIT_Y + FRET_HALF_H);

    // ------------------------------------------------------------------
    // Step 5: pick the color. Later "if"s overwrite earlier ones (layers).
    // ------------------------------------------------------------------
    always @(*) begin
        rgb = COL_BG;

        if (show && in_highway) begin
            rgb = lane_dim;                                    // lane
            if (on_edge)    rgb = COL_EDGE;                    // lane edges
            if (on_hitline) rgb = COL_WHITE;                   // hit line

            if (in_fret) begin                                 // fret marker
                if (in_fret_fill)
                    rgb = lane_flash ? COL_WHITE :
                          lane_fret  ? lane_color : COL_FRET_OFF;
                else
                    rgb = (lane_flash || lane_fret) ? COL_WHITE : lane_color;
            end

            if (in_note) begin                                 // note
                if (past_line) rgb = lane_half;                // missed: dim
                else           rgb = in_gem ? COL_WHITE : lane_color;
            end
        end
    end
endmodule
