// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// tb_i2c_config.v -- self-checking testbench for i2c_config
// ----------------------------------------------------------------------------
// A bus monitor watches SCL/SDA the way the codec would: it finds START
// conditions, reads 9 bits per byte on SCL rising edges, and rebuilds every
// 3-byte message. The messages are compared with the expected register
// table. Two copies of the module run:
//   dut_ok    the "codec" always ACKs      -> done = 1, error = 0
//   dut_nack  nothing ever ACKs (SDA high) -> error = 1
// Timing parameters are shrunk so the simulation is short.
// ============================================================================
`timescale 1ns/1ps
module tb_i2c_config;
    reg clk = 0, rst = 1;
    wire scl, sda_oe, done, error;
    wire scl2, sda_oe2, done2, error2;
    integer errors = 0;

    i2c_config #(.QUARTER_CLKS(4), .STARTUP_TICKS(8)) dut_ok (
        .clk(clk), .rst(rst), .scl(scl), .sda_oe(sda_oe), .sda_in(1'b0), .done(done), .error(error));
    i2c_config #(.QUARTER_CLKS(4), .STARTUP_TICKS(8)) dut_nack (
        .clk(clk), .rst(rst), .scl(scl2), .sda_oe(sda_oe2), .sda_in(1'b1), .done(done2), .error(error2));

    always #20 clk = ~clk;

    // what the master is doing to the data wire: pulled low, or released (1)
    wire sda = ~sda_oe;

    // expected {register, data} words, in order
    reg [15:0] expected [0:7];
    initial begin
        expected[0] = {7'd15, 9'h000};
        expected[1] = {7'd6,  9'h007};
        expected[2] = {7'd2,  9'h179};
        expected[3] = {7'd4,  9'h012};
        expected[4] = {7'd5,  9'h000};
        expected[5] = {7'd7,  9'h002};
        expected[6] = {7'd8,  9'h000};
        expected[7] = {7'd9,  9'h001};
    end

    // ---- bus monitor ----
    reg        scl_q = 1, sda_q = 1;
    reg        in_message = 0;
    reg [27:0] raw = 0;          // every bit seen on an SCL rising edge
    wire [26:0] bits = raw[27:1]; // drop the last one: that SCL rise belongs to STOP
    integer    nbits = 0, messages = 0, starts = 0, stops = 0;

    always @(negedge clk) begin
        // START: SDA falls while SCL stays high
        if (scl && scl_q && sda_q && !sda) begin
            in_message = 1; nbits = 0; raw = 0; starts = starts + 1;
        end
        // STOP: SDA rises while SCL stays high
        if (scl && scl_q && !sda_q && sda) begin
            stops = stops + 1;
            if (in_message) begin
                if (nbits != 28) begin     // 27 message bits + the SCL rise of STOP
                    errors = errors + 1; $display("FAIL: message %0d had %0d bits", messages, nbits);
                end else begin
                    if (bits[26:19] !== 8'h34) begin
                        errors = errors + 1; $display("FAIL: message %0d address byte %h", messages, bits[26:19]);
                    end
                    if ({bits[17:10], bits[8:1]} !== expected[messages]) begin
                        errors = errors + 1;
                        $display("FAIL: message %0d data %h, expected %h", messages,
                                 {bits[17:10], bits[8:1]}, expected[messages]);
                    end
                    // ACK slots must be released by the master
                    if (!(bits[18] && bits[9] && bits[0])) begin
                        errors = errors + 1; $display("FAIL: message %0d: master drove an ACK slot", messages);
                    end
                end
                messages = messages + 1;
            end
            in_message = 0;
        end
        // data bit: read on SCL rising edge
        if (scl && !scl_q && in_message) begin
            raw   = {raw[26:0], sda};
            nbits = nbits + 1;
        end
        scl_q = scl; sda_q = sda;
    end

    initial begin
        repeat (3) @(posedge clk); rst <= 0;
        repeat (20000) @(posedge clk);
        if (messages != 8) begin errors = errors + 1; $display("FAIL: %0d messages, expected 8", messages); end
        if (starts != 8 || stops != 8) begin errors = errors + 1; $display("FAIL: %0d starts, %0d stops", starts, stops); end
        if (!done)  begin errors = errors + 1; $display("FAIL: done not set"); end
        if (error)  begin errors = errors + 1; $display("FAIL: error set although every byte was ACKed"); end
        if (!error2) begin errors = errors + 1; $display("FAIL: error not set when nothing ACKs"); end
        if (errors == 0) $display("PASS: tb_i2c_config");
        else             $display("FAIL: tb_i2c_config (%0d errors)", errors);
        $finish;
    end
endmodule
