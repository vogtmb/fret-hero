# Fret Hero

**A Guitar Hero-style rhythm game in Verilog on the DE1-SoC FPGA**

ECE 287 Final Project, Fall 2026 · Michael Vogt and Josh Ward

<img src="https://github.com/user-attachments/assets/0ccf88de-e22f-4d30-89b0-073e1eb4010f" alt="Fret Hero's rules page on the monitor, with the DE1-SoC board in front" width="380">

*The rules page on the monitor, with the DE1-SoC board in front. [Watch the demo video](https://youtube.com/shorts/npopjniJcqc).*

## Contents

1. [Problem Description](#1-problem-description)
2. [Background](#2-background)
3. [Design](#3-design)
4. [Results](#4-results)
5. [Conclusion](#5-conclusion)
6. [Pictures and Video](#6-pictures-and-video)
7. [Citations](#7-citations)

---

## 1. Problem Description

We built a rhythm game like *Guitar Hero* on a DE1-SoC FPGA board. Notes scroll down four lanes on a VGA monitor. The player presses the matching button as each note reaches a line. The board plays the song's melody through its audio chip.

The game has to keep three things in step: the notes on the screen, the timing of each press, and the music. If they drift apart, the game feels wrong.

We built it with digital logic only. There is no processor, no software and no stored picture. The hardware computes each pixel and each judgment when it is needed.

---

## 2. Background

**Rhythm games.** In [Guitar Hero](https://en.wikipedia.org/wiki/Guitar_Hero), notes travel toward a target line and the player presses a fret button as each note crosses it. Hits in a row raise a score multiplier. A "rock meter" falls on misses, and the song ends if it empties. We used these rules.

**The board.** The [Terasic DE1-SoC](https://people.ece.cornell.edu/land/courses/ece5760/DE1_SOC/DE1-SoC_User_manualv.1.2.2_revE.pdf) has a Cyclone V FPGA, a 50 MHz clock, four push buttons, ten switches, LEDs, six seven-segment displays, a VGA port and an audio chip.

**VGA.** A monitor draws one pixel at a time, left to right and top to bottom, 60 times a second. The FPGA sends each pixel's color, an HSYNC pulse after each line and a VSYNC pulse after each frame. At 640 × 480, a line is 800 clocks (640 visible) and a frame is 525 lines (480 visible), using a 25 MHz clock ([timing table](http://tinyvga.com/vga-timing/640x480@60Hz)). The monitor always asks for pixels in the same order, so we compute each color at the moment it is needed instead of storing an image.

**Audio chip.** The [WM8731](https://people.ece.cornell.edu/land/courses/ece5760/DE1_SOC/Wolfson-WM8731-audio-CODEC.pdf) turns numbers into sound. We set it up once over [I²C](https://en.wikipedia.org/wiki/I%C2%B2C), a slow two-wire bus. Then we stream 16-bit samples to it over [I²S](https://en.wikipedia.org/wiki/I%C2%B2S).

**Tones.** We make notes with [direct digital synthesis](https://en.wikipedia.org/wiki/Direct_digital_synthesis): a counter grows by a fixed step every sample, and its top bits look up a sine table. A bigger step gives a higher note. Notes are stored as [MIDI note numbers](https://en.wikipedia.org/wiki/MIDI_tuning_standard) (60 = middle C).

---

## 3. Design

This section explains how the game works and what you need to know to change or extend it.

### 3.1 Using the game

Program the board with `quartus/output_files/fret_hero.sof`, connect a VGA monitor, and plug speakers into the green LINE OUT jack. Start with all switches down.

| Control | Function |
| :-- | :-- |
| KEY3, KEY2, KEY1, KEY0 | Green, red, yellow, blue frets |
| SW1, SW0 | Song choice on the title screen |
| SW8 | Pause |
| SW9 | Reset |

| SW1 | SW0 | Song | Level |
| :-: | :-: | :-- | :-- |
| down | down | Ode to Joy | Easy |
| down | up | Für Elise | Medium |
| up | down | In the Hall of the Mountain King | Hard |
| up | up | Flight of the Bumblebee | Expert |

Rules:
- Press a fret as its note crosses the white line. Hit notes disappear.
- A hit scores 50 points times the multiplier. Every 10 hits in a row raises the multiplier, up to 4x.
- A missed note, or a press with no note, resets the streak.
- Hits raise the ROCK meter and misses lower it. If it empties, the song fails.
- A missed note mutes the melody until the next hit.

### 3.2 Overview

Everything runs on one 25 MHz clock (the 50 MHz board clock divided by 2). One counter holds the song position, and every part of the game reads it. That is how the screen, the judging and the sound stay in step.

```mermaid
flowchart LR
    BTN["Buttons"] --> FSM["game_fsm"]
    BTN --> HIT["hit_checker"]
    FSM --> BEAT["beat_counter<br/>song position"]
    BEAT --> HIT
    BEAT --> REND["note_renderer"]
    BEAT --> MEL["melody"]
    ROM[("chart ROM")] --> HIT
    ROM --> REND
    ROM --> MEL
    HIT --> SCORE["score_logic"]
    SCORE --> FSM
    REND --> VGA["VGA monitor"]
    SCORE --> VGA
    MEL --> AUD["audio chip"]
```

*Figure 1. The main modules and how data moves between them.*

The game lives in `rtl/fret_hero_core.v`. A small top-level file, `quartus/DE1_SoC_top_base.v`, connects it to the board's pins. To move the game to another board, you only rewrite that file and the pin list.

### 3.3 Song position: `beat_counter`

A song is a list of **rows**, one per 16th note. We split each row into 32 **ticks**. The counter `pos` counts ticks:
- `pos[14:5]` is the current row,
- `pos[4:0]` is the position inside the row.

The tick rate is BPM × 32 / 15 ticks per second. To get it without a divider, we add BPM × 32 to an accumulator every clock. When it passes 25,000,000 × 15, we subtract that amount and add one tick:

```verilog
if (sum >= LIMIT) begin
    acc <= sum - LIMIT;   // keep the remainder so the tempo never drifts
    pos <= pos + 1;
end else
    acc <= sum;
```

### 3.4 Songs: charts and `chart_rom`

Each song is a text file in `charts/`, with one line per row:

```
BPM 100
# G R Y B  pitch
- - x -  E4      yellow note, melody plays E4
- - - -  .       no note, melody keeps holding
x - - -  C4      green note, melody plays C4
```

Our script `tools/chart2mif.py` checks the charts and packs each row into an 11-bit word: bits 10–7 are the blue, yellow, red and green notes, and bits 6–0 are the melody pitch (0 = silence, 127 = hold). "Lane L has a note" is `word[7 + L]`. All four songs share one 4,096-word ROM, addressed by `{song, row}`.

We use three copies of the ROM, because the renderer, the hit checker and the melody each read a different row at the same time.

### 3.5 Drawing the notes: `vga_sync` and `note_renderer`

`vga_sync` is two counters, `x` and `y`, that walk across the screen and make the sync pulses.

`note_renderer` picks each pixel's color. Notes move down one pixel per tick and reach the hit line (y = 420) exactly when they should be played. So a pixel *d* pixels above the line shows the song *d* ticks in the future:

```
p   = pos + 16 + 420 - y
row = p[14:5]     the chart row this screen line shows
o   = p[4:0]      position inside the row (16 = the note's center)
```

**Example:** a note in row 32 should be played at tick 1,024. When `pos` = 1,024, the line at y = 420 gives row 32 and o = 16, so the note is centered on the hit line at the right moment.

The row depends only on `y`, so we read the ROM once per screen line. For each pixel we then check: which lane is `x` in, and is this the lane background, an edge, the hit line, a fret marker or a note? Later checks paint over earlier ones.

A small RAM, `hit_flags`, keeps one bit per note. When a note is hit we set its bit, and the renderer stops drawing it.

### 3.6 Judging presses: `hit_checker`

Our charts place notes only on even rows, which are 64 ticks apart. So only one row can be judged at any moment, and we never search:

```
jp     = pos + 32
row    = 2 × jp[14:6]      the row being judged
o      = jp[5:0]           32 means exactly on time
window = |o - 32| <= HIT_WINDOW   (20 ticks = ±94 ms at 100 BPM)
```

One line judges all four lanes:

```verilog
hits_now = fret_press & cand_notes & ~done & {4{in_window & enable}};
```

A lane is a hit if its fret was just pressed, the row has a note there, it was not already hit, and we are inside the window. When the window closes, notes that were not hit are **misses**. A press that hits nothing is a **wrong press**.

### 3.7 Scoring: `score_logic`

| Quantity | Rule |
| :-- | :-- |
| Streak | +1 per hit; back to 0 after a miss or wrong press |
| Multiplier | 1x under 10, 2x under 20, 3x under 30, otherwise 4x |
| Score | + hits × multiplier × 50 |
| Rock meter | 0–63, starts at 32; +2 per hit, −3 per miss; the song fails at 0 |
| Percent hit | hits × 100 / notes, from a small divider when the song ends |

### 3.8 Game states: `game_fsm`

```mermaid
stateDiagram-v2
    [*] --> RULES
    RULES --> TITLE: fret pressed
    TITLE --> CLEAR: fret pressed
    CLEAR --> COUNT: hit flags wiped
    COUNT --> PLAY: 3 beats
    PLAY --> PAUSE: SW8 up
    PAUSE --> PLAY: SW8 down
    PLAY --> FAILED: rock meter empty
    PLAY --> RESULTS: song over
    FAILED --> TITLE: fret pressed
    RESULTS --> TITLE: fret pressed
```

*Figure 2. The game's state machine.*

CLEAR erases the last song's hit flags. COUNT shows "3 2 1" while the first notes slide in. On menu screens we ignore presses for 0.75 s, so a player still pressing buttons does not skip the results.

### 3.9 Text and graphics

- **Text:** we split the screen into a 40 × 30 grid of 16-pixel cells. For each cell, `text_overlay` picks a character based on the game state, and `font_rom` gives its 8 × 8 dot pattern.
- **Rock meter:** `rock_meter_draw` draws a bar that fills from the bottom.
- **Background notes:** `bg_decor` scatters small music notes that drift upward. A fixed formula turns each cell's position into a random-looking number that decides whether the cell has a note.

### 3.10 Audio

- **Setup (`i2c_config`):** after reset, a state machine writes eight settings to the audio chip over I²C. LEDR8 lights if the chip does not answer.
- **Tone (`tone_gen`):** a 24-bit counter and a 64-entry sine table make each note. A volume envelope fades notes in and out so they do not click.
- **Output (`audio_dac_if`):** one counter divides the 25 MHz clock into the chip's clocks and sends each sample bit by bit, 48,828 times per second.
- **Melody:** at each new row, the pitch in that row starts a note, holds the current note, or goes silent.

### 3.11 Files

| Folder / file | Contents |
| :-- | :-- |
| `quartus/` | Quartus project, pin assignments, timing constraints, top-level file |
| `rtl/fret_hero_core.v` | Connects every module (start reading here) |
| `rtl/` | One module per file, each with a header comment explaining it |
| `charts/` | The four song charts (text) |
| `data/` | Memory files generated from the charts and tables |
| `tools/` | Python scripts that build the memory files |
| `sim/` | Nine self-checking testbenches and `run_all.do` |

### 3.12 Extending the project

- **Change or add a song.** Edit a file in `charts/`, then run this from the project root and recompile:
  `python3 tools/chart2mif.py charts/song0.txt charts/song1.txt charts/song2.txt charts/song3.txt`
  The script reports mistakes by line number. Notes must be on even rows, and the first 16 rows must be empty (they play during the countdown). Song names on the title screen are in `rtl/text_overlay.v`.
- **More than four songs.** Widen the 2-bit song number in `fret_hero_core.v`, `chart_rom.v` and `song_info.v`, and give the script more charts.
- **Change the difficulty.** Edit `HIT_WINDOW`, `ROCK_HIT` and `ROCK_MISS` at the top of `fret_hero_core.v`.
- **Change colors or sizes.** Edit the parameters at the top of `note_renderer.v` and `rock_meter_draw.v`.
- **Add a feature.** Scoring rules go in `score_logic.v`. A new screen needs a state in `game_fsm.v` and its text in `text_overlay.v`.
- **Test a change.** Run `do run_all.do` from the `sim` folder in ModelSim before compiling.

---

## 4. Results

### 4.1 What works

We tested every feature on the board, and all of them work:

- Rules page, title screen and song choice
- Notes scroll smoothly on all four songs
- Hits, misses and wrong presses are judged correctly
- Streak, multiplier and score show on screen and on the HEX displays
- The rock meter falls on misses, and the song fails when it empties
- Results screen, pause and reset
- The melody plays in time with the notes and mutes after a miss

<img src="https://github.com/user-attachments/assets/8e8039fc-730a-4e96-9ccf-c589dbb4d2fe" alt="Results screen: SONG COMPLETE, score 018300, best streak 0028, notes hit 72%" width="380">

*Figure 3. The results screen after one of our runs: 18,300 points, a best streak of 28, and 72% of notes hit.*

### 4.2 Simulation

We wrote a self-checking testbench for each main module. Each one prints PASS or FAIL. To run them all, open Questa (or ModelSim), change to the `sim` folder and type `do run_all.do`.

| Testbench | Checks |
| :-- | :-- |
| `tb_vga_sync` | Sync timing and visible area |
| `tb_beat_counter` | Tick rate, pause, restart |
| `tb_hit_checker` | Early, late and missed notes, chords, wrong presses |
| `tb_score_logic` | Multiplier, streak, score, rock meter |
| `tb_game_fsm` | Every state change |
| `tb_i2c_config` | The eight audio chip settings |
| `tb_audio_dac_if` | Audio bit order and timing |
| `tb_bin2bcd` | Binary to decimal |
| `tb_divider` | Division |

### 4.3 FPGA resources

From the Quartus compilation report:

| Resource | Used | Available |
| :-- | :-: | :-: |
| Logic (ALMs) | 1,185 (4%) | 32,070 |
| Registers | 726 | |
| Block memory bits | 65,536 (2%) | 4,065,280 |
| DSP blocks | 5 (6%) | 87 |
| PLLs | 0 | 6 |

The game uses only 4% of the FPGA. The Timing Analyzer reports an Fmax of 49.78 MHz for our 25 MHz clock, so the logic runs about twice as fast as it needs to.

### 4.4 Songs and timing

| Song | BPM | Notes | Length | Hit window | Note on screen for |
| :-- | :-: | :-: | :-: | :-: | :-: |
| Ode to Joy | 100 | 124 | 82 s | ±94 ms | 2.0 s |
| Für Elise | 100 | 182 | 81 s | ±94 ms | 2.0 s |
| Mountain King | 130 | 332 | 92 s | ±72 ms | 1.5 s |
| Bumblebee | 200 | 417 | 68 s | ±47 ms | 1.0 s |

The hit window is set in ticks, so it shrinks as the tempo rises. Faster songs are harder in two ways: more notes per second (6.1 on Bumblebee against 1.5 on Ode to Joy) and less time to hit each one.

### 4.5 How we improved the design

We built the game in stages and tested each on the board before adding the next.

| Version | What changed |
| :-- | :-- |
| Stage 1 | VGA timing and a static highway; fret markers light with the keys |
| Stages 2–6 | Scrolling notes, judging, scoring, rock meter, game states, text, audio, plus Star Power, held notes and a strum button |
| v2 | Rules page, four songs, background notes |
| v3 (final) | Removed Star Power, held notes and the strum button |

The extra features each added rules spread over several modules. They made the design harder to test and explain without adding much to the game, so we removed them:

| Measure | Before (v2) | After (v3) |
| :-- | :-: | :-: |
| Verilog lines in `rtl/` | 3,035 | 2,540 |
| Modules | 27 | 23 |
| Bits per chart row | 16 | 11 |

We also moved from the DE2-115 in our proposal to the DE1-SoC. It has the same audio chip and a VGA port, so the design carried over.

---

## 5. Conclusion

We built a complete rhythm game in hardware on a DE1-SoC. It scrolls notes on a VGA monitor, judges each press within a timing window, keeps score with a streak multiplier and a rock meter, and plays each song's melody. It has four songs, a rules page and a results screen.

The key decision was to drive everything from one song-position counter. The renderer turns a screen line into a chart row with one subtraction. The hit checker finds the one row to judge without searching. The melody reads the row at the hit line. This keeps the screen, the judging and the sound in step without a processor or a stored image.

---

## 6. Pictures and Video

**Demo video:** [Fret Hero demo on YouTube](https://youtube.com/shorts/npopjniJcqc)

[![Fret Hero demo video](https://img.youtube.com/vi/npopjniJcqc/0.jpg)](https://youtube.com/shorts/npopjniJcqc)

<img src="https://github.com/user-attachments/assets/0ccf88de-e22f-4d30-89b0-073e1eb4010f" alt="Rules page on the monitor, with the DE1-SoC board in front" width="380">

*Figure 4. The rules page, shown after power-up or reset. The DE1-SoC board is in front of the monitor.*

<img src="https://github.com/user-attachments/assets/d9fe41f0-30de-470c-8f9e-be17f9363a3a" alt="Gameplay paused: notes in the four lanes, score 7600, rock meter about half full" width="560">

*Figure 5. Gameplay, paused. Notes are coming down the four lanes, the yellow and blue frets are held, the score is 7,600, the rock meter is about half full, and the background music notes drift at the sides.*

The results screen is shown in Figure 3 in [Results](#4-results).

---

## 7. Citations

### Borrowed design elements

- **AI-generated code.** The Verilog in `rtl/` and `quartus/`, the testbenches in `sim/`, and the Python scripts in `tools/` were written with [Claude](https://www.anthropic.com/claude), an AI assistant by Anthropic, from our proposal and requirements. We chose the game, features and songs, tested each stage on the board, and simplified the design. Every one of these files is marked at the top with this line:

  ```verilog
  // Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
  ```

- **Course material.** Our Verilog style follows Dr. Peter Jamieson's ECE 287 lecture videos.
- **Other students.** We did not use code or ideas from classmates or past projects.

### References

- Terasic, [DE1-SoC User Manual](https://people.ece.cornell.edu/land/courses/ece5760/DE1_SOC/DE1-SoC_User_manualv.1.2.2_revE.pdf): board features and pins
- Wolfson, [WM8731 datasheet](https://people.ece.cornell.edu/land/courses/ece5760/DE1_SOC/Wolfson-WM8731-audio-CODEC.pdf): audio chip settings and data format
- [tinyvga.com, 640 × 480 @ 60 Hz](http://tinyvga.com/vga-timing/640x480@60Hz): VGA timing
- Wikipedia: [Guitar Hero](https://en.wikipedia.org/wiki/Guitar_Hero), [I²C](https://en.wikipedia.org/wiki/I%C2%B2C), [I²S](https://en.wikipedia.org/wiki/I%C2%B2S), [Direct digital synthesis](https://en.wikipedia.org/wiki/Direct_digital_synthesis), [MIDI tuning standard](https://en.wikipedia.org/wiki/MIDI_tuning_standard), [Double dabble](https://en.wikipedia.org/wiki/Double_dabble)

### Music

All four songs are in the public domain: *Ode to Joy* (Beethoven, 1824), *Für Elise* (Beethoven, 1810), *In the Hall of the Mountain King* (Grieg, 1875) and *Flight of the Bumblebee* (Rimsky-Korsakov, 1900). The charts are our own simplified arrangements.
