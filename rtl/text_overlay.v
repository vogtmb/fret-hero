// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// text_overlay.v  --  all the words and numbers on screen
// ----------------------------------------------------------------------------
// RUBRIC: part of the "challenging peripheral" (VGA).
//
// PURPOSE
//   Draws text on top of everything else: the title menu, the hit counter
//   during play, the countdown, PAUSED, and the YOU WIN / YOU LOSE screens.
//
// HOW IT WORKS
//   The 640x480 screen is treated as a grid of 16x16-pixel cells:
//   40 columns by 30 rows. Characters are 8x8 dots, drawn at double size.
//       col  = x / 16      row  = y / 16        which cell
//       x[3:1], y[3:1]                           which dot inside the cell
//   Step 1: a big "if" list decides WHICH CHARACTER (if any) belongs in this
//           cell, depending on the game state.          -> ch, color
//   Step 2: font_rom gives that character's row of 8 dots.
//   Step 3: pick the one dot for this pixel. If it is set, text_on = 1.
//
//   Strings are written directly as Verilog string constants. put() places
//   one at a starting column and returns the letter for the current column
//   (or a space if this column is outside the string). Numbers arrive as
//   BCD digits (from bin2bcd), and a digit d is printed as "0" + d.
//
// PORTS
//   x, y         in   pixel being drawn
//   state        in   game state (same encoding as game_fsm)
//   song         in   selected song (0..3)
//   countdown    in   3, 2 or 1 during the countdown
//   hits_bcd     in   notes hit, 4 BCD digits (3 are shown)
//   total_bcd    in   notes judged, 4 BCD digits (3 are shown)
//   text_on      out  1 = this pixel is part of a letter
//   text_rgb     out  the letter's color
// ============================================================================
module text_overlay (
    input  wire [9:0]  x,
    input  wire [9:0]  y,
    input  wire [2:0]  state,
    input  wire [1:0]  song,
    input  wire [1:0]  countdown,
    input  wire [15:0] hits_bcd,
    input  wire [15:0] total_bcd,
    output wire        text_on,
    output wire [23:0] text_rgb
);
    localparam [2:0] S_TITLE   = 3'd0,
                     S_COUNT   = 3'd1,
                     S_PLAY    = 3'd2,
                     S_PAUSE   = 3'd3,
                     S_FAILED  = 3'd4,
                     S_RESULTS = 3'd5;

    localparam [23:0] WHITE  = 24'hFF_FF_FF,
                      GREY   = 24'h90_90_90,
                      YELLOW = 24'hFF_E0_00,
                      GREEN  = 24'h20_E0_20,
                      RED    = 24'hFF_30_30;

    localparam [7:0] BLANK = 8'h20;     // ASCII space

    // The character of string 's' (length 'len', first letter in column
    // 'start') that falls in column 'c'; a space if c is outside the string.
    // A Verilog string constant keeps its LAST letter in bits [7:0], so
    // letter n from the left sits (len-1-n) bytes up. Up to 40 characters.
    function [7:0] put;
        input [8*40-1:0] s;
        input [5:0]      len;
        input [5:0]      start;
        input [5:0]      c;
        reg   [5:0]      k;
        begin
            k = len - 6'd1 - (c - start);
            if (c >= start && c < start + len)
                put = s[{k, 3'b000} +: 8];
            else
                put = BLANK;
        end
    endfunction

    // Three-digit number from 4 BCD digits, first digit in column 'start':
    // the character for column 'c' (digit 2 = hundreds ... digit 0 = ones).
    function [7:0] num3;
        input [15:0] b;
        input [5:0]  start;
        input [5:0]  c;
        reg   [1:0]  k;
        begin
            k    = 2'd2 - (c[1:0] - start[1:0]);
            num3 = 8'h30 + {4'd0, b[{k, 2'b00} +: 4]};
        end
    endfunction

    wire [5:0] col = x[9:4];     // 0..39 on screen
    wire [4:0] row = y[8:4];     // 0..29 on screen

    reg [7:0]  ch;
    reg [23:0] color;

    always @(*) begin
        ch    = BLANK;
        color = WHITE;

        case (state)
            // --------------------------------------------------------
            S_TITLE: begin
                if (row == 5'd4) begin ch = put("FRET HERO", 6'd9, 6'd15, col); color = YELLOW; end

                if (row == 5'd9) begin
                    color = (song == 2'd0) ? GREEN : GREY;
                    ch = put("ODE TO JOY", 6'd10, 6'd10, col);
                    if (col == 6'd8 && song == 2'd0) ch = ">";
                end
                if (row == 5'd11) begin
                    color = (song == 2'd1) ? GREEN : GREY;
                    ch = put("FUR ELISE", 6'd9, 6'd10, col);
                    if (col == 6'd8 && song == 2'd1) ch = ">";
                end
                if (row == 5'd13) begin
                    color = (song == 2'd2) ? GREEN : GREY;
                    ch = put("MOUNTAIN KING", 6'd13, 6'd10, col);
                    if (col == 6'd8 && song == 2'd2) ch = ">";
                end
                if (row == 5'd15) begin
                    color = (song == 2'd3) ? GREEN : GREY;
                    ch = put("BUMBLEBEE", 6'd9, 6'd10, col);
                    if (col == 6'd8 && song == 2'd3) ch = ">";
                end

                if (row == 5'd20) begin ch = put("SW1 AND SW0 PICK THE SONG", 6'd25, 6'd7, col); color = GREY; end
                if (row == 5'd22) ch = put("PRESS ANY FRET", 6'd14, 6'd13, col);
            end

            // --------------------------------------------------------
            S_COUNT, S_PLAY, S_PAUSE: begin
                // left of the highway: notes hit so far
                if (row == 5'd3) begin ch = put("HITS", 6'd4, 6'd2, col); color = GREY; end
                if (row == 5'd4 && col >= 6'd2 && col < 6'd5)
                    ch = num3(hits_bcd, 6'd2, col);
                // right of the highway: label above the rock meter
                if (row == 5'd3) begin
                    if (col >= 6'd32) begin ch = put("ROCK", 6'd4, 6'd32, col); color = GREY; end
                end
                // on the highway
                if (state == S_COUNT) begin
                    if (row == 5'd11) ch = put("GET READY", 6'd9, 6'd15, col);
                    if (row == 5'd13 && col == 6'd19) begin
                        ch = 8'h30 + {6'd0, countdown};   color = YELLOW;
                    end
                end
                if (state == S_PAUSE) begin
                    if (row == 5'd13) begin ch = put("PAUSED", 6'd6, 6'd17, col); color = YELLOW; end
                end
            end

            // --------------------------------------------------------
            S_FAILED, S_RESULTS: begin
                if (row == 5'd8) begin
                    if (state == S_FAILED) begin ch = put("YOU LOSE", 6'd8, 6'd16, col); color = RED;   end
                    else                   begin ch = put("YOU WIN",  6'd7, 6'd16, col); color = GREEN; end
                end
                // "NOTES HIT  089/124"
                if (row == 5'd13) begin
                    if (col < 6'd20) begin ch = put("NOTES HIT", 6'd9, 6'd10, col); color = GREY; end
                    if (col >= 6'd22 && col < 6'd25) ch = num3(hits_bcd,  6'd22, col);
                    if (col == 6'd25)                ch = "/";
                    if (col >= 6'd26 && col < 6'd29) ch = num3(total_bcd, 6'd26, col);
                end
                if (row == 5'd21) ch = put("PRESS ANY FRET", 6'd14, 6'd13, col);
            end

            default: ch = BLANK;
        endcase
    end

    // ---- look up the dots and pick this pixel's dot ----
    wire [7:0] dots;

    font_rom u_font (
        .addr ({ch[6:0], y[3:1]}),
        .data (dots)
    );

    // bit 7 is the leftmost dot; x[3:1] counts dots from the left
    wire dot = dots[3'd7 - x[3:1]];

    wire on_screen = (x < 10'd640) && (y < 10'd480);

    assign text_on  = dot && on_screen;
    assign text_rgb = color;
endmodule
