"""Build and test helpers: assemble, make the bootable 320 KiB disk, run hidden MAME."""
import math, os, re, subprocess
from hashlib import sha256
from pathlib import Path

ROOT = Path(__file__).resolve().parent
BUILD = ROOT / 'build'
ASM = os.environ.get('SJASMPLUS', 'sjasmplus')
ZX0 = os.environ.get('ZX0', 'zx0')
NOWIN = getattr(subprocess, 'CREATE_NO_WINDOW', 0)


def run(*args, cwd=ROOT, **kw):
    return subprocess.run([str(a) for a in args], check=True, cwd=cwd, creationflags=NOWIN, **kw)


def assemble(source, out, sym=None, defines=()):
    """Assemble one source file to a raw binary; returns the symbol table."""
    out = Path(out); sym = Path(sym or out.with_suffix('.sym'))
    args = [ASM, '--nologo', '--msg=war', '--inc=src', '--inc=build/data', f'--sym={sym}', f'--raw={out}']
    args += [f'-D{d}' for d in defines] + [source]
    r = subprocess.run([str(a) for a in args], cwd=ROOT, creationflags=NOWIN, capture_output=True, text=True)
    if r.returncode:
        print(r.stdout + r.stderr); raise SystemExit('assembly failed: ' + str(source))
    if r.stderr.strip(): print(r.stderr.strip())
    return symbols(sym)


def symbols(path):
    return {k: int(v, 16) for k, v in re.findall(r'^([\w.]+): EQU 0x(\w+)', Path(path).read_text(), re.M)}


def zx0(data, tag='blob'):
    """ZX0 v2 forward compression of bytes."""
    tmp = BUILD / 'zx'; tmp.mkdir(parents=True, exist_ok=True)
    key = sha256(data).hexdigest()[:20]
    src = tmp / (key + '.bin'); dst = tmp / (key + '.zx0')
    if not dst.exists():
        src.write_bytes(data)
        run(ZX0, '-f', src, dst, stdout=subprocess.DEVNULL)
        src.unlink()
    return dst.read_bytes()


def cpm_disk(files):
    """NCR F3 CP/M layout: 3 reserved tracks, 2 KiB blocks, 128 directory entries."""
    logical = bytearray(327680); logical[12288:16384] = b'\xe5' * 4096
    block = 2; entry = 0; where = {}
    for name, data in files.items():
        stem, ext = name.split('.'); assert len(stem) <= 8 and len(ext) <= 3 and data
        where[name] = block
        for offset in range(0, len(data), 32768):
            part = data[offset:offset + 32768]; records = math.ceil(len(part) / 128); blocks = math.ceil(len(part) / 2048)
            assert block + blocks <= 154 and entry < 128, 'disk full'
            row = bytearray(32); row[1:12] = (stem.ljust(8) + ext.ljust(3)).encode('ascii')
            row[12] = offset // 16384 + (records - 1) // 128; row[15] = (records - 1) % 128 + 1
            row[16:16 + blocks] = bytes(range(block, block + blocks))
            logical[12288 + 32 * entry:12288 + 32 * (entry + 1)] = row
            at = 12288 + block * 2048; logical[at:at + len(part)] = part
            block += blocks; entry += 1
    raw = bytearray(327680)
    for track in range(80):
        physical = (track % 40) * 2 + track // 40
        raw[physical * 4096:(physical + 1) * 4096] = logical[track * 4096:(track + 1) * 4096]
    return raw, (block - 2) * 2048


def boot_disk(files, command, label='ZUGZWANG'):
    """Bootable A: disk using the local NCR CP/M system tracks; `command` runs at boot."""
    raw, used = cpm_disk(files)
    system = os.environ.get('DMV_SYSTEM_IMAGE')
    if system:
        wire = Path(system).read_bytes()
        if len(wire) != 327680 or wire[0x40e] != 3:
            raise ValueError('Expected a 320 KiB NCR F3 raw system disk')
        if not (1 <= wire[0x2a07] <= 9 and wire[0x2a08:0x2a0a] == b'A:'):
            raise ValueError('System disk lacks the compatible startup command slot')
        for i in (0, 8192, 16384):
            raw[i:i + 4096] = wire[i:i + 4096]
        cmd = command.encode('ascii')
        assert len(cmd) <= 8
        raw[0x2a07:0x2a11] = bytes([len(cmd)]) + cmd + bytes(9 - len(cmd))
    imd = bytearray(b'IMD 1.18: 01/01/2000 00:00:00\r\n' + label.encode() + b' NCR F3\r\n\x1a')
    for i in range(80):
        ids = list(range(1, 9)) if i in (0, 2, 4) else [1, 5, 2, 6, 3, 7, 4, 8]
        imd.extend(bytes([5, i // 2, i % 2, 8, 2] + ids))
        for s in ids:
            j = (i * 8 + s - 1) * 512
            imd += b'\1' + raw[j:j + 512]
    return bytes(raw), bytes(imd), used


