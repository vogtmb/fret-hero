// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// seven_seg.v  --  decimal digit -> seven-segment pattern
// ----------------------------------------------------------------------------
// The DE1-SoC's HEX displays are ACTIVE LOW: a 0 lights the segment.
// seg = {g, f, e, d, c, b, a}        a
//                                  f   b
//                                    g
//                                  e   c
//                                    d
// ============================================================================
module seven_seg (
    input  wire [3:0] digit,
    output reg  [6:0] seg
);
    always @(*) begin
        case (digit)
            4'd0:    seg = 7'b1000000;
            4'd1:    seg = 7'b1111001;
            4'd2:    seg = 7'b0100100;
            4'd3:    seg = 7'b0110000;
            4'd4:    seg = 7'b0011001;
            4'd5:    seg = 7'b0010010;
            4'd6:    seg = 7'b0000010;
            4'd7:    seg = 7'b1111000;
            4'd8:    seg = 7'b0000000;
            4'd9:    seg = 7'b0010000;
            default: seg = 7'b1111111;   // blank
        endcase
    end
endmodule
