// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// tb_audio_dac_if.v -- self-checking testbench for audio_dac_if
// Acts like the codec: reads AUD_DACDAT on every rising edge of AUD_BCLK and
// checks the I2S framing for both the left half (LRCK low) and the right
// half (LRCK high):
//   - first bit after the LRCK edge is the empty I2S delay bit (0)
//   - next 16 bits are the sample, most significant bit first
//   - the remaining bits are 0
// Also checks 32 bit clocks per half, 256 XCK cycles per sample, and one
// sample_req per sample.
// ============================================================================
`timescale 1ns/1ps
module tb_audio_dac_if;
    reg clk = 0, rst = 1;
    reg [15:0] sample = 16'hA5C3;
    wire sample_req, aud_xck, aud_bclk, aud_daclrck, aud_dacdat;
    integer errors = 0;

    audio_dac_if dut (.clk(clk), .rst(rst), .sample(sample), .sample_req(sample_req),
        .aud_xck(aud_xck), .aud_bclk(aud_bclk), .aud_daclrck(aud_daclrck), .aud_dacdat(aud_dacdat));

    always #20 clk = ~clk;

    reg        lrck_q = 0;
    reg [31:0] shift = 0;        // the 32 bits of the current half-frame
    integer    nbits = 0, halves = 0, checked = 0;
    integer    xck_count = 0, req_count = 0, frames = 0;

    always @(posedge aud_xck) xck_count = xck_count + 1;
    always @(negedge clk) if (sample_req) req_count = req_count + 1;

    task check_half;
        begin
            if (nbits != 32) begin
                errors = errors + 1; $display("FAIL: %0d bit clocks in a half-frame, expected 32", nbits);
            end else begin
                if (shift[31] !== 1'b0) begin errors = errors + 1; $display("FAIL: I2S delay bit is not 0"); end
                if (shift[30:15] !== sample) begin
                    errors = errors + 1; $display("FAIL: sent %h, expected %h", shift[30:15], sample);
                end
                if (shift[14:0] !== 15'd0) begin errors = errors + 1; $display("FAIL: padding bits not 0"); end
                checked = checked + 1;
            end
        end
    endtask

    // every LRCK edge ends one half-frame and starts the next
    always @(aud_daclrck) begin
        if (!rst) begin
            halves = halves + 1;
            if (halves > 3) check_half;              // skip the first partial frame or two
            nbits = 0; shift = 0;
            if (aud_daclrck == 1'b0) begin           // start of a left half = new frame
                frames = frames + 1;
                if (frames > 2) begin
                    if (xck_count != 256) begin errors = errors + 1; $display("FAIL: %0d XCK cycles per sample", xck_count); end
                    if (req_count != 1)   begin errors = errors + 1; $display("FAIL: %0d sample_req per sample", req_count); end
                end
                xck_count = 0; req_count = 0;
            end
        end
    end

    always @(posedge aud_bclk) begin
        shift = {shift[30:0], aud_dacdat};
        nbits = nbits + 1;
    end

    initial begin
        repeat (3) @(posedge clk); rst <= 0;
        repeat (512 * 6) @(posedge clk);
        if (checked < 6) begin errors = errors + 1; $display("FAIL: only %0d half-frames checked", checked); end
        if (errors == 0) $display("PASS: tb_audio_dac_if");
        else             $display("FAIL: tb_audio_dac_if (%0d errors)", errors);
        $finish;
    end
endmodule
