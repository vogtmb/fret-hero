# Fret Hero

Guitar Hero-style rhythm game in Verilog for the Terasic DE1-SoC (Cyclone V 5CSEMA5F31C6).
ECE 287 final project, Fall 2026. Josh Ward and Michael Vogt.

**The full project report is on this repository's Wiki.** The source of the report is also in `wiki/` in this repository.

**Status: version 3 (simplified). An earlier version with Star Power, sustain notes and a strum button compiled and ran on the board. Version 3 removes those features. Neither version 2 (rules page, four songs, background notes) nor version 3 has been compiled or run yet. Audio has not been confirmed on the board.**

## Build and program

1. Open `quartus/fret_hero.qpf` in Quartus Prime and run Processing > Start Compilation.
2. Tools > Programmer > Hardware Setup > DE-SoC. Auto Detect, pick 5CSEMA5, put `output_files/fret_hero.sof` on the 5CSEMA5 row, tick Program/Configure, Start.
3. VGA monitor on the VGA port. Powered speakers or headphones on the green LINE OUT jack. All switches down.

The memory contents come from `data/*.mem`, which Quartus reads at compile time. If you change a chart, re-run the chart tool and recompile.

## Controls

| Control | Function |
|---|---|
| KEY3, KEY2, KEY1, KEY0 | Green, red, yellow, blue fret |
| SW1, SW0 | Song select on the title screen (see Songs) |
| SW8 | Pause |
| SW9 | Reset |

| LED | Meaning |
|---|---|
| LEDR3..0 | Fret held |
| LEDR5 | Melody muted because a note was missed |
| LEDR6 | Heartbeat, about 1 Hz |
| LEDR7 | Audio codec configured |
| LEDR8 | Audio codec did not answer on I2C |

HEX5..HEX0 show the score.

## Songs

| SW1 | SW0 | Song | Level | Tempo |
|---|---|---|---|---|
| down | down | Ode to Joy (Beethoven) | Easy | 100 BPM, quarter notes |
| down | up | Fur Elise (Beethoven) | Medium | 16th notes at a gentle pace, with rests |
| up | down | In the Hall of the Mountain King (Grieg) | Hard | 130 BPM, eighth notes, chords the second time |
| up | up | Flight of the Bumblebee (Rimsky-Korsakov) | Expert | Non-stop notes, about 6.7 per second |

All four are public-domain compositions. The melodies were written from memory and simplified, so check them by ear. Bumblebee in particular is an approximation of the piece's chromatic figures, not a transcription. Its speed is the `BPM 200` line in `charts/song3.txt`; lower it if it is unplayable, raise it (max 255) if you want it worse.

## How to play

A rules page appears after power-up or reset (SW9). Press any fret to go to the song menu.

- Notes slide down four lanes. Press the matching fret as a note crosses the white line.
- Every 10 notes in a row raises the multiplier (1x to 4x). A miss or a wrong press resets the streak.
- 50 points x multiplier per note.
- The ROCK bar rises on hits and falls on misses. If it empties, the song fails.
- A missed note mutes the melody until the next hit.

## Test checklist (do these in order)

| What | What to check on the board |
|---|---|
| Screens | Rules page, then title screen, both readable. SW1/SW0 move the highlight. Small dim music notes drift upward, never on the highway or behind letters. |
| Scrolling | Press a fret: "GET READY 3 2 1", then notes slide smoothly down the lanes. |
| Hitting | Press frets in time: the note vanishes, the fret marker flashes white, HEX score goes up. Let notes pass: they turn dim below the line. |
| Scoring | Streak and MULT change on screen. ROCK bar moves. Miss about 11 in a row: "SONG FAILED". Finish a song: results with score, best streak and percent. SW8 pauses. |
| Audio | LEDR7 on, LEDR8 off shortly after reset. Melody plays in time with the notes; a miss silences it until the next hit. |
| Songs | All four songs start and finish. |

## Simulation

In ModelSim/Questa: `cd sim`, then `do run_all.do`. Nine testbenches each print `PASS` or `FAIL`:
`tb_vga_sync`, `tb_beat_counter`, `tb_hit_checker`, `tb_score_logic`, `tb_game_fsm`, `tb_i2c_config`, `tb_audio_dac_if`, `tb_bin2bcd`, `tb_divider`.

## How it works (one page for the demo)

**One counter runs the game.** `beat_counter` holds the song position `pos` in ticks: 32 ticks per chart row, one row per 16th note. Tempo comes from a fractional divider: add BPM x 32 every clock, and count a tick each time the sum passes 25,000,000 x 15. The picture, the judging and the melody all read `pos`, so they cannot drift apart.

**The chart is a ROM.** Each 11-bit word is one row: one note bit per lane (bits 7 to 10) and a 7-bit melody pitch (bits 0 to 6). Three copies of the ROM let the renderer, the judge and the melody each read a different row at once.

**There is no framebuffer.** Notes move 1 pixel per tick, so a pixel d lines above the hit line shows the chart d ticks in the future. For each scanline `note_renderer` computes `p = pos + 16 + HIT_Y - y`; `p / 32` is the chart row that line shows, and `p mod 32` is how far through the row. It reads that row from the ROM and colors the pixels. A small RAM (`hit_flags`) records which notes were hit so they stop being drawn.

**Judging needs no search.** Notes sit on even rows, 64 ticks apart, so time splits into 64-tick slots with one candidate row each. `hit_checker` compares fret presses with the candidate row inside a window of +/- `HIT_WINDOW` ticks, and reports misses when the window closes.

**Scoring** (`score_logic`): the streak counts up on hits and resets on a miss or wrong press; the multiplier is a chain of comparisons on the streak; the rock meter is a counter clamped to 0..63.

**The FSM** (`game_fsm`): RULES, TITLE, CLEAR, COUNT, PLAY, PAUSE, FAILED, RESULTS.

**Video:** `vga_sync` makes 640x480 at 60 Hz timing. Text is an 8x8 font ROM drawn double size on a 40x30 character grid. The drifting background notes (`bg_decor`) are placed by a hash of each grid cell's position, so they need no memory either.

**Audio:** `i2c_config` writes eight setup registers to the WM8731 codec. `tone_gen` is a phase accumulator with a sine table and a volume envelope. `audio_dac_if` sends samples in I2S format.

**Rubric map**

| Rubric item | Where |
|---|---|
| Challenging algorithm, 100+ lines | `beat_counter`, `note_renderer`, `hit_checker`, `score_logic` |
| Challenging peripheral | VGA (`vga_sync`, `note_renderer`, `text_overlay`) and audio (`i2c_config`, `audio_dac_if`, `tone_gen`) |
| Complex FSM | `game_fsm` (8 states), plus the I2C FSM |
| Combination | `fret_hero_core` |

## Tuning

All of these are parameters at the top of `rtl/fret_hero_core.v`.

| Parameter | Default | Effect |
|---|---|---|
| `HIT_WINDOW` | 20 | Ticks either side of a note that count as a hit (max 30). 20 is about +/-94 ms at 100 BPM. |
| `ROCK_HIT`, `ROCK_MISS` | 2, 3 | Rock meter gain per hit and loss per miss (meter is 0..63, starts at 32). |

Screen layout and colors are parameters in `note_renderer.v` and `rock_meter_draw.v`. Envelope shape is in `tone_gen.v`.

## Charts

`charts/song0.txt` to `charts/song3.txt` are plain text, one line per chart row (a 16th note at the chart's BPM):

```
BPM 100
# G R Y B  pitch
- - x -  E4          note in the yellow lane, melody plays E4
- - - -  .           nothing; melody keeps holding
x - - -  C4          green note, melody plays C4
- - - -  REST        silence
```

Rules (the tool checks them and reports the line number): notes only on even rows, the first 16 rows empty, at most 1000 rows.

After editing a chart, from the project root:

```
python3 tools/chart2mif.py charts/song0.txt charts/song1.txt charts/song2.txt charts/song3.txt
```

This rewrites `data/charts.mem`, `data/charts.mif` and `rtl/song_info.v`. Then recompile. The tool needs all four charts, in title-screen order. Song names on the title screen are text in `rtl/text_overlay.v`. Music written in 16th notes (Fur Elise, Bumblebee) uses two chart rows per 16th and a BPM line of double the musical tempo, because notes must sit on even rows. `tools/make_song_charts.py` regenerates the four built-in charts from short note lists, and overwrites any hand edits to them. `tools/make_tables.py` regenerates the font, sine and tuning tables.

ROM word (11 bits): `[10]` blue, `[9]` yellow, `[8]` red, `[7]` green (1 = note in that lane), `[6:0]` pitch (0 silence, 1..126 MIDI note, 127 hold).

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| Quartus cannot open `../data/....mem` | Project was opened from a different folder. Open `quartus/fret_hero.qpf` in place, with `data/` beside `quartus/`. |
| Screen works, text is garbage or missing | `font.mem` not read; check the compile messages for `$readmemh`. |
| Notes never appear | `charts.mem` not read, or `song_info.v` missing (re-run the chart tool). |
| No sound, LEDR8 on | Codec did not ACK: check the I2C pins in the `.qsf`. |
| No sound, LEDR7 on, LEDR8 off | Speakers on the wrong jack or unpowered, or the AUD_ pin locations are wrong. Try headphones on the green jack. |
| Hits feel unfair | Raise `HIT_WINDOW` (max 30). |

## Differences from the original plan

- **No PLL.** The 25 MHz clock is CLOCK_50 divided by 2, and the audio clocks are divided from that: 12.5 MHz codec clock, 48,828 Hz sample rate instead of 48,000. The pitch table is computed for the real rate, so notes are in tune. With one clock there are no clock-domain crossings.
- **Ticks per row is fixed at 32**, because the renderer maps 1 tick to 1 pixel.
- **Notes are on the 8th-note grid** (even rows). The melody still has 16th-note resolution.
- **Song tempo and length** come from a generated module (`song_info.v`) instead of a header word in the ROM.
- **`i2c_config` is a one-block FSM**; `game_fsm` uses the two-block style.
- **Stretch goals dropped to keep the design explainable:** Star Power, sustain notes, the GPIO strum button, and recorded audio from the HPS. Star Power, sustains and the strum button were built and are kept in the version 2 backup.
- The melodies were written from memory and the lanes assigned automatically; check both by ear.
