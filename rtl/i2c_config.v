// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// i2c_config.v  --  sets up the WM8731 audio codec over I2C at power-up
// ----------------------------------------------------------------------------
// RUBRIC: part of the "challenging peripheral" (audio).
//
// PURPOSE
//   The audio codec chip powers up muted and asleep. Before it makes any
//   sound, eight of its control registers must be written over I2C, a
//   two-wire serial bus (SCL = clock, SDA = data).
//
// I2C IN ONE PARAGRAPH
//   Both wires rest high. A message begins with START (SDA falls while SCL
//   is high) and ends with STOP (SDA rises while SCL is high). In between,
//   bits are sent most-significant first; SDA may only change while SCL is
//   low, and the receiver reads it while SCL is high. After every 8 bits the
//   sender lets go of SDA for one extra clock and the receiver pulls it low
//   to say "got it" (ACK). SDA is never driven high, only pulled low or
//   released, so this module outputs sda_oe ("pull low") and the top level
//   turns that into a tri-state pin.
//
//   Every message to the WM8731 is three bytes:
//       0x34                      chip address (0x1A) + write bit
//       {register[6:0], data[8]}
//       data[7:0]
//
// REGISTER TABLE (written in this order)
//   # reg  data          meaning
//   0 R15  0_0000_0000   software reset
//   1 R6   0_0000_0111   power: line-in, mic and ADC off; DAC + outputs ON
//   2 R2   1_0111_1001   headphone volume 0 dB; bit 8 = apply to left+right
//   3 R4   0_0001_0010   analog path: DAC selected to the output, mic muted
//   4 R5   0_0000_0000   digital path: DAC soft-mute OFF, no de-emphasis
//   5 R7   0_0000_0010   format: I2S, 16-bit, codec is the slave (we send
//                        the bit clock and left/right clock)
//   6 R8   0_0000_0000   sampling: normal mode, sample rate = MCLK / 256
//   7 R9   0_0000_0001   activate the digital audio interface
//
// HOW THE FSM WORKS
//   A "quarter tick" fires 4 times per I2C bit (about 100 kHz bit rate).
//   Each bit takes 4 quarter-steps:  0: SCL low, put the bit on SDA
//                                    1: SCL high
//                                    2: SCL high (read ACK here on ACK bits)
//                                    3: SCL low
//   States: WAIT (power-up delay) -> START -> BIT (27 bits: 3 bytes, each
//   followed by an ACK slot) -> STOP -> GAP -> START ... -> DONE.
//   (Written as one clocked block rather than two, because nearly every
//   output is a registered pin and it reads more clearly this way.)
//
// PORTS
//   scl      out  I2C clock pin
//   sda_oe   out  1 = pull SDA low, 0 = release it
//   sda_in   in   SDA pin as read back (synchronized)
//   done     out  all eight registers written
//   error    out  the codec failed to ACK at least once (shown on an LED)
// ============================================================================
module i2c_config #(
    parameter QUARTER_CLKS  = 62,       // 25 MHz / (4 * 62) = about 100 kHz
    parameter STARTUP_TICKS = 4000      // quarter ticks to wait first (40 ms)
) (
    input  wire clk,
    input  wire rst,
    output reg  scl,
    output wire sda_oe,
    input  wire sda_in,
    output reg  done,
    output reg  error
);
    localparam [2:0] S_WAIT  = 3'd0,
                     S_START = 3'd1,
                     S_BIT   = 3'd2,
                     S_STOP  = 3'd3,
                     S_GAP   = 3'd4,
                     S_DONE  = 3'd5;

    localparam [2:0] LAST_WORD = 3'd7;

    // ---- the register table: {register[6:0], data[8:0]} ----
    function [15:0] config_word;
        input [2:0] index;
        begin
            case (index)
                3'd0:    config_word = {7'd15, 9'b0_0000_0000};
                3'd1:    config_word = {7'd6,  9'b0_0000_0111};
                3'd2:    config_word = {7'd2,  9'b1_0111_1001};
                3'd3:    config_word = {7'd4,  9'b0_0001_0010};
                3'd4:    config_word = {7'd5,  9'b0_0000_0000};
                3'd5:    config_word = {7'd7,  9'b0_0000_0010};
                3'd6:    config_word = {7'd8,  9'b0_0000_0000};
                default: config_word = {7'd9,  9'b0_0000_0001};
            endcase
        end
    endfunction

    // ---- quarter-bit tick ----
    reg [15:0] div;
    wire       qtick = (div == QUARTER_CLKS - 1);

    always @(posedge clk) begin
        if (rst || qtick) div <= 16'd0;
        else              div <= div + 16'd1;
    end

    reg [2:0]  state;
    reg [1:0]  phase;       // which quarter of the current step
    reg [4:0]  bit_index;   // 0..26 within one message
    reg [2:0]  word_index;  // which table entry
    reg [26:0] shifter;     // bits still to send, next bit at the top
    reg [15:0] wait_count;
    reg        sda;         // 1 = released (high), 0 = pulled low

    assign sda_oe = ~sda;

    wire [15:0] w = config_word(word_index);
    // address byte, ACK slot, high byte, ACK slot, low byte, ACK slot.
    // During an ACK slot we send a 1, i.e. release SDA so the codec can pull it.
    wire [26:0] message = {8'h34, 1'b1, w[15:8], 1'b1, w[7:0], 1'b1};

    wire ack_slot = (bit_index == 5'd8) || (bit_index == 5'd17) || (bit_index == 5'd26);

    always @(posedge clk) begin
        if (rst) begin
            state      <= S_WAIT;
            phase      <= 2'd0;
            bit_index  <= 5'd0;
            word_index <= 3'd0;
            shifter    <= 27'd0;
            wait_count <= 16'd0;
            scl        <= 1'b1;
            sda        <= 1'b1;
            done       <= 1'b0;
            error      <= 1'b0;
        end else if (qtick) begin
            case (state)
                // ---- let the codec's power supply settle ----
                S_WAIT: begin
                    scl <= 1'b1;
                    sda <= 1'b1;
                    if (wait_count == STARTUP_TICKS - 1) begin
                        shifter <= message;
                        phase   <= 2'd0;
                        state   <= S_START;
                    end else begin
                        wait_count <= wait_count + 16'd1;
                    end
                end

                // ---- START: SDA falls while SCL is high ----
                S_START: begin
                    case (phase)
                        2'd0: begin scl <= 1'b1; sda <= 1'b1; end
                        2'd1: begin sda <= 1'b0; end
                        2'd2: begin scl <= 1'b0; end
                        default: begin
                            bit_index <= 5'd0;
                            state     <= S_BIT;
                        end
                    endcase
                    phase <= phase + 2'd1;
                end

                // ---- one bit (data bit or ACK slot) ----
                S_BIT: begin
                    case (phase)
                        2'd0: begin scl <= 1'b0; sda <= shifter[26]; end
                        2'd1: begin scl <= 1'b1; end
                        2'd2: begin
                            // codec should be holding SDA low on ACK slots
                            if (ack_slot && sda_in) error <= 1'b1;
                        end
                        default: begin
                            scl     <= 1'b0;
                            shifter <= {shifter[25:0], 1'b1};
                            if (bit_index == 5'd26) state <= S_STOP;
                            else                    bit_index <= bit_index + 5'd1;
                        end
                    endcase
                    phase <= phase + 2'd1;
                end

                // ---- STOP: SDA rises while SCL is high ----
                S_STOP: begin
                    case (phase)
                        2'd0: begin scl <= 1'b0; sda <= 1'b0; end
                        2'd1: begin scl <= 1'b1; end
                        2'd2: begin sda <= 1'b1; end
                        default: begin
                            if (word_index == LAST_WORD) begin
                                state <= S_DONE;
                            end else begin
                                word_index <= word_index + 3'd1;
                                state      <= S_GAP;
                            end
                        end
                    endcase
                    phase <= phase + 2'd1;
                end

                // ---- short idle time, then load the next message ----
                S_GAP: begin
                    if (phase == 2'd3) begin
                        shifter <= message;     // word_index already advanced
                        state   <= S_START;
                    end
                    phase <= phase + 2'd1;
                end

                S_DONE: begin
                    done <= 1'b1;
                end

                default: state <= S_WAIT;
            endcase
        end
    end
endmodule
