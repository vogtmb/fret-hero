# Fret Hero

**A Guitar Hero-style rhythm game in Verilog on the DE1-SoC FPGA**

ECE 287 Final Project, Fall 2026 · Michael Vogt and Josh Ward

<img src="https://github.com/user-attachments/assets/84f5ffd6-32a6-48aa-adb7-ebd197b46413" alt="Fret Hero title screen on the monitor, with the DE1-SoC board in front" width="360">

*The title screen, with the DE1-SoC board in front. [Watch the demo video](https://youtube.com/shorts/UIwFS818U9Q).*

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

We built a rhythm game like *Guitar Hero* on a DE1-SoC FPGA board. Notes scroll down four lanes on a VGA monitor. The player presses the matching button as each note reaches a line. Hit notes disappear. The player wins by reaching the end of the song and loses if they miss too many notes.

The game has to keep two things in step: where the notes are on the screen, and when a press counts as on time. If they drift apart, the game feels wrong.

We built it with digital logic only. There is no processor, no software and no stored picture. The hardware computes each pixel and each judgment when it is needed.

---

## 2. Background

**Rhythm games.** In [Guitar Hero](https://en.wikipedia.org/wiki/Guitar_Hero), notes travel toward a target line and the player presses a fret button as each note crosses it. A "rock meter" falls on misses, and the song ends if it empties. We used these rules.

**The board.** The [Terasic DE1-SoC](https://people.ece.cornell.edu/land/courses/ece5760/DE1_SOC/DE1-SoC_User_manualv.1.2.2_revE.pdf) has a Cyclone V FPGA, a 50 MHz clock, four push buttons, ten switches, LEDs, six seven-segment displays and a VGA port.

**VGA.** A monitor draws one pixel at a time, left to right and top to bottom, 60 times a second. The FPGA sends each pixel's color, an HSYNC pulse after each line and a VSYNC pulse after each frame. At 640 × 480, a line is 800 clocks (640 visible) and a frame is 525 lines (480 visible), using a 25 MHz clock ([timing table](http://tinyvga.com/vga-timing/640x480@60Hz)). The monitor always asks for pixels in the same order, so we compute each color at the moment it is needed instead of storing an image.

**Decimal digits.** Counts are stored in binary, but the screen and the seven-segment displays need decimal digits. We convert with the [double dabble](https://en.wikipedia.org/wiki/Double_dabble) method, which needs only shifts and small adders instead of dividing by 10.

---

## 3. Design

This section explains how the game works and what you need to know to change or extend it.

### 3.1 Using the game

Program the board with `quartus/output_files/fret_hero.sof` and connect a VGA monitor. Start with all switches down.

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
- Press a fret as its note crosses the white line. A hit note disappears, the fret marker flashes white, and HITS goes up by 1.
- Hits raise the ROCK meter by 2 and misses lower it by 3.
- **Win:** reach the end of the song: "YOU WIN".
- **Lose:** the ROCK meter empties: "YOU LOSE".
- Both end screens show notes hit out of notes played, for example 089/124. HEX2 to HEX0 also show notes hit.

### 3.2 Overview

Everything runs on one 25 MHz clock (the 50 MHz board clock divided by 2). One counter holds the song position, and the screen and the judging both read it. That is how they stay in step.

```mermaid
flowchart LR
    BTN["Buttons"] --> FSM["game_fsm"]
    BTN --> HIT["hit_checker"]
    FSM --> BEAT["beat_counter<br/>song position"]
    BEAT --> HIT
    BEAT --> REND["note_renderer"]
    ROM[("chart ROM")] --> HIT
    ROM --> REND
    HIT --> FLAGS[("hit_flags")]
    FLAGS --> REND
    HIT --> SCORE["score_logic"]
    SCORE --> FSM
    REND --> VGA["VGA monitor"]
    SCORE --> VGA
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
- - x -  E4      note in the yellow lane
- - - -  .       no note
x - - -  C4      note in the green lane
```

Our script `tools/chart2mif.py` checks the charts and packs each row into an 11-bit word. Bits 10–7 are the blue, yellow, red and green notes, so "lane L has a note" is `word[7 + L]`. Bits 6–0 hold the row's note name from the sheet music, kept for reference; the hardware ignores them. All four songs share one 4,096-word ROM, addressed by `{song, row}`.

We use two copies of the ROM, because the renderer and the hit checker each read a different row at the same time.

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

**Hit notes disappear.** The ROM cannot change, so a small RAM, `hit_flags`, keeps one bit per lane for each of the 1,024 rows. When a note is hit, the hit checker sets its bit, and the renderer stops drawing it. While the title screen is showing, a counter writes zeros to all 1,024 rows over and over. One pass takes 41 µs, and the title screen always stays up at least 0.75 s, so every song starts with no flags set.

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

A lane is a hit if its fret was just pressed, the row has a note there, it was not already hit, and we are inside the window. When the window closes, notes that were not hit are **misses**. A press that hits nothing is ignored.

### 3.7 Scoring: `score_logic`

| Quantity | Rule |
| :-- | :-- |
| Hits | +1 per note hit |
| Total | +1 per note hit or missed |
| Rock meter | 0–63, starts at 32; +2 per hit, −3 per miss; reaching 0 loses the song |

Two lanes can be hit on the same clock (a chord), so the module first counts the 1s in each 4-bit hit or miss mask. The rock meter is computed 9 bits wide and then clamped to 0–63, so it can never wrap around.

### 3.8 Game states: `game_fsm`

```mermaid
stateDiagram-v2
    [*] --> TITLE
    TITLE --> COUNT: fret pressed
    COUNT --> PLAY: 3 beats
    PLAY --> PAUSE: SW8 up
    PAUSE --> PLAY: SW8 down
    PLAY --> FAILED: rock meter empty (lose)
    PLAY --> RESULTS: song over (win)
    FAILED --> TITLE: fret pressed
    RESULTS --> TITLE: fret pressed
```

*Figure 2. The game's state machine.*

On the title screen, the song clock, the judging, the score and the hit flags are all held cleared, so each song starts fresh. COUNT shows "3 2 1" while the first notes slide in. From PLAY, losing is checked first, then the end of the song, then pause. On the title and end screens we ignore presses for 0.75 s, so a player still pressing buttons does not skip past the result.

### 3.9 Text, numbers and the rock meter

- **Text:** we split the screen into a 40 × 30 grid of 16-pixel cells. For each cell, `text_overlay` picks a character based on the game state, and `font_rom` gives its 8 × 8 dot pattern.
- **Numbers:** two `bin2bcd` modules turn the hit and total counts into decimal digits for the screen, and `seven_seg` shows notes hit on HEX2 to HEX0.
- **Rock meter:** `rock_meter_draw` draws a bar that fills from the bottom: red when low, yellow in the middle, green when high.

### 3.10 Files

| Folder / file | Contents |
| :-- | :-- |
| `quartus/` | Quartus project, pin assignments, timing constraints, top-level file |
| `rtl/fret_hero_core.v` | Connects every module (start reading here) |
| `rtl/` | One module per file, each with a header comment explaining it |
| `charts/` | The four song charts (text) |
| `data/` | Memory files generated from the charts and the font |
| `tools/` | Python scripts that build the memory files |
| `sim/` | Six self-checking testbenches and `run_all.do` |

### 3.11 Extending the project

- **Change or add a song.** Edit a file in `charts/`, then run this from the project root and recompile:
  `python3 tools/chart2mif.py charts/song0.txt charts/song1.txt charts/song2.txt charts/song3.txt`
  The script reports mistakes by line number. Notes must be on even rows, and the first 16 rows must be empty (they play during the countdown). Song names on the title screen are in `rtl/text_overlay.v`.
- **More than four songs.** Widen the 2-bit song number in `fret_hero_core.v`, `chart_rom.v` and `song_info.v`, and give the script more charts.
- **Change the difficulty.** Edit `HIT_WINDOW`, `ROCK_HIT` and `ROCK_MISS` at the top of `fret_hero_core.v`.
- **Change colors or sizes.** Edit the parameters at the top of `note_renderer.v` and `rock_meter_draw.v`.
- **Add a feature.** Scoring rules go in `score_logic.v`. A new screen needs a state in `game_fsm.v` and its text in `text_overlay.v`.
- **Test a change.** Run `do run_all.do` from the `sim` folder in Questa or ModelSim before compiling.

### 3.12 Why everything runs on one 25 MHz clock

At the demo, Dr. Jamieson asked why we did not run the game logic at 50 MHz and only the VGA at 25 MHz. Here is the reasoning behind running everything at 25 MHz.

**The screen sets the clock.** At 640 × 480 the monitor needs a new pixel every 40 ns, so the VGA side has to run at 25 MHz. We have no stored picture: `note_renderer` works out each pixel's color from the song position, the chart ROM and `hit_flags` at the moment the pixel is sent. So most of the design is tied to the pixel clock.

**The game logic does not need more speed.** The fastest thing the game counts is ticks, and at 200 BPM that is only about 427 ticks per second. The tightest hit window is ±47 ms, and one 25 MHz clock is 40 ns, about a million times smaller. Running the judging at 50 MHz would measure presses to 20 ns instead of 40 ns, which no player could feel. The slowest jobs are also short: `bin2bcd` takes about 11 clocks (0.44 µs) and wiping `hit_flags` takes 41 µs.

**Two clocks would cost more than they give.** If the logic ran at 50 MHz, every signal the renderer reads from it (the song position, the hit flags, the counts, the rock meter and the game state) would cross between two clock domains. Because 25 MHz is made from 50 MHz, Quartus could still check those paths, but each crossing is one more place where a value can be caught while it changes. Every path would also have to finish in 20 ns instead of 40 ns. With one clock, every flip-flop updates on the same edge, so the screen and the judging always see the same song position, and the Timing Analyzer checks one clock against itself.

**When 50 MHz would make sense.** A faster logic clock helps when the logic has more work per pixel than one clock allows, for example reading several memory words for each pixel, or a game that has to finish a long calculation inside one frame. Our design does one ROM read per screen line and one judgment per clock, so it never needed the extra speed.

**What we would change.** We make 25 MHz by toggling a flip-flop at 50 MHz (`clock_gen.v`). It is simple and exact, but the clock then comes out of logic instead of a dedicated clock circuit. A PLL, which the board has six of, is the more standard way to make a clock and is what we would use in a larger design. `clock_gen` already has a `locked` output so a PLL can be swapped in without changing the rest of the design.

---

## 4. Results

### 4.1 What works

We tested every feature on the board, and all of them work:

- Title screen and song choice
- Notes scroll smoothly on all four songs
- Hits and misses are judged correctly; hit notes disappear and the fret marker flashes
- The hit count shows on screen and on the HEX displays
- The rock meter rises and falls, and the player loses when it empties
- The player wins by reaching the end of a song
- Pause and reset

<img src="https://github.com/user-attachments/assets/113371c0-348c-4f5f-8e81-4c1e56164d78" alt="YOU WIN screen showing notes hit out of notes played" width="300">

*Figure 3. The YOU WIN screen after finishing a song, with notes hit out of notes played.*

### 4.2 Simulation

We wrote a self-checking testbench for each main module. Each one prints PASS or FAIL. To run them all, open Questa (or ModelSim), change to the `sim` folder and type `do run_all.do`.

| Testbench | Checks |
| :-- | :-- |
| `tb_vga_sync` | Sync timing and visible area |
| `tb_beat_counter` | Tick rate, pause, restart |
| `tb_hit_checker` | Early, late and missed notes, chords, presses with no note, the hit-flag writes |
| `tb_score_logic` | Hit and total counts, rock meter limits, the lose condition |
| `tb_game_fsm` | Every state change, including win, lose and pause |
| `tb_bin2bcd` | Binary to decimal |

### 4.3 FPGA resources

From the Quartus compilation report:

| Resource | Used | Available |
| :-- | :-: | :-: |
| Logic (ALMs) | 608 (2%) | 32,070 |
| Registers | 341 | |
| Pins | 96 (21%) | 457 |
| Block memory bits | 36,864 (<1%) | 4,065,280 |
| DSP blocks | 0 | 87 |
| PLLs | 0 | 6 |

The game uses about 2% of the FPGA. The memory is exactly two chart ROM copies at 4 bits × 4,096 rows plus the 1,024 × 4 hit-flag RAM: Quartus removed the 7 pitch bits of each chart word because nothing reads them.

### 4.4 Songs and timing

| Song | BPM | Notes | Length | Hit window | Note on screen for |
| :-- | :-: | :-: | :-: | :-: | :-: |
| Ode to Joy | 100 | 124 | 82 s | ±94 ms | 2.0 s |
| Für Elise | 100 | 182 | 81 s | ±94 ms | 2.0 s |
| Mountain King | 130 | 332 | 92 s | ±72 ms | 1.5 s |
| Bumblebee | 200 | 417 | 68 s | ±47 ms | 1.0 s |

The hit window is set in ticks, so it shrinks as the tempo rises. Faster songs are harder in two ways: more notes per second (6.1 on Bumblebee against 1.5 on Ode to Joy) and less time to hit each one.

### 4.5 How we improved the design

We built the game in stages and tested each one on the board before adding the next:

1. VGA timing and a still highway, with fret markers that light up with the keys.
2. Notes that scroll from the chart ROM at the song's tempo.
3. Hit and miss judging, and hit notes that disappear.
4. The rock meter and the win and lose conditions.
5. The state machine, the title screen, the countdown and pause.
6. Text, the hit counter and the HEX displays.

Along the way we changed the design to make it simpler and easier to check:

- **One song-position counter.** Driving the screen and the judging from the same counter means they can never drift apart.
- **Notes only on even rows.** This lets the hit checker judge exactly one row at a time instead of searching nearby rows.
- **No separate clearing state.** The hit flags are wiped while the title screen is showing, which saved a state in the FSM.
- **Fewer features.** We kept the game to what we could test fully and explain line by line, and dropped extras such as a score multiplier.

We also removed the sound; Section 4.6 explains why.

We also moved from the DE2-115 in our proposal to the DE1-SoC. It has a VGA port and the same kind of FPGA, so the design carried over.

### 4.6 Why the final version has no sound

The demo videos in [Section 6](#6-pictures-and-video) were recorded with an earlier version that played each song's melody, so you can hear music in them. The final version has no sound.

The sound did not come from the FPGA. It came from a separate chip on the board, the Wolfson WM8731 audio codec. The FPGA has to set the chip up and then feed it numbers, and that took three extra modules:

- `i2c_config` wrote eight of the chip's control registers over I²C, a two-wire bus where the data line is shared and the chip has to answer each byte.
- `tone_gen` turned each chart row's note into a sine wave.
- `audio_dac_if` sent the samples to the chip bit by bit in I²S format, with three extra clocks the chip needs.

This was the part of the project we understood least. The register values and the bit formats come from the chip's datasheet, not from anything we had built in class. Our testbenches could only check that the FPGA sent the bits we intended. They could not tell us whether the chip accepted them, so when the sound was wrong, the only thing we could check was what came out of the speakers. We decided to remove the audio and keep a design we could explain and test fully.

Removing it also made the design smaller: three ROM copies became two, and the I²C pins, the tri-state data line and two testbenches went away. The charts still store each row's note from the sheet music, so sound could be added back later.

---

## 5. Conclusion

We built a complete rhythm game in hardware on a DE1-SoC. It scrolls notes on a VGA monitor, judges each press within a timing window, makes hit notes disappear, and tracks hits and a rock meter. The player wins by finishing the song and loses if the rock meter empties. It has four songs of increasing difficulty.

The key decision was to drive everything from one song-position counter. The renderer turns a screen line into a chart row with one subtraction. The hit checker finds the one row to judge without searching. This keeps the screen and the judging in step without a processor or a stored image.

---

## 6. Pictures and Video

**Full demo (2:53):** [Fret Hero demo on YouTube](https://youtube.com/shorts/UIwFS818U9Q). It shows the reset and title screen, three songs won, and Flight of the Bumblebee lost. Long stretches of play are sped up 5×.

*These videos were recorded before we removed the sound, so the melody can be heard. The final version is silent; see [4.6](#46-why-the-final-version-has-no-sound).*

[![Fret Hero full demo](https://img.youtube.com/vi/UIwFS818U9Q/0.jpg)](https://youtube.com/shorts/UIwFS818U9Q)

**One video per song:**

| Song | Result | Video |
| :-- | :-- | :-- |
| Ode to Joy | Won | [Watch](https://youtube.com/shorts/OUwW7Ddb7aw) |
| Für Elise | Won | [Watch](https://youtube.com/shorts/AllzN-CEcxc) |
| In the Hall of the Mountain King | Won | [Watch](https://youtube.com/shorts/1idiD9AlPDw) |
| Flight of the Bumblebee | Lost (rock meter emptied) | [Watch](https://youtube.com/shorts/s7X12LpU_bw) |

<img src="https://github.com/user-attachments/assets/cd7d0d79-e0cd-4acc-9966-3c0c9f8af54b" alt="Gameplay: notes scrolling down the four lanes during Ode to Joy" width="300"> <img src="https://github.com/user-attachments/assets/a9349770-7faf-46c4-9ae8-efda6b51f7b8" alt="Gameplay during In the Hall of the Mountain King" width="300">

*Figure 4. Gameplay during Ode to Joy (left) and In the Hall of the Mountain King (right). Notes slide down the four lanes; HITS is on the left and the ROCK meter on the right.*

<img src="https://github.com/user-attachments/assets/b34bcf64-8188-4c92-b317-5b6d1b8b8144" alt="YOU LOSE screen after the rock meter emptied" width="300">

*Figure 5. The YOU LOSE screen after the rock meter emptied during Flight of the Bumblebee.*

The title screen is at the top of this page, and the YOU WIN screen is Figure 3 in [Results](#4-results).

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
- [tinyvga.com, 640 × 480 @ 60 Hz](http://tinyvga.com/vga-timing/640x480@60Hz): VGA timing
- Wikipedia: [Guitar Hero](https://en.wikipedia.org/wiki/Guitar_Hero), [Double dabble](https://en.wikipedia.org/wiki/Double_dabble)

### Music

All four songs are in the public domain: *Ode to Joy* (Beethoven, 1824), *Für Elise* (Beethoven, 1810), *In the Hall of the Mountain King* (Grieg, 1875) and *Flight of the Bumblebee* (Rimsky-Korsakov, 1900). The charts are our own simplified arrangements.
