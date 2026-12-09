#!/usr/bin/env python3
# Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
"""chart2mif.py -- turns the four text charts into the files the FPGA build uses.

Usage (from the project root):
    python3 tools/chart2mif.py charts/song0.txt charts/song1.txt charts/song2.txt charts/song3.txt

The order on the command line is the order on the title screen (song 0..3).

Writes:
    data/charts.mem     all four songs, for $readmemh (Quartus and ModelSim)
    data/charts.mif     the same data as a Quartus memory file (for reference
                        or for the In-System Memory Content Editor)
    rtl/song_info.v     tiny generated module with each song's BPM and length

CHART TEXT FORMAT
    TITLE Ode to Joy                 (information only)
    BPM 100                          (40..255)
    # comment lines and blank lines are ignored
    # then ONE LINE PER CHART ROW (a 16th note):   G R Y B  pitch
    - - x -  E4
    - - - -  .
    x - - -  C4

    lane columns (green red yellow blue):
        -   nothing
        x   a note
    pitch (the sheet-music note on this row; for reference only):
        C4, F#3, Bb4 ...   start a new note (C4 = middle C)
        .                  keep holding the previous note
        REST               silence

RULES THE HARDWARE RELIES ON (checked here, with line numbers)
    - lane notes (x) only on even rows: the 8th-note grid
    - the first 16 rows have no lane notes (room for the 3-2-1 countdown)
    - at most 1000 rows per song

ROM WORD (11 bits per row)
    [10]    blue note      [9] yellow note      [8] red note      [7] green note
    [6:0]   pitch: 0 silence, 1..126 MIDI note number, 127 hold
    So word[7 + L] is lane L, with lane 0 = green.
"""
import os
import sys

NUM_SONGS = 4
ROWS_PER_SONG = 1024          # address space per song in the ROM
MAX_ROWS = 1000
LEAD_IN_ROWS = 16
PITCH_HOLD = 127
NOTE_SEMITONES = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


class ChartError(Exception):
    pass


def parse_pitch(token, where):
    """'C4' -> 60, '.' -> 127, 'REST' -> 0"""
    if token == ".":
        return PITCH_HOLD
    if token.upper() == "REST":
        return 0
    name = token[0].upper()
    if name not in NOTE_SEMITONES:
        raise ChartError("%s: '%s' is not a pitch (use C4, F#3, Bb4, '.', or REST)" % (where, token))
    rest = token[1:]
    semitone = NOTE_SEMITONES[name]
    if rest[:1] == "#":
        semitone += 1
        rest = rest[1:]
    elif rest[:1] == "b":
        semitone -= 1
        rest = rest[1:]
    try:
        octave = int(rest)
    except ValueError:
        raise ChartError("%s: '%s' needs an octave number, like C4" % (where, token))
    midi = 12 * (octave + 1) + semitone
    if not 1 <= midi <= 126:
        raise ChartError("%s: pitch '%s' is out of range" % (where, token))
    return midi


def parse_chart(path):
    """Returns (title, bpm, list of 16-bit words)."""
    title, bpm, rows = None, None, []       # rows: (lanes[4], pitch, line_no)
    with open(path) as f:
        for line_no, raw in enumerate(f, start=1):
            where = "%s line %d" % (os.path.basename(path), line_no)
            # A '#' inside a pitch like F#3 must survive, so a comment is only
            # a '#' that starts the line or follows a space.
            if raw.lstrip().startswith("#"):
                continue
            line = raw.strip()
            if " #" in line:
                line = line.split(" #", 1)[0].strip()
            if not line:
                continue
            tokens = line.split()
            key = tokens[0].upper()
            if key == "TITLE":
                title = " ".join(tokens[1:])
                continue
            if key == "BPM":
                try:
                    bpm = int(tokens[1])
                except (IndexError, ValueError):
                    raise ChartError("%s: BPM needs a whole number" % where)
                if not 40 <= bpm <= 255:
                    raise ChartError("%s: BPM must be 40..255" % where)
                continue
            # ---- a chart row ----
            if len(tokens) != 5:
                raise ChartError("%s: expected 'G R Y B pitch', got '%s'" % (where, line))
            lanes = tokens[0:4]
            for t in lanes:
                if t not in ("-", "x"):
                    raise ChartError("%s: lane entries must be '-' or 'x', got '%s'" % (where, t))
            pitch = parse_pitch(tokens[4], where)
            rows.append((lanes, pitch, line_no))

    name = os.path.basename(path)
    if bpm is None:
        raise ChartError("%s: no BPM line" % name)
    if len(rows) <= LEAD_IN_ROWS:
        raise ChartError("%s: needs more than %d rows" % (name, LEAD_IN_ROWS))
    if len(rows) > MAX_ROWS:
        raise ChartError("%s: %d rows, the limit is %d" % (name, len(rows), MAX_ROWS))

    words = []
    for i, (lanes, pitch, line_no) in enumerate(rows):
        where = "%s line %d" % (name, line_no)
        word = pitch
        for lane in range(4):
            if lanes[lane] == "x":
                if i % 2 != 0:
                    raise ChartError("%s: notes (x) must be on even rows; this is row %d" % (where, i))
                if i < LEAD_IN_ROWS:
                    raise ChartError("%s: the first %d rows must have no notes" % (where, LEAD_IN_ROWS))
                word |= 1 << (7 + lane)
        words.append(word)
    return title or name, bpm, words


def main(argv):
    if len(argv) != 1 + NUM_SONGS:
        print(__doc__)
        return 2
    root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
    data_dir = os.path.join(root, "data")
    rtl_dir = os.path.join(root, "rtl")
    os.makedirs(data_dir, exist_ok=True)

    try:
        songs = [parse_chart(path) for path in argv[1:]]
    except ChartError as e:
        print("ERROR:", e)
        return 1

    memory = []
    for title, bpm, words in songs:
        memory += words + [0] * (ROWS_PER_SONG - len(words))

    with open(os.path.join(data_dir, "charts.mem"), "w") as f:
        for word in memory:
            f.write("%03x\n" % word)

    with open(os.path.join(data_dir, "charts.mif"), "w") as f:
        f.write("-- generated by tools/chart2mif.py; do not edit\n")
        f.write("WIDTH=11;\nDEPTH=%d;\nADDRESS_RADIX=HEX;\nDATA_RADIX=HEX;\nCONTENT BEGIN\n" % len(memory))
        for addr, word in enumerate(memory):
            f.write("  %03X : %03X;\n" % (addr, word))
        f.write("END;\n")

    with open(os.path.join(rtl_dir, "song_info.v"), "w") as f:
        f.write("// ============================================================================\n")
        f.write("// song_info.v  --  GENERATED by tools/chart2mif.py. Do not edit by hand;\n")
        f.write("// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.\n")
        f.write("//                  edit the charts and re-run the tool.\n")
        f.write("// ----------------------------------------------------------------------------\n")
        f.write("// Tempo and length of each song, taken from the chart files.\n")
        for i, (title, bpm, words) in enumerate(songs):
            f.write("//   song %d: %s\n" % (i, title))
        f.write("// PORTS  song in (0..3), bpm out (beats per minute), rows out (chart length)\n")
        f.write("// ============================================================================\n")
        f.write("module song_info (\n    input  wire [1:0] song,\n    output reg  [7:0] bpm,\n    output reg  [9:0] rows\n);\n")
        f.write("    always @(*) begin\n        case (song)\n")
        for i, (title, bpm, words) in enumerate(songs):
            label = "2'd%d:   " % i if i < NUM_SONGS - 1 else "default:"
            f.write("            %s begin bpm = 8'd%d; rows = 10'd%d; end\n" % (label, bpm, len(words)))
        f.write("        endcase\n    end\nendmodule\n")

    for i, (title, bpm, words) in enumerate(songs):
        notes = sum(bin((w >> 7) & 0xF).count("1") for w in words)
        seconds = len(words) * 60.0 / (bpm * 4)
        print("song %d: %-34s %3d BPM, %4d rows, %3d notes, %.0f s" % (i, title, bpm, len(words), notes, seconds))
    print("wrote data/charts.mem, data/charts.mif, rtl/song_info.v")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
