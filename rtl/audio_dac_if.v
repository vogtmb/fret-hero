// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// audio_dac_if.v  --  sends audio samples to the WM8731 codec (I2S format)
// ----------------------------------------------------------------------------
// RUBRIC: part of the "challenging peripheral" (audio).
//
// PURPOSE
//   The codec's DAC wants a steady stream of 16-bit numbers, one per audio
//   sample, sent one bit at a time. Three clocks frame the stream:
//       XCK    master clock the codec runs on
//       BCLK   bit clock: one cycle per data bit
//       LRCK   left/right clock: low while the LEFT sample is sent, high for
//              the RIGHT sample; one full cycle = one stereo sample
//
// CLOCKING: EVERYTHING IS DIVIDED FROM THE 25 MHz GAME CLOCK
//   A 9-bit counter 'cnt' counts 0..511 over and over. Its bits ARE the
//   audio clocks:
//       XCK  = cnt[0]   25 MHz / 2   = 12.5 MHz
//       BCLK = cnt[2]   25 MHz / 8   = 3.125 MHz   (64 bit slots per sample)
//       LRCK = cnt[8]   25 MHz / 512 = 48,828 Hz   = XCK / 256, as the codec
//                                                    expects in "normal mode"
//   So the sample rate is 48.8 kHz instead of the usual 48.0 kHz. The codec
//   does not mind, and tone_gen's pitch table is computed for 48,828 Hz, so
//   notes are in tune. In exchange there is no PLL and no second clock
//   domain: audio and game share one clock and nothing needs synchronizing.
//
// I2S BIT TIMING (one LRCK half = 32 BCLK slots)
//   slot:   0     1    2   ...  16    17 ... 31
//   data:  (0)  b15  b14  ...  b0    0  ...  0
//   The data line changes when BCLK falls and the codec reads it when BCLK
//   rises. The first slot after LRCK changes is empty: that one-bit delay is
//   what makes it "I2S" format.
//
// PORTS
//   sample       in   signed 16-bit sample to play (same on left and right)
//   sample_req   out  1-clock pulse once per sample period: "compute the
//                     next sample now"
//   aud_xck, aud_bclk, aud_daclrck, aud_dacdat   out   codec pins
// ============================================================================
module audio_dac_if (
    input  wire        clk,
    input  wire        rst,
    input  wire [15:0] sample,
    output reg         sample_req,
    output reg         aud_xck,
    output reg         aud_bclk,
    output reg         aud_daclrck,
    output reg         aud_dacdat
);
    reg [8:0]  cnt;
    reg [15:0] hold;                 // the sample being sent this frame

    wire [4:0] slot      = cnt[7:3];                 // bit slot 0..31
    wire       data_slot = (slot >= 5'd1) && (slot <= 5'd16);
    wire [4:0] bit_sel   = 5'd16 - slot;             // slot 1 -> bit 15

    always @(posedge clk) begin
        if (rst) begin
            cnt         <= 9'd0;
            hold        <= 16'd0;
            sample_req  <= 1'b0;
            aud_xck     <= 1'b0;
            aud_bclk    <= 1'b0;
            aud_daclrck <= 1'b0;
            aud_dacdat  <= 1'b0;
        end else begin
            cnt <= cnt + 9'd1;

            // All four pins are registered from the same counter value, so
            // they stay lined up with each other.
            aud_xck     <= cnt[0];
            aud_bclk    <= cnt[2];
            aud_daclrck <= cnt[8];
            aud_dacdat  <= data_slot ? hold[bit_sel[3:0]] : 1'b0;

            // Take the next sample exactly at the frame boundary, then ask
            // tone_gen for the one after that.
            if (cnt == 9'd511) hold <= sample;
            sample_req <= (cnt == 9'd0);
        end
    end
endmodule
