"""The tune: one voice, for the keyboard controller's beeper, in the DMV's own tones.

The controller (an 8741) sounds one note at a time: the bytes 6, note, length. Its
firmware holds a table of 42 notes, A2 to D6, at 300h in its ROM: note 33 is the first,
each one more is the next semitone, up to 74; the length is 32 plus the time in ticks
of 20.48 ms. The table is two delay counts a note, and the firmware's loop turns them
into a pitch: tones() works that out from the ROM itself, cycle for cycle. Every note
here is one of those 42 and nothing else can be sent. The controller hears nothing
while a note sounds, so each note stops a little before the next begins. pond.asm
steps through build/tune.inc using the software work clock.

Checked on the emulated controller, which runs that same ROM: with --probe this writes
all 42 notes in turn; run.py --test probe --wav records them and tunecheck.py --probe
measures each one's period. They agree with tones() to within a hundredth of a hertz."""
import sys, os
from pathlib import Path
BUILD = Path(__file__).resolve().parent / 'build'
TICK = 20.48        # ms: the controller's unit of length
FREE = 70           # ms the controller is left free before the next note, to take its bytes and read the keys
SHIFT = 0           # semitones the whole tune is moved by
ROMS = Path(os.environ.get('DMV_ROM_ZIP', 'dmv.zip'))


def tones():
    """Note number -> hertz, from the controller's own ROM: the two delay counts of each note and the
    cycles its tone loop spends (a cycle is 2.5 us: a 6 MHz crystal, fifteen periods to a cycle)."""
    import zipfile
    rom = zipfile.ZipFile(ROMS).read('dmv_mb_8741_32678.bin'); out = {}
    for n in range(33, 75):
        fine, coarse = rom[0x300 + 2 * (n - 32)], rom[0x301 + 2 * (n - 32)]
        half = 2 * fine + 7 if coarse == 0 else 2 * fine + 512 * (coarse - 1) + 2 * coarse + 10
        out[n] = 1 / (2 * half * 2.5e-6)
    return out


NAMES = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11}


def code(name):
    """'A4', 'C#5', 'Bb3' -> the controller's number for that note; '-' is a rest."""
    if name == '-': return 0
    n = NAMES[name[0]]; rest = name[1:]
    while rest[0] in '#b': n += 1 if rest[0] == '#' else -1; rest = rest[1:]
    midi = 12 * (int(rest) + 1) + n + SHIFT; assert 45 <= midi <= 86, name
    return midi - 12


def write(t16, notes, gate=1.0):
    """notes: (name, sixteenths). A note sounds for its time less FREE, or for `gate` of it if that is shorter."""
    out = []
    for name, d in notes:
        while d > 0:
            q = min(d, 12); ms = min(q * t16 - FREE, q * t16 * gate); out.append((code(name), 32 + max(1, int(ms / TICK)), q)); d -= q; name = '-' if d else name
    t = f'T16 equ {round(t16 / .512)}          ; a sixteenth note, in steps of 512 us\ntune:\n'
    t += ''.join(f'    db {p},{l},{d}\n' for p, l, d in out) + '    db 0,0,0\n'
    T = tones(); assert all(p == 0 or p in T for p, _, _ in out), 'a note the controller does not have'
    (BUILD / 'tune.inc').write_text(t); print('tune:', len(out), 'notes,', 3 * len(out) + 3, 'bytes,', round(sum(n[2] for n in out) * t16 / 1000, 1), 's a round')
    return out


def probe():
    """Every note the controller has, low to high, a third of a second each."""
    names = ['A', 'A#', 'B', 'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#']
    write(100, [('-', 4)] + [(names[k % 12] + str(2 + (k + 9) // 12), 4) for k in range(42)] + [('-', 12)] * 6)


# Am - F - C - G twice over: first as broken chords with a turn on the third beat, then a
# melody that leans on the chord's notes, and a last bar that climbs through E major back to A minor.
TUNE = [
    'E5 2 A5 2 C6 2 B5 1 A5 1 E5 2 A5 2 C5 2 E5 2',
    'F5 2 A5 2 C6 2 B5 1 A5 1 F5 2 A5 2 C5 2 F5 2',
    'E5 2 G5 2 C6 2 D6 1 C6 1 G5 2 E5 2 C5 2 E5 2',
    'D5 2 G5 2 B5 2 C6 1 B5 1 G5 2 D5 2 B4 2 D5 2',
    'A5 4 E5 2 A5 2 C6 3 B5 1 A5 2 E5 2',
    'F5 4 C5 2 F5 2 A5 3 G5 1 F5 2 C5 2',
    'G5 4 E5 2 G5 2 C6 3 D6 1 E6 2 C6 2',
    'D6 2 B5 2 G5 2 B5 2 E5 2 G#5 2 B5 2 E6 2',
    'A5 2 E5 1 A5 1 C6 2 A5 2 E6 3 D6 1 C6 2 A5 2',
    'F5 2 C5 1 F5 1 A5 2 F5 2 C6 3 B5 1 A5 2 F5 2',
    'G5 2 E5 1 G5 1 C6 2 G5 2 E6 3 D6 1 C6 2 G5 2',
    'B5 2 G5 1 B5 1 D6 2 B5 2 E6 2 D6 2 B5 2 G#5 2',
]


def tune():
    global SHIFT; SHIFT = -2          # written in A minor, played in G minor: the top note is then the beeper's highest
    notes = []
    for bar in TUNE:
        w = bar.split(); b = [(w[i], int(w[i + 1])) for i in range(0, len(w), 2)]; assert sum(d for _, d in b) == 16, bar
        notes += b
    return write(112, notes, gate=.78)


if __name__ == '__main__':
    probe() if '--probe' in sys.argv else tune()
