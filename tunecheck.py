"""Compare a recording of the beeper (run.py --wav or --film) with the tune as written: is
every note heard, when, and is its pitch the one the controller's own ROM gives that note.
With --probe the recording is of music.py --probe: all 42 of the controller's notes in turn."""
import sys, wave, re, json, numpy as np
from pathlib import Path
import music
ROOT = Path(__file__).resolve().parent


def heard(run):
    import gzip, io
    track = ROOT / 'evidence' / run / 'speaker.wav'
    source = str(track) if track.exists() else io.BytesIO(gzip.decompress(track.with_suffix('.wav.gz').read_bytes()))
    w = wave.open(source, 'rb')
    sr, ch = w.getframerate(), w.getnchannels()
    a = np.frombuffer(w.readframes(w.getnframes()), '<i2').reshape(-1, ch)[:, ch - 1].astype(float)
    e = np.nonzero(np.diff(np.signbit(a)))[0]; t = (e + a[e] / (a[e] - a[e + 1])) / sr          # each edge's time, between two samples
    cut = np.nonzero(np.diff(t) > .012)[0]; st = np.r_[0, cut + 1]; en = np.r_[cut, len(t) - 1]
    # a note: when it starts, how long it sounds, and its pitch from the median time between like edges
    ready = float(re.search(r'READY\s+([.0-9]+)',(track.parent/'run.log').read_text())[1])
    return [(t[s], t[x] - t[s], 1 / np.median(np.diff(t[s:x + 1][::2]))) for s, x in zip(st, en) if x - s > 4 and t[s] > ready - .1]          # (after the machine's own two beeps)


def check(run='demo'):
    rows = heard(run); T = music.tones()
    text = (ROOT / 'build/tune.inc').read_text(); tune = [tuple(map(int, l.split('db')[1].split(','))) for l in text.splitlines() if 'db' in l][:-1]
    T16 = int(re.search(r'T16 equ (\d+)', text).group(1)) * .512; exp = []; t = 0
    for p, l, d in tune * 4:
        if p: exp.append((t, p, l))
        t += d * T16 / 1000
    j = 0; off = rows[0][0] - exp[0][0]; err = []; cents = []; missing = []; slips = []
    for et, p, l in exp:
        if j >= len(rows): break
        ht, hd, hf = rows[j]; c = 1200 * np.log2(hf / T[p])
        if abs(c) < 60 and -0.03 < ht - off - et < 0.09: err.append((ht - off - et) * 1000); cents.append(c); j += 1
        elif abs(c) < 60 and 0.09 <= ht - off - et < 0.6: slips.append((round(et, 2), round((ht - off - et) * 1000))); off = ht - et; j += 1
        else: missing.append(round(et, 2))
    err = np.array(err); cents = np.array(cents)
    return dict(run=run, notes_heard=len(rows), notes_on_time=len(err), notes_missing=len(missing), missing_at=missing[:8], times_the_tune_fell_behind=len(slips),
                onset_error_ms=dict(mean=round(float(err.mean()), 1), sd=round(float(err.std()), 1), worst=round(float(np.abs(err).max()), 1)),
                pitch_against_the_controllers_own_table_cents=dict(mean=round(float(cents.mean()), 2), worst=round(float(np.abs(cents).max()), 2)))


def probe(run='probe'):
    rows = heard(run)[:42]; T = music.tones(); out = [dict(note=33 + i, rom_hz=round(T[33 + i], 2), heard_hz=round(f, 2), length_ms=round(d * 1000, 1)) for i, (_, d, f) in enumerate(rows)]
    (ROOT / 'evidence' / run / 'tones.json').write_text(json.dumps(out, indent=1))
    return dict(notes=len(out), lowest=out[0], highest=out[-1], worst_difference_hz=round(max(abs(o['rom_hz'] - o['heard_hz']) for o in out), 3))


def check_keys(run,seconds):
    """During keyboard input there are also short controller tones.
    Look for the nearest matching pitch in order, without reusing any onset.
    Allow the 70 ms keyboard gap on either side of the scheduled attack.
    """
    rows=heard(run)
    tones=music.tones()
    text=(ROOT/'build/tune.inc').read_text()
    score=[tuple(map(int,line.split('db')[1].split(','))) for line in text.splitlines() if 'db' in line][:-1]
    tick=int(re.search(r'T16 equ (\d+)',text)[1])*.000512
    deadline=0
    prev=-1
    offsets=[]
    missing=[]
    for pitch,_,length in score*4:
        if deadline>=seconds: break
        if pitch:
            candidates=[(abs(float(start-rows[0][0])-deadline),i) for i,(start,dur,freq) in enumerate(rows)
                        if i>prev and abs(1200*np.log2(freq/tones[pitch]))<60]
            if candidates and min(candidates)[0]<=music.FREE/1000:
                err,prev=min(candidates)
                offsets.append(err*1000)
            else:
                missing.append(round(deadline,3))
        deadline+=length*tick
    return dict(run=run, scheduled=len(offsets)+len(missing), matched=len(offsets),
                missing_at=missing, extra_tones=len(rows)-len(offsets),
                max_onset_error_ms=round(max(offsets),2), tolerance_ms=music.FREE)


if __name__ == '__main__':
    a = [x for x in sys.argv[1:] if not x.startswith('-')]
    print(probe(*a[:1]) if '--probe' in sys.argv else check(*a[:1]))
