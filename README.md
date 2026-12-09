# Fret Hero

Guitar Hero-style rhythm game in Verilog for the Terasic DE1-SoC (Cyclone V 5CSEMA5F31C6).
ECE 287 final project, Fall 2026. Josh Ward and Michael Vogt.

**The full project report is on this repository's Wiki.** The source of the report is also in `wiki/` in this repository.

**Status:** complete and tested on the board.

## Build and program

1. Open `quartus/fret_hero.qpf` in Quartus Prime and run Processing > Start Compilation.
2. Tools > Programmer > Hardware Setup > DE-SoC. Auto Detect, pick 5CSEMA5, put `output_files/fret_hero.sof` on the 5CSEMA5 row, tick Program/Configure, Start.
3. VGA monitor on the VGA port. All switches down.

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
| LEDR6 | Heartbeat, about 1 Hz |

HEX2..HEX0 show the number of notes hit. HEX5..HEX3 stay dark.

## Songs

| SW1 | SW0 | Song | Level | Tempo |
|---|---|---|---|---|
| down | down | Ode to Joy (Beethoven) | Easy | 100 BPM, quarter notes |
| down | up | Fur Elise (Beethoven) | Medium | 16th notes at a gentle pace, with rests |
| up | down | In the Hall of the Mountain King (Grieg) | Hard | 130 BPM, eighth notes, chords the second time |
| up | up | Flight of the Bumblebee (Rimsky-Korsakov) | Expert | Non-stop notes, about 6.7 per second |

All four are public-domain compositions. The melodies were written from memory and simplified, so check them by ear. Bumblebee in particular is an approximation of the piece's chromatic figures, not a transcription. Its speed is the `BPM 200` line in `charts/song3.txt`; lower it if it is unplayable, raise it (max 255) if you want it worse.

## How to play

The song menu appears after power-up or reset (SW9). Pick a song with SW1 and SW0 and press any fret.

- Notes slide down four lanes. Press the matching fret as a note crosses the white line.
- Each note you hit disappears and adds 1 to HITS. The fret marker flashes white when you hit.
- The ROCK bar rises 2 on a hit and falls 3 on a miss.
- **Win:** reach the end of the song with the ROCK bar above zero: "YOU WIN".
- **Lose:** the ROCK bar empties: "YOU LOSE".
- Both end screens show notes hit out of notes played, like 089/124.

## Test checklist (do these in order)

| What | What to check on the board |
|---|---|
| Screens | Title screen readable. SW1/SW0 move the highlight. |
| Scrolling | Press a fret: "GET READY 3 2 1", then notes slide smoothly down the lanes. |
| Hitting | Press frets in time: the note disappears, the fret marker flashes white, HITS on screen and on HEX2..0 go up. |
| Lose | Miss about 11 notes in a row: "YOU LOSE" with notes hit out of notes played. |
| Win | Play a song to the end: "YOU WIN" with notes hit out of notes played. SW8 pauses. |
| Songs | All four songs start and finish. |

## Simulation

In ModelSim/Questa: `cd sim`, then `do run_all.do`. Six testbenches each print `PASS` or `FAIL`:
`tb_vga_sync`, `tb_beat_counter`, `tb_hit_checker`, `tb_score_logic`, `tb_game_fsm`, `tb_bin2bcd`.

## How it works (one page for the demo)

**One counter runs the game.** `beat_counter` holds the song position `pos` in ticks: 32 ticks per chart row, one row per 16th note. Tempo comes from a fractional divider: add BPM x 32 every clock, and count a tick each time the sum passes 25,000,000 x 15. The picture and the judging both read `pos`, so they cannot drift apart.

**The chart is a ROM.** Each 11-bit word is one row: one note bit per lane (bits 7 to 10). Bits 0 to 6 hold the row's note name from the sheet music, kept for reference; the hardware ignores them and Quartus removes them. Two copies of the ROM let the renderer and the judge each read a different row at once.

**There is no framebuffer.** Notes move 1 pixel per tick, so a pixel d lines above the hit line shows the chart d ticks in the future. For each scanline `note_renderer` computes `p = pos + 16 + HIT_Y - y`; `p / 32` is the chart row that line shows, and `p mod 32` is how far through the row. It reads that row from the ROM and colors the pixels. A small RAM (`hit_flags`) records which notes were hit so they stop being drawn; it is wiped on the title screen.

**Judging needs no search.** Notes sit on even rows, 64 ticks apart, so time splits into 64-tick slots with one candidate row each. `hit_checker` compares fret presses with the candidate row inside a window of +/- `HIT_WINDOW` ticks, and reports misses when the window closes.

**Scoring** (`score_logic`): counts notes hit and notes judged, and keeps the rock meter, a counter clamped to 0..63. Rock meter at 0 = lose.

**The FSM** (`game_fsm`): TITLE, COUNT, PLAY, PAUSE, FAILED (lose), RESULTS (win).

**Video:** `vga_sync` makes 640x480 at 60 Hz timing. Text is an 8x8 font ROM drawn double size on a 40x30 character grid.

**Rubric map**

| Rubric item | Where |
|---|---|
| Challenging algorithm, 100+ lines | `beat_counter`, `note_renderer`, `hit_checker`, `score_logic` |
| Challenging peripheral | VGA (`vga_sync`, `note_renderer`, `rock_meter_draw`, `text_overlay`) |
| Complex FSM | `game_fsm` (6 states) |
| Combination | `fret_hero_core` |

## Tuning

All of these are parameters at the top of `rtl/fret_hero_core.v`.

| Parameter | Default | Effect |
|---|---|---|
| `HIT_WINDOW` | 20 | Ticks either side of a note that count as a hit (max 30). 20 is about +/-94 ms at 100 BPM. |
| `ROCK_HIT`, `ROCK_MISS` | 2, 3 | Rock meter gain per hit and loss per miss (meter is 0..63, starts at 32). |

Screen layout and colors are parameters in `note_renderer.v` and `rock_meter_draw.v`.

## Charts

`charts/song0.txt` to `charts/song3.txt` are plain text, one line per chart row (a 16th note at the chart's BPM):

```
BPM 100
# G R Y B  pitch
- - x -  E4          note in the yellow lane (the pitch column is the sheet-music note, for reference)
- - - -  .           empty row
x - - -  C4          green note
- - - -  REST        silence
```

Rules (the tool checks them and reports the line number): notes only on even rows, the first 16 rows empty, at most 1000 rows.

After editing a chart, from the project root:

```
python3 tools/chart2mif.py charts/song0.txt charts/song1.txt charts/song2.txt charts/song3.txt
```

This rewrites `data/charts.mem`, `data/charts.mif` and `rtl/song_info.v`. Then recompile. The tool needs all four charts, in title-screen order. Song names on the title screen are text in `rtl/text_overlay.v`. Music written in 16th notes (Fur Elise, Bumblebee) uses two chart rows per 16th and a BPM line of double the musical tempo, because notes must sit on even rows. `tools/make_song_charts.py` regenerates the four built-in charts from short note lists, and overwrites any hand edits to them. `tools/make_tables.py` regenerates the font table.

ROM word (11 bits): `[10]` blue, `[9]` yellow, `[8]` red, `[7]` green (1 = note in that lane), `[6:0]` sheet-music pitch (ignored by the hardware).

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| Quartus cannot open `../data/....mem` | Project was opened from a different folder. Open `quartus/fret_hero.qpf` in place, with `data/` beside `quartus/`. |
| Screen works, text is garbage or missing | `font.mem` not read; check the compile messages for `$readmemh`. |
| Notes never appear | `charts.mem` not read, or `song_info.v` missing (re-run the chart tool). |
| Hits feel unfair | Raise `HIT_WINDOW` (max 30). |

## Differences from the original plan

- **No PLL.** The 25 MHz clock is CLOCK_50 divided by 2. With one clock there are no clock-domain crossings.
- **No audio.** An earlier version played each melody through the board's WM8731 audio chip (you can hear it in the demo videos). We removed it because it needed I2C setup and an I2S stream to a separate chip that we could not test or explain as fully as the rest. See section 4.6 of the report.
- **Ticks per row is fixed at 32**, because the renderer maps 1 tick to 1 pixel.
- **Notes are on the 8th-note grid** (even rows).
- **Song tempo and length** come from a generated module (`song_info.v`) instead of a header word in the ROM.
- **`game_fsm`** uses the two-block FSM style.
- **Stretch goals dropped to keep the design explainable:** Star Power, sustain notes and the GPIO strum button.
- The melodies were written from memory and the lanes assigned automatically; check both by ear.
