// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// tone_gen.v  --  turns a pitch number into sound samples
// ----------------------------------------------------------------------------
// RUBRIC: part of the "challenging peripheral" (audio).
//
// HOW A TONE IS MADE (phase accumulator, also called DDS)
//   'phase' is a 24-bit number treated as an angle: 0 = 0 degrees, 2^24 =
//   360 degrees. Every sample it grows by a "tuning word". A bigger tuning
//   word goes round the circle faster = higher note:
//        frequency = tuning_word * sample_rate / 2^24
//   The top 6 bits of the angle pick one of 64 entries of a sine table.
//   The tuning word for each MIDI note (A4 = 440 Hz, equal temperament)
//   comes from a 128-entry table, data/tuning.mem. Both tables are made by
//   tools/make_tables.py for the real sample rate of 48,828 Hz.
//
// ENVELOPE (why notes do not click)
//   Switching a sine on or off instantly makes a click. 'env' (0..255) is a
//   volume that the sine is multiplied by:
//       note starts  -> ramps up to full in about 0.7 ms (attack)
//       note held    -> fades slowly toward a quieter level, like a plucked
//                       string (decay)
//       gate goes 0  -> ramps down to silence in about 5 ms (release)
//
// PORTS
//   sample_req  in   pulse once per sample period (from audio_dac_if)
//   pitch       in   MIDI note number, 1..126
//   gate        in   1 = this note should be sounding
//   note_on     in   1-clock pulse: a new note begins (re-pluck)
//   sample      out  signed 16-bit sample (about half of full scale at most)
// ============================================================================
module tone_gen #(
    parameter ATTACK_STEP  = 8,      // env added per sample while attacking
    parameter DECAY_DIV    = 128,    // samples per 1-step fade while held
    parameter SUSTAIN_LVL  = 80      // the fade stops here
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        sample_req,
    input  wire [6:0]  pitch,
    input  wire        gate,
    input  wire        note_on,
    output reg  [15:0] sample
);
    // ---- lookup tables ----
    reg [23:0] tuning [0:127];
    reg [11:0] sine   [0:63];        // signed values stored as 12-bit two's complement

    initial begin
        $readmemh("../data/tuning.mem", tuning);
        $readmemh("../data/sine.mem",   sine);
    end

    reg [23:0]        tuning_word;
    reg [23:0]        phase;
    reg signed [11:0] sine_q;

    // ---- envelope state ----
    reg [7:0] env;
    reg       attacking;
    reg       pending_on;     // a note_on arrived since the last sample
    reg       gate_q;         // gate at the previous sample
    reg [7:0] decay_count;

    wire start_note = pending_on || note_on || (gate && !gate_q);

    // sine * envelope. env is made signed-positive by adding a 0 on top.
    wire signed [8:0]  env_s   = {1'b0, env};
    wire signed [20:0] product = sine_q * env_s;

    always @(posedge clk) begin
        if (rst) begin
            tuning_word <= 24'd0;
            phase       <= 24'd0;
            sine_q      <= 12'sd0;
            sample      <= 16'd0;
            env         <= 8'd0;
            attacking   <= 1'b0;
            pending_on  <= 1'b0;
            gate_q      <= 1'b0;
            decay_count <= 8'd0;
        end else begin
            // table reads and the multiply run every clock; their inputs only
            // change once per sample, so they are long settled when used.
            tuning_word <= tuning[pitch];
            sine_q      <= sine[phase[23:18]];
            sample      <= product[20:5];        // divide by 32, keep 16 bits

            if (note_on) pending_on <= 1'b1;     // remember until next sample

            if (sample_req) begin
                phase      <= phase + tuning_word;
                gate_q     <= gate;
                pending_on <= 1'b0;

                if (!gate) begin
                    // ---- release ----
                    attacking <= 1'b0;
                    if (env != 8'd0) env <= env - 8'd1;
                end else if (start_note) begin
                    // ---- (re)start the attack from wherever env is ----
                    attacking   <= 1'b1;
                    decay_count <= 8'd0;
                end else if (attacking) begin
                    if (env >= 8'd255 - ATTACK_STEP) begin
                        env       <= 8'd255;
                        attacking <= 1'b0;
                    end else begin
                        env <= env + ATTACK_STEP;
                    end
                end else begin
                    // ---- slow fade while the note is held ----
                    if (decay_count == DECAY_DIV - 1) begin
                        decay_count <= 8'd0;
                        if (env > SUSTAIN_LVL) env <= env - 8'd1;
                    end else begin
                        decay_count <= decay_count + 8'd1;
                    end
                end
            end
        end
    end
endmodule
