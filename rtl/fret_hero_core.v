// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// fret_hero_core.v  --  the whole game, independent of the board
// ----------------------------------------------------------------------------
// RUBRIC: "combination of the above": algorithm + VGA + audio + FSM in one
//   playable game.
//
// PURPOSE
//   Wires every game module together. Nothing in here knows DE1-SoC pin
//   names; the top-level file connects pins to this module's ports.
//
// MAP OF THIS FILE
//   1. Inputs       synchronizers, press detection
//   2. Game state   game_fsm, song select, song length/tempo
//   3. Song time    beat_counter (THE one clock everything follows)
//   4. Chart        three ROM copies: renderer / judge / melody
//   5. Judging      hit_checker, hit_flags
//   6. Scoring      score_logic, percent, BCD conversion
//   7. Audio        melody -> tone_gen -> audio_dac_if, plus i2c_config
//   8. Video        vga_sync, note_renderer, decoration, meter, text, color mux
//   9. LEDs / HEX
//
// ONE CLOCK
//   Everything, audio included, runs on the single 25 MHz clock, using
//   enable pulses (row_tick, frame_tick, sample_req) where things must
//   happen more slowly. With one clock there are no clock-domain crossings;
//   the only synchronizers are on signals from outside the chip.
//
// PORTS
//   clk            in   25 MHz
//   key_n [3:0]    in   KEY buttons, raw, active low. KEY3=green ... KEY0=blue
//   sw [9:0]       in   switches, raw:
//                         SW1,SW0 song select (0..3)   SW8 pause   SW9 reset
//   vga_*          out  video
//   aud_*          out  audio codec data/clock pins
//   i2c_scl        out  codec I2C clock
//   i2c_sda_oe     out  1 = pull the I2C data pin low
//   i2c_sda_in     in   I2C data pin as read back
//   ledr, hex0..5  out  LEDs and seven-segment displays
// ============================================================================
module fret_hero_core #(
    parameter HIT_WINDOW = 20,         // ticks either side of a note (max 30)
    parameter ROCK_HIT   = 2,          // rock meter gain per hit
    parameter ROCK_MISS  = 3,          // rock meter loss per miss
    parameter CLK_HZ     = 25000000
) (
    input  wire       clk,
    input  wire [3:0] key_n,
    input  wire [9:0] sw,

    output wire [7:0] vga_r,
    output wire [7:0] vga_g,
    output wire [7:0] vga_b,
    output wire       vga_hs,
    output wire       vga_vs,
    output wire       vga_blank_n,

    output wire       aud_xck,
    output wire       aud_bclk,
    output wire       aud_daclrck,
    output wire       aud_dacdat,
    output wire       i2c_scl,
    output wire       i2c_sda_oe,
    input  wire       i2c_sda_in,

    output wire [9:0] ledr,
    output wire [6:0] hex0,
    output wire [6:0] hex1,
    output wire [6:0] hex2,
    output wire [6:0] hex3,
    output wire [6:0] hex4,
    output wire [6:0] hex5
);
    // game_fsm state encoding (must match game_fsm.v and text_overlay.v)
    localparam [2:0] S_TITLE   = 3'd0,
                     S_CLEAR   = 3'd1,
                     S_COUNT   = 3'd2,
                     S_PLAY    = 3'd3,
                     S_PAUSE   = 3'd4,
                     S_FAILED  = 3'd5,
                     S_RESULTS = 3'd6,
                     S_RULES   = 3'd7;

    // ========================================================================
    // 1. INPUTS
    // ========================================================================
    wire [3:0] key_n_s;
    wire [9:0] sw_s;
    wire       sda_s;

    sync_2ff #(.WIDTH(4))  u_sync_key (.clk(clk), .d(key_n),      .q(key_n_s));
    sync_2ff #(.WIDTH(10)) u_sync_sw  (.clk(clk), .d(sw),         .q(sw_s));
    sync_2ff #(.WIDTH(1))  u_sync_sda (.clk(clk), .d(i2c_sda_in), .q(sda_s));

    wire       rst      = sw_s[9];      // SW9 up = reset (synchronous, active high)
    wire [1:0] sw_song  = sw_s[1:0];
    wire       sw_pause = sw_s[8];

    // Frets by lane: lane 0 = green = KEY3 (leftmost button). Pressed = 0 on
    // the pin, so invert.
    wire [3:0] fret;
    assign fret[0] = ~key_n_s[3];
    assign fret[1] = ~key_n_s[2];
    assign fret[2] = ~key_n_s[1];
    assign fret[3] = ~key_n_s[0];

    wire [3:0] fret_press;          // one pulse per press, per lane
    edge_detect #(.WIDTH(4)) u_edge_fret (.clk(clk), .rst(rst), .d(fret), .rise(fret_press));
    wire any_press = |fret_press;

    // ========================================================================
    // 2. GAME STATE
    // ========================================================================
    wire [2:0] state;
    wire       st_title   = (state == S_TITLE);
    wire       st_clear   = (state == S_CLEAR);
    wire       st_count   = (state == S_COUNT);
    wire       st_play    = (state == S_PLAY);
    wire       st_pause   = (state == S_PAUSE);
    wire       st_failed  = (state == S_FAILED);
    wire       st_results = (state == S_RESULTS);
    wire       st_end     = st_failed || st_results;
    wire       in_song    = st_count || st_play || st_pause;

    // Declared here because the FSM needs them; driven further down.
    wire [14:0] pos;                 // song position in ticks
    wire [9:0]  row = pos[14:5];     // current chart row
    wire        rock_empty;
    wire        frame_tick;
    reg         clear_done;

    // The song switches are only looked at on the title screen, so flipping
    // them in the middle of a song does nothing.
    reg [1:0] song;
    always @(posedge clk) begin
        if (rst)           song <= 2'd0;
        else if (st_title) song <= sw_song;
    end

    // Tempo and length of each song. song_info.v is GENERATED by
    // tools/chart2mif.py from the BPM line and row count of each chart.
    wire [7:0] bpm;
    wire [9:0] song_rows;

    song_info u_song_info (
        .song (song),
        .bpm  (bpm),
        .rows (song_rows)
    );

    game_fsm u_fsm (
        .clk        (clk),
        .rst        (rst),
        .any_press  (any_press),
        .sw_pause   (sw_pause),
        .clear_done (clear_done),
        .row        (row),
        .song_rows  (song_rows),
        .rock_empty (rock_empty),
        .frame_tick (frame_tick),
        .state      (state)
    );

    // ========================================================================
    // 3. SONG TIME
    // ========================================================================
    wire row_tick;

    beat_counter #(.CLK_HZ(CLK_HZ)) u_beat (
        .clk      (clk),
        .rst      (rst),
        .clear    (st_clear),
        .run      (st_count || st_play),    // frozen in PAUSE and on menus
        .bpm      (bpm),
        .tick     (),                       // not needed here
        .row_tick (row_tick),
        .pos      (pos)
    );

    // ========================================================================
    // 4. CHART (three copies of the ROM, one per reader)
    // ========================================================================
    wire [9:0]  render_row;   // row the current scanline shows
    wire [10:0] render_word;
    wire [9:0]  cand_row;     // row the hit checker is judging
    wire [10:0] cand_word;
    wire [10:0] row_word;     // row at the hit line right now (melody)

    chart_rom u_rom_render (.clk(clk), .addr({song, render_row}), .q(render_word));
    chart_rom u_rom_judge  (.clk(clk), .addr({song, cand_row}),   .q(cand_word));
    chart_rom u_rom_melody (.clk(clk), .addr({song, row}),        .q(row_word));

    // The ROM answers one clock after its address changes. 'row' changes on
    // the clock where row_tick = 1, so row_word is right one clock later.
    reg row_valid;
    always @(posedge clk) begin
        if (rst) row_valid <= 1'b0;
        else     row_valid <= row_tick;
    end

    // ========================================================================
    // 5. JUDGING
    // ========================================================================
    wire [3:0] hit_mask;
    wire [3:0] miss_mask;
    wire       wrong_press;
    wire       hc_flag_we;
    wire [9:0] hc_flag_addr;
    wire [3:0] hc_flag_data;

    hit_checker #(.HIT_WINDOW(HIT_WINDOW)) u_hit (
        .clk        (clk),
        .rst        (rst),
        .clear      (st_clear),
        .enable     (st_play),
        .pos        (pos),
        .fret_press (fret_press),
        .cand_row   (cand_row),
        .cand_word  (cand_word),
        .hit_mask   (hit_mask),
        .miss_mask  (miss_mask),
        .wrong_press  (wrong_press),
        .flag_we    (hc_flag_we),
        .flag_addr  (hc_flag_addr),
        .flag_data  (hc_flag_data)
    );

    // ---- hit flags, with a sweep that erases them in the CLEAR state ----
    reg [9:0] clear_addr;
    always @(posedge clk) begin
        if (rst || !st_clear) begin
            clear_addr <= 10'd0;
            clear_done <= 1'b0;
        end else begin
            clear_addr <= clear_addr + 10'd1;
            if (clear_addr == 10'd1023) clear_done <= 1'b1;
        end
    end

    wire       flag_we   = st_clear ? 1'b1       : hc_flag_we;
    wire [9:0] flag_addr = st_clear ? clear_addr : hc_flag_addr;
    wire [3:0] flag_data = st_clear ? 4'b0000    : hc_flag_data;
    wire [3:0] render_flags;

    hit_flags u_flags (
        .clk   (clk),
        .we    (flag_we),
        .waddr (flag_addr),
        .wdata (flag_data),
        .raddr (render_row),
        .rdata (render_flags)
    );

    // ========================================================================
    // 6. SCORING
    // ========================================================================
    wire [19:0] score;
    wire [9:0]  streak;
    wire [9:0]  best_streak;
    wire [2:0]  mult;
    wire [5:0]  rock;
    wire [9:0]  hits;
    wire [9:0]  total;

    score_logic #(.ROCK_HIT(ROCK_HIT), .ROCK_MISS(ROCK_MISS)) u_score (
        .clk         (clk),
        .rst         (rst),
        .clear       (st_clear),
        .hit_mask    (hit_mask),
        .miss_mask   (miss_mask),
        .wrong_press   (wrong_press),
        .score       (score),
        .streak      (streak),
        .best_streak (best_streak),
        .mult        (mult),
        .rock        (rock),
        .rock_empty  (rock_empty),
        .hits        (hits),
        .total       (total)
    );

    // ---- percent of notes hit = hits * 100 / total, worked out once when
    //      the song ends ----
    reg [2:0] state_q;
    always @(posedge clk) begin
        if (rst) state_q <= S_RULES;
        else     state_q <= state;
    end
    wire song_just_ended = st_end && (state_q != S_FAILED) && (state_q != S_RESULTS);

    // hits * 100 = hits*64 + hits*32 + hits*4 (shifts and adds, no multiplier)
    wire [16:0] hits_x100 = {1'b0, hits, 6'd0} + {2'b00, hits, 5'd0} + {5'd0, hits, 2'd0};
    wire [16:0] pct_quotient;
    wire        pct_done;

    divider #(.N(17), .D(10)) u_div (
        .clk      (clk),
        .rst      (rst),
        .start    (song_just_ended),
        .dividend (hits_x100),
        .divisor  (total),
        .quotient (pct_quotient),
        .done     (pct_done)
    );

    // no notes judged at all (failed instantly?) -> show 0, not garbage
    wire [6:0] percent = (total == 10'd0 || !pct_done) ? 7'd0 : pct_quotient[6:0];

    // ---- binary -> decimal digits for the displays ----
    wire [23:0] score_bcd;
    wire [15:0] streak_bcd;
    wire [11:0] pct_bcd;
    wire [9:0]  streak_shown = st_end ? best_streak : streak;

    bin2bcd #(.WIDTH(20), .DIGITS(6)) u_bcd_score  (.clk(clk), .rst(rst), .bin(score),        .bcd(score_bcd));
    bin2bcd #(.WIDTH(10), .DIGITS(4)) u_bcd_streak (.clk(clk), .rst(rst), .bin(streak_shown), .bcd(streak_bcd));
    bin2bcd #(.WIDTH(7),  .DIGITS(3)) u_bcd_pct    (.clk(clk), .rst(rst), .bin(percent),      .bcd(pct_bcd));

    // ========================================================================
    // 7. AUDIO
    // ========================================================================
    // ---- melody: follow the pitch field of the row at the hit line ----
    //   0 = silence, 127 = keep holding the last note, else a new note
    reg [6:0] mel_pitch;
    reg       mel_gate;      // a note is sounding
    reg       mel_note_on;   // pulse: a new note starts
    reg       mute;          // a note was missed: silent until the next hit

    always @(posedge clk) begin
        mel_note_on <= 1'b0;
        if (rst || st_clear) begin
            mel_pitch <= 7'd0;
            mel_gate  <= 1'b0;
            mute      <= 1'b0;
        end else begin
            if (row_valid) begin
                if (row_word[6:0] == 7'd0) begin
                    mel_gate <= 1'b0;
                end else if (row_word[6:0] != 7'd127) begin
                    mel_pitch   <= row_word[6:0];
                    mel_gate    <= 1'b1;
                    mel_note_on <= 1'b1;
                end
            end
            // the player hears their mistakes
            if (miss_mask != 4'b0000) mute <= 1'b1;
            if (hit_mask  != 4'b0000) mute <= 1'b0;
        end
    end

    // sound only while the song clock is running (not in PAUSE or menus)
    wire tone_gate = mel_gate && !mute && (st_count || st_play);

    wire [15:0] sample;
    wire        sample_req;

    tone_gen u_tone (
        .clk        (clk),
        .rst        (rst),
        .sample_req (sample_req),
        .pitch      (mel_pitch),
        .gate       (tone_gate),
        .note_on    (mel_note_on),
        .sample     (sample)
    );

    audio_dac_if u_dac (
        .clk         (clk),
        .rst         (rst),
        .sample      (sample),
        .sample_req  (sample_req),
        .aud_xck     (aud_xck),
        .aud_bclk    (aud_bclk),
        .aud_daclrck (aud_daclrck),
        .aud_dacdat  (aud_dacdat)
    );

    wire i2c_done;
    wire i2c_error;

    i2c_config u_i2c (
        .clk    (clk),
        .rst    (rst),
        .scl    (i2c_scl),
        .sda_oe (i2c_sda_oe),
        .sda_in (sda_s),
        .done   (i2c_done),
        .error  (i2c_error)
    );

    // ========================================================================
    // 8. VIDEO
    // ========================================================================
    wire [9:0] px;
    wire [9:0] py;
    wire       hsync_raw;
    wire       vsync_raw;
    wire       active_raw;

    vga_sync u_vga_sync (
        .clk        (clk),
        .rst        (rst),
        .x          (px),
        .y          (py),
        .hsync      (hsync_raw),
        .vsync      (vsync_raw),
        .active     (active_raw),
        .frame_tick (frame_tick)
    );

    // Copy the song position once per frame, between frames. If the notes
    // moved while a frame was being drawn, the top and bottom of the screen
    // would show different moments and the notes would look torn.
    reg [14:0] pos_frame;
    always @(posedge clk) begin
        if (rst)             pos_frame <= 15'd0;
        else if (frame_tick) pos_frame <= pos;
    end

    // "Just hit" flash: each lane's fret marker goes white for 6 frames.
    reg [2:0] flash_count [0:3];
    wire [3:0] flash = { flash_count[3] != 3'd0, flash_count[2] != 3'd0,
                         flash_count[1] != 3'd0, flash_count[0] != 3'd0 };
    integer n;
    always @(posedge clk) begin
        for (n = 0; n < 4; n = n + 1) begin
            if (rst || st_clear)
                flash_count[n] <= 3'd0;
            else if (hit_mask[n])
                flash_count[n] <= 3'd6;
            else if (frame_tick && flash_count[n] != 3'd0)
                flash_count[n] <= flash_count[n] - 3'd1;
        end
    end

    wire [23:0] hwy_rgb;
    wire        hwy_on;

    note_renderer u_renderer (
        .x          (px),
        .y          (py),
        .show       (in_song),
        .pos        (pos_frame),
        .row_addr   (render_row),
        .row_word   (render_word),
        .row_flags  (render_flags),
        .fret       (fret),
        .flash      (flash),
        .on_highway (hwy_on),
        .rgb        (hwy_rgb)
    );

    // ---- background decoration: music notes drifting slowly upward ----
    reg [10:0] decor_count;          // +1 per frame; top 10 bits = 1 pixel per 2 frames
    always @(posedge clk) begin
        if (rst)             decor_count <= 11'd0;
        else if (frame_tick) decor_count <= decor_count + 11'd1;
    end

    wire        decor_on;
    wire [23:0] decor_rgb;

    bg_decor u_decor (
        .x      (px),
        .y      (py),
        .scroll (decor_count[10:1]),
        .on     (decor_on),
        .rgb    (decor_rgb)
    );

    wire        meter_on;
    wire [23:0] meter_rgb;

    rock_meter_draw u_meter (
        .x    (px),
        .y    (py),
        .show (in_song),
        .rock (rock),
        .on   (meter_on),
        .rgb  (meter_rgb)
    );

    // countdown digit: rows 0-3 -> 3, rows 4-7 -> 2, rows 8-11 -> 1
    wire [1:0] countdown = 2'd3 - row[3:2];

    wire        text_cell;
    wire        text_on;
    wire [23:0] text_rgb;

    text_overlay u_text (
        .x          (px),
        .y          (py),
        .state      (state),
        .song       (song),
        .countdown  (countdown),
        .score_bcd  (score_bcd),
        .streak_bcd (streak_bcd),
        .pct_bcd    (pct_bcd),
        .mult       (mult),
        .cell_used  (text_cell),
        .text_on    (text_on),
        .text_rgb   (text_rgb)
    );

    // ---- final color, back to front: background/highway, decoration,
    //      meter, text. Then one register. The decoration is skipped on
    //      the highway and in any character cell that holds a letter. ----
    reg [23:0] rgb_next;
    always @(*) begin
        rgb_next = hwy_rgb;
        if (decor_on && !hwy_on && !text_cell) rgb_next = decor_rgb;
        if (meter_on)    rgb_next = meter_rgb;
        if (text_on)     rgb_next = text_rgb;
        if (!active_raw) rgb_next = 24'h00_00_00;   // monitor wants black here
    end

    // The color is registered, so it leaves one clock after px/py. Delay the
    // sync and blanking signals by the same one clock so they stay lined up.
    reg [23:0] rgb;
    reg        hsync_d;
    reg        vsync_d;
    reg        active_d;

    always @(posedge clk) begin
        if (rst) begin
            rgb      <= 24'h00_00_00;
            hsync_d  <= 1'b1;
            vsync_d  <= 1'b1;
            active_d <= 1'b0;
        end else begin
            rgb      <= rgb_next;
            hsync_d  <= hsync_raw;
            vsync_d  <= vsync_raw;
            active_d <= active_raw;
        end
    end

    assign vga_r       = rgb[23:16];
    assign vga_g       = rgb[15:8];
    assign vga_b       = rgb[7:0];
    assign vga_hs      = hsync_d;
    assign vga_vs      = vsync_d;
    assign vga_blank_n = active_d;

    // ========================================================================
    // 9. LEDS AND HEX DISPLAYS
    // ========================================================================
    reg [5:0] frame_count;       // heartbeat: bit 5 flips about once a second
    always @(posedge clk) begin
        if (rst)             frame_count <= 6'd0;
        else if (frame_tick) frame_count <= frame_count + 6'd1;
    end

    assign ledr[3:0] = ~key_n_s;         // LED above each key = fret held
    assign ledr[4]   = 1'b0;
    assign ledr[5]   = mute;             // melody muted after a miss
    assign ledr[6]   = frame_count[5];   // heartbeat
    assign ledr[7]   = i2c_done;         // audio codec configured
    assign ledr[8]   = i2c_error;        // audio codec did not answer
    assign ledr[9]   = 1'b0;

    // Score on HEX5..HEX0 (HEX5 = hundred-thousands)
    seven_seg u_hex0 (.digit(score_bcd[3:0]),   .seg(hex0));
    seven_seg u_hex1 (.digit(score_bcd[7:4]),   .seg(hex1));
    seven_seg u_hex2 (.digit(score_bcd[11:8]),  .seg(hex2));
    seven_seg u_hex3 (.digit(score_bcd[15:12]), .seg(hex3));
    seven_seg u_hex4 (.digit(score_bcd[19:16]), .seg(hex4));
    seven_seg u_hex5 (.digit(score_bcd[23:20]), .seg(hex5));

endmodule
