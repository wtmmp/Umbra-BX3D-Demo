"""Boot the floppy in MAME. Without --test it opens the playable window.

Tests run hidden. They log every completed update, watch the GDC FIFO rule,
and can film every refresh. The Z80 always runs at the DMV's own 4 MHz.
"""
import argparse, subprocess, tempfile, re, shutil, json, math, os
from pathlib import Path
ROOT = Path(__file__).resolve().parent
MAME = os.environ.get('MAME', 'mame')
ROMS = Path(os.environ.get('DMV_ROMS', 'roms')).resolve()
SCRATCH = Path(os.environ.get('DMV_SCRATCH', tempfile.gettempdir()))
p = argparse.ArgumentParser()
p.add_argument('--wake',action='store_true',help='export the wading close-up from the native frames from just before the first splash')
p.add_argument('--test'); p.add_argument('--seconds', type=float, default=20); p.add_argument('--keys', default='')
p.add_argument('--stills', default=''); p.add_argument('--film', action='store_true'); p.add_argument('--wav', action='store_true'); p.add_argument('--bios', default='m05')
p.add_argument('--dump', default='', help='seconds at which to save all RAM banks and video memory')
p.add_argument('--check', type=int, default=0, help='save every Nth completed update for verify.py')
p.add_argument('--boot-film', action='store_true')

p.add_argument('--boxes',action='store_true')
p.add_argument('--stuck',action='store_true',help='force timer input to a static high level')
p.add_argument('--busy',action='store_true',help='hold speaker busy')
p.add_argument('--image',type=Path,help='boot a locally supplied compatible floppy image')
a = p.parse_args()
if (a.stuck or a.busy) and not a.test: p.error('test only')
if a.wake:
    if not a.test or a.seconds < 20: p.error('--wake requires --test and at least 20 seconds')
    a.film=True
SOURCE=ROOT
PLAY = r"""
-- Loading runs unthrottled for convenience. Play runs at the real speed.
local m=manager.machine
local bus=m.devices[':maincpu'].spaces.io
m.video.throttled=false
tap=bus:install_write_tap(0xf0,0xf0,'ready',function(p,v) if v==0xdb then m.video.throttled=true end end)
local esc=m.input:code_from_token('KEYCODE_ESC')
quit=emu.add_machine_frame_notifier(function() if m.input:code_pressed(esc) then m:exit() end end)
"""
SCRATCH.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory(prefix='orbit64pulse-', dir=SCRATCH) as tmp:
    d = Path(tmp); (d / 'cfg').mkdir()
    (d / 'cfg/dmv.cfg').write_text('<mameconfig version="10"><system name="dmv"><input><port tag=":CONFIG" type="CONFIG" mask="1" defvalue="1" value="0" /></input></system></mameconfig>')
    shutil.copyfile(a.image or SOURCE / 'dist/ORBIT64P.IMD', d / 'a.imd')
    cmd = [MAME, 'dmv', '-bios', a.bios, '-slot7a', '', '-slot1', '', '-slot2', '', '-rompath', ROMS, '-flop1', d / 'a.imd',
           '-skip_gameinfo', '-autoboot_delay', '0', '-autoboot_script', d / 'run.lua', '-homepath', d, '-cfg_directory', d / 'cfg', '-nvram_directory', d / 'nvram',
           '-snapshot_directory', d, '-nomouse', '-nofilter', '-view', 'screen 0 pixel']
    if not a.test:
        (d / 'run.lua').write_text(PLAY)
        cmd += ['-window', '-resolution', '1280x800', '-keepaspect', '-nounevenstretch', '-noautostretchxy', '-nosnapbilinear']
        subprocess.run([str(x) for x in cmd], cwd=d, check=True); raise SystemExit
    assert re.fullmatch('[a-z0-9_-]+', a.test); assert shutil.disk_usage(SCRATCH).free > 8 << 30
    out = ROOT / 'evidence' / a.test; out.mkdir(parents=True, exist_ok=True)
    for f in out.glob('*'):
        if f.suffix in ('.png', '.tsv', '.log', '.bin'): f.unlink()
    sym = {k: int(v, 16) for k, v in re.findall(r'^([\w.]+): EQU 0x(\w+)', (SOURCE / 'build/ORBIT.sym').read_text(), re.M)}
    sym['particle_base'] = sym.get('sky.parts',0)
    keys = [(float(t), k) for t, k in (x.split(':')[:2] for x in a.keys.split(',') if x)]
    L = 'local dir=%r\nlocal sy={%s}\nlocal keys={%s}\nlocal stills={%s}\nlocal dumps={%s}\nlocal duration=%g\nlocal film=%s\nlocal bootfilm=%s\nlocal every=%d\n' % (
        d.as_posix() + '/', ','.join(f'["{k}"]={v}' for k, v in sym.items()), ','.join('{%g,"%s"}' % k for k in keys), a.stills, a.dump, a.seconds, str(a.film).lower(), str(a.boot_film).lower(), a.check)
    L += "local stuck=%s\nlocal busy=%s\nlocal cadence=''\n" % (str(a.stuck).lower(),str(a.busy).lower())
    L += "local boxeslog=%s\n"%str(a.boxes).lower()
    L += "local builddir=%r\n" % ((SOURCE / 'build').as_posix() + '/')
    (d / 'run.lua').write_text(L + (ROOT / 'trace.lua').read_text())
    cmd += ['-video', 'none', '-sound', 'none', '-nothrottle', '-snapview', 'native', '-nosnapbilinear', '-seconds_to_run', str(math.ceil(a.seconds + 150))]
    if a.wav or a.film: cmd += ['-wavwrite', d / 'speaker.wav']
    r = subprocess.run([str(x) for x in cmd], cwd=d, capture_output=True, text=True, creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0), timeout=1500)
    log = r.stdout + r.stderr; (out / 'run.log').write_text(log); print(log[-1500:])
    for pat in ('still*.png', '*.tsv', '*.bin', 'boot*.png'):
        for f in d.glob(pat): shutil.copyfile(f, out / f.name)
    if (a.wav or a.film) and (d / 'speaker.wav').exists(): shutil.copyfile(d / 'speaker.wav', out / 'speaker.wav')
    if not re.search(r'VERIFY\s+[1-9]\d*\s+[1-9]\d*\s+0\b',log):
        raise SystemExit('payload or assembly check failed')
    if 'FINISHED' not in log: raise SystemExit('run did not finish')
    if not re.search(r'DISK\s+[1-9]\d*\s+0\s+0\b', log) or not re.search(r'faults\s+0\b',log) or not re.search(r'MEMORY\s+cf[\da-f]{2}\s+0\b',log) or any(x in log for x in ('CRASH', 'READ ERROR', 'BANK WRITE')):
        raise SystemExit('disk, FIFO or execution fault')
    if a.film:
        import capture; capture.export(d, out, log, wake=a.wake)
