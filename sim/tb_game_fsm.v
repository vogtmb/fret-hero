// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// tb_game_fsm.v -- self-checking testbench for game_fsm
// Walks every arrow in the state diagram:
//   RULES -> TITLE -> CLEAR -> COUNT -> PLAY -> PAUSE -> PLAY -> FAILED -> TITLE
//   TITLE -> ... -> PLAY -> RESULTS -> TITLE
// and checks that a press during the lockout time is ignored.
// frame_tick is pulsed every other clock so the 45-frame lockout is short.
// ============================================================================
`timescale 1ns/1ps
module tb_game_fsm;
    reg clk = 0, rst = 1;
    reg any_press = 0, sw_pause = 0, clear_done = 0, rock_empty = 0, frame_tick = 0;
    reg [9:0] row = 0;
    wire [2:0] state;
    integer errors = 0;

    localparam S_TITLE = 0, S_CLEAR = 1, S_COUNT = 2, S_PLAY = 3,
               S_PAUSE = 4, S_FAILED = 5, S_RESULTS = 6, S_RULES = 7;

    game_fsm dut (.clk(clk), .rst(rst), .any_press(any_press), .sw_pause(sw_pause),
        .clear_done(clear_done), .row(row), .song_rows(10'd100),
        .rock_empty(rock_empty), .frame_tick(frame_tick), .state(state));

    always #20 clk = ~clk;
    always @(posedge clk) frame_tick <= ~frame_tick;

    task expect_state;
        input [255:0] name; input integer want;
        begin
            repeat (2) @(posedge clk); @(negedge clk);
            if (state !== want) begin
                errors = errors + 1;
                $display("FAIL: %0s: state = %0d, expected %0d", name, state, want);
            end
        end
    endtask

    task press;
        begin @(negedge clk); any_press = 1; @(negedge clk); any_press = 0; end
    endtask

    task wait_lockout;
        begin repeat (120) @(posedge clk); end
    endtask

    task start_song;                 // TITLE -> PLAY
        begin
            wait_lockout; press;         expect_state("title -> clear", S_CLEAR);
            clear_done = 1;              expect_state("clear -> count", S_COUNT);
            clear_done = 0;
            row = 5;                     expect_state("still counting", S_COUNT);
            row = 12;                    expect_state("count -> play", S_PLAY);
        end
    endtask

    initial begin
        repeat (3) @(posedge clk); rst <= 0;
        expect_state("reset", S_RULES);

        press;                           // too soon after reset: ignored
        expect_state("press during lockout", S_RULES);
        wait_lockout; press;             expect_state("rules -> title", S_TITLE);

        start_song;
        sw_pause = 1;                    expect_state("play -> pause", S_PAUSE);
        row = 40;                        expect_state("paused stays paused", S_PAUSE);
        sw_pause = 0;                    expect_state("pause -> play", S_PLAY);
        rock_empty = 1;                  expect_state("play -> failed", S_FAILED);
        rock_empty = 0;
        press;                           expect_state("failed, press during lockout", S_FAILED);
        wait_lockout; press;             expect_state("failed -> title", S_TITLE);

        row = 0;
        start_song;
        row = 99;                        expect_state("not over yet", S_PLAY);
        row = 100;                       expect_state("play -> results", S_RESULTS);
        wait_lockout; press;             expect_state("results -> title", S_TITLE);

        if (errors == 0) $display("PASS: tb_game_fsm");
        else             $display("FAIL: tb_game_fsm (%0d errors)", errors);
        $finish;
    end
endmodule
