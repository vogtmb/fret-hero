// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// game_fsm.v  --  the game's state machine
// ----------------------------------------------------------------------------
// RUBRIC: the "complex FSM".
//
//            press              row 12
//   TITLE ----------> COUNT -------------> PLAY <------+
//     ^                                   / |  \       | SW8 down
//     |                  rock meter = 0  /  |   \      |
//     |                                 v   |    +--> PAUSE
//     +------ press ------------- FAILED    |    SW8 up
//     |                                     | last row reached
//     +------ press ------------- RESULTS <-+
//
//   TITLE    song menu. SW1 and SW0 pick the song; any fret starts.
//            While here, the song clock, score and judging are held cleared.
//   COUNT    "3 2 1", one beat each. The song clock is already running, so
//            the first notes slide in during the countdown. Every chart
//            starts with 16 empty rows to make room for this.
//   PLAY     judging on.
//   PAUSE    song clock frozen.
//   FAILED   rock meter emptied: you lose.
//   RESULTS  song finished: you win.
//
//   Written in the standard two-block style: one clocked block that holds
//   the state, one combinational block that picks the next state.
//
// PORTS
//   any_press   in   pulse: any fret was pressed
//   sw_pause    in   pause switch level
//   row         in   current chart row
//   song_rows   in   length of the current song in rows
//   rock_empty  in   rock meter at zero
//   frame_tick  in   one pulse per video frame (for the lockout timer)
//   state       out  current state (encoding below; text_overlay uses it too)
// ============================================================================
module game_fsm (
    input  wire       clk,
    input  wire       rst,
    input  wire       any_press,
    input  wire       sw_pause,
    input  wire [9:0] row,
    input  wire [9:0] song_rows,
    input  wire       rock_empty,
    input  wire       frame_tick,
    output reg  [2:0] state
);
    localparam [2:0] S_TITLE   = 3'd0,
                     S_COUNT   = 3'd1,
                     S_PLAY    = 3'd2,
                     S_PAUSE   = 3'd3,
                     S_FAILED  = 3'd4,
                     S_RESULTS = 3'd5;

    localparam [9:0] COUNT_ROWS  = 10'd12;   // 3 beats of countdown
    localparam [5:0] LOCK_FRAMES = 6'd45;    // ignore presses for 0.75 s

    reg [2:0] next_state;

    // Lockout: after arriving on a menu screen, ignore fret presses for a
    // moment, so a player still mashing at the end of a song does not skip
    // the results screen without seeing it.
    reg [5:0] lock_count;
    wire      unlocked = (lock_count == LOCK_FRAMES);

    // ---- block 1: state register ----
    always @(posedge clk) begin
        if (rst) state <= S_TITLE;
        else     state <= next_state;
    end

    // ---- block 2: next-state logic ----
    always @(*) begin
        next_state = state;               // default: stay put (no latch)
        case (state)
            S_TITLE:   if (any_press && unlocked)   next_state = S_COUNT;
            S_COUNT:   if (row >= COUNT_ROWS)       next_state = S_PLAY;
            S_PLAY:    if (rock_empty)              next_state = S_FAILED;
                       else if (row >= song_rows)   next_state = S_RESULTS;
                       else if (sw_pause)           next_state = S_PAUSE;
            S_PAUSE:   if (!sw_pause)               next_state = S_PLAY;
            S_FAILED:  if (any_press && unlocked)   next_state = S_TITLE;
            S_RESULTS: if (any_press && unlocked)   next_state = S_TITLE;
            default:                                next_state = S_TITLE;
        endcase
    end

    // ---- lockout timer: restarts whenever the state changes ----
    always @(posedge clk) begin
        if (rst || (next_state != state))
            lock_count <= 6'd0;
        else if (frame_tick && !unlocked)
            lock_count <= lock_count + 6'd1;
    end
endmodule
