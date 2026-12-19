"""Turn every captured refresh and the speaker track into one MP4. No filtering, no skipped fields."""
import subprocess, wave, re, json
import numpy as np
PERIOD = .017808
def export(d, out, log, wake=False):
    n = len(list(d.glob('img*.png'))); first = float(re.search(r'STARTFILM\s+([\d.]+)', log)[1])
    skip = 0
    if wake:
        events = np.genfromtxt(out/'water.tsv', names=True)
        splash = events[(events['actor']==3) & (events['pressure']>=100)][0]['time']
        skip = max(0, round((splash - .32) / PERIOD))
    n -= skip
    first += skip * PERIOD
    filename = 'Wake.mp4' if wake else 'Orbit64Crown.mp4'
    vf = ('crop=192:120:160:224,scale=1920:1440:flags=neighbor,setsar=1' if wake else 'scale=1920:1200:flags=neighbor,setsar=5/6') + ',format=yuv420p'
    with wave.open(str(d / 'speaker.wav'), 'rb') as w:
        hz, ch = w.getframerate(), w.getnchannels(); w.setpos(min(w.getnframes(), round(first * hz)))
        pcm = np.frombuffer(w.readframes(round(n * PERIOD * hz)), '<i2').reshape(-1, ch)
    assert len(pcm) == round(n * PERIOD * hz), "speaker capture ended early"
    mono = pcm[:, int(np.abs(pcm.astype('i4')).max(0).argmax())] if len(pcm) else np.zeros(1, '<i2')
    with wave.open(str(d / 'mono.wav'), 'wb') as w: w.setparams((1, 2, hz, len(mono), 'NONE', '')); w.writeframes(mono.tobytes())
    subprocess.run(['ffmpeg', '-nostdin', '-v', 'error', '-y', '-framerate', '1000000/17808', '-start_number', str(skip + 1), '-i', 'img%06d.png', '-i', 'mono.wav', '-map', '0:v', '-map', '1:a', '-c:v', 'libx264', '-threads', '8',
                    '-vf', vf, '-crf', '12', '-preset', 'medium', '-x264-params', 'chroma-qp-offset=-12:deadzone-inter=6:deadzone-intra=6', '-c:a', 'aac', '-b:a', '128k', '-movflags', '+faststart', filename], cwd=d, check=True, creationflags=subprocess.CREATE_NO_WINDOW)
    (out / filename).write_bytes((d / filename).read_bytes())
    (out / 'recording.json').write_text(json.dumps(dict(refreshes=n, period_s=PERIOD, skip=skip, filter=vf, audio='emulated DMV speaker, mono', speaker_peak=int(np.abs(mono.astype('i4')).max())), indent=1))
