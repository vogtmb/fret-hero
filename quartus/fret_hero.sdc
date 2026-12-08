# ============================================================================
# Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
# fret_hero.sdc -- timing constraints (base game)
# Tells Quartus how fast each clock is, so it can check that the logic
# between flip-flops is fast enough.
# ============================================================================

# 50 MHz board oscillator (20 ns period)
create_clock -name CLOCK_50 -period 20.000 [get_ports CLOCK_50]

# 25 MHz pixel clock: the divide-by-2 flip-flop inside clock_gen.
create_generated_clock -name clk_25 -source [get_ports CLOCK_50] \
    -divide_by 2 [get_pins {u_clocks|clk_25|q}]

derive_clock_uncertainty

# Keys and switches are asynchronous and go straight into 2-flop
# synchronizers, so there is no timing relationship to check.
set_false_path -from [get_ports {KEY[*] SW[*]}]

# LEDs and HEX displays are read by humans; no timing requirement.
set_false_path -to [get_ports {LEDR[*] HEX0[*] HEX1[*] HEX2[*] HEX3[*] HEX4[*] HEX5[*]}]

