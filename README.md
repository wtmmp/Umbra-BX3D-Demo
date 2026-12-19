# Umbra BX3D Demo

Orbit64Pulse is a 3D combat and graphics demo for the NCR Decision Mate V. It runs on a stock 4 MHz Z80A with 64 KiB of main memory, monochrome µPD7220 graphics with 32 KiB of display memory, and a single 320 KiB floppy.

The environment combines baked perspective views and depth layers, articulated actors, a live shallow-water ripple simulation, camera turns with a hidden-line wireframe mesh, and keyboard-controller music. The game starts in automatic demo mode with music.

## Software clock

The game advances with a bounded software clock based on estimated Z80 work, in units of around 2,048 cycles at 4 MHz. Movement, aiming, sound, water, camera sweeps and disk service no longer depend on reads from timer channel 2. Sound service yields while the keyboard controller is busy. Tempo and game speed can vary with workload and hardware wait states.

## Controls

| Key | Action |
| --- | --- |
| Q W E / A D / Z X C | Walk in eight screen directions until changed |
| S | Stop and take manual control |
| Space / K | Fire with assisted aim / jump |
| J / L | Turn one view |
| U / O | Orbit in either direction |
| V | Return to automatic play |
| P / M | Pause / mute |

## Build

Install Python 3, NumPy, Pillow, sjasmplus and the ZX0 compressor. The assembler and compressor should be on PATH, or specified through the `SJASMPLUS` and `ZX0` environment variables.

```sh
python -m pip install -r requirements.txt
python -B build64.py
```

This assembles the Z80 source and packs the supplied baked assets into `dist/ORBIT64P-DATA.IMD`, a 320 KiB game data image with empty system tracks. For a fresh art bake, install a C++ compiler (`GXX` defaults to `g++`) and run `python -B build64.py --art`. The art build takes longer and requires additional disk space.

### Bootable floppy

Provide your own compatible 327,680-byte NCR F3 CP/M system disk image in raw physical track order. It must contain the compatible startup command slot at offset `0x2a07` and the system tracks. Set `DMV_SYSTEM_IMAGE` to its local path before running `build64.py` again. For example, in PowerShell:

```powershell
$env:DMV_SYSTEM_IMAGE = 'path/to/system.img'
python -B build64.py
```

The resulting `dist/ORBIT64P.IMD` includes the supplied system tracks and starts the game automatically. System software and ROMs must be supplied separately. The game takes over system RAM and uses fixed disk addresses, so the complete image must be written with the original sector IDs and physical order. Boot drive A, leave the floppy in place, and reset to exit.

### Emulator

With the bootable image built, install MAME and supply the appropriate NCR DMV ROM set. Set `MAME` to the executable and `DMV_ROMS` to the ROM directory if needed. Launch `python -B run.py`. Slots 1, 2 and 7A are left empty; the Z80 runs at its native clock speed. Press Esc to exit the emulator.

## Timing regression tests

The emulator harness can simulate a stopped timer and busy keyboard speaker. Run these commands after building the bootable image. For the audio pitch comparison, set `DMV_ROM_ZIP` to your locally supplied NCR DMV ROM ZIP.

```sh
python -B run.py --test pulsekeys --seconds 13 --stuck --boxes --wav --keys "0.6:s,1:w,1.7:space,2.4:d,3.1:space,3.9:x,4.6:k,5.2:space,6:a,7:s,7.6:v"
python -B run.py --test pulsebusy --seconds 18 --check 3 --stuck --busy --keys "0.6:s,1:w,1.7:space,2.4:d,3.1:space,3.9:x,4.6:k,5.2:space,6:a,7:s,7.6:v,9.4:j,13:space,14.3:k,15.7:d"
python -B run.py --test pulseauto --seconds 43 --check 2 --stuck --wav --boxes
python -B release_check.py
```

These checks cover zero runtime timer reads, movement, shot recovery, camera changes and sound playback. The optional `--image` argument allows testing a local readback floppy image.

## Source layout

- `umbra.asm` and the other assembly modules implement the game, display, disk streaming, actors, camera, water and sound.
- `build64.py`, `tracks.py`, and `dmv.py` assemble and package the game.
- The Python asset tools and `world.cpp` implement offline scene generation and packing.
- `data/baked/` contains the current scene and sprite data. `data/reference/` holds shared numeric tables used by the art baker.
- `run.py`, `trace.lua`, and `verify.py` support emulator playback and display verification.

## Hardware and storage

The disk has 40 cylinders, two sides, eight sectors per track, and 512 bytes per sector. A camera view reads 10 KiB from disk into a 12,544-byte view buffer. Fixed-view gameplay and uninterrupted camera revolutions can run without post-boot disk access. The engine uses separate compressed view records, depth and silhouette masks, and a 48-position projected wire mesh.
