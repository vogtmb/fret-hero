# ============================================================================
# Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
# run_all.do -- runs every Fret Hero testbench in ModelSim / Questa
# Usage, in the ModelSim / Questa Transcript window:
#     cd <path to>/fret_hero/sim
#     do run_all.do
# Each testbench prints one line starting with PASS or FAIL.
# (Run it from the sim folder: the design reads ../data/*.mem.)
# ============================================================================
if {[file exists work]} { vdel -lib work -all }
vlib work

# ---- compile the design ----
foreach f {clock_gen sync_2ff edge_detect vga_sync beat_counter
           chart_rom song_info hit_flags hit_checker score_logic
           game_fsm bin2bcd divider seven_seg i2c_config
           audio_dac_if tone_gen font_rom text_overlay
           rock_meter_draw note_renderer bg_decor fret_hero_core} {
    vlog ../rtl/$f.v
}
vlog ../quartus/DE1_SoC_top_base.v

# ---- compile and run each testbench ----
foreach tb {tb_vga_sync tb_beat_counter tb_hit_checker tb_score_logic
            tb_game_fsm tb_i2c_config tb_audio_dac_if tb_bin2bcd tb_divider} {
    vlog $tb.v
    vsim -onfinish stop work.$tb
    run -all
    quit -sim
}
