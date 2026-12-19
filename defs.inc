; Orbit64Crown. CP/M chainloads the game, which takes over all RAM with DI.
    macro cmd n
    ld a,n
    out (0a1h),a
    endm
    macro par n
    ld a,n
    out (0a0h),a
    endm
    macro mark n
    ld a,n
    out (0f0h),a
    endm
    macro prof n           ; phase marks, only in profiling builds
    ifdef PROFILE
    push af
    ld a,n
    out (0f1h),a
    pop af
    endif
    endm
    macro pprof n          ; the same, for the pond's own parts (make.py --pondprof)
    ifdef PONDPROF
    push af
    ld a,n
    out (0f1h),a
    pop af
    endif
    endm
    macro fifo             ; wait until all 16 GDC FIFO slots are free
    in a,(0a0h)
    and 4
    jr z,$-4
    endm
    macro seekde
    ld a,49h
    out (0a1h),a
    ld a,e
    out (0a0h),a
    ld a,d
    out (0a0h),a
    endm
    include "build/book.inc"
    include "build/wire.inc"
    include "build/pondsize.inc"
    include "build/layout.inc"
TILES equ MASKS+2100h
VIEWPTR equ MASKS+0c00h
VARS    equ 0b800h
RSTRIP  equ VARS+300h
WETDIRTY equ RSTRIP+32
WETPEND equ WETDIRTY+28
COLCACHE equ RSTRIP+64
STRIPS  equ VARS+200h
BUFP    equ 0bch
BUFLO   equ BUFP-8
STACK   equ 0cff0h
; The wire pass temporarily owns the compose and wave workspaces.
LBUF    equ 0bc00h
SETX    equ 0c400h
SETY    equ 0c620h
CUR     equ 0c840h
YTAB    equ 0cb00h
SCRATCH equ 0cd00h
PVIEW   equ 0cb00h
WETSPLIT equ PVIEW+1
POKES   equ PVIEW+4
RBOX    equ POKES+6
LSTRIPS equ RBOX+7
RB      equ LSTRIPS+28
    assert RB+392<=SCRATCH
JUMP    equ GAME+36
JUMPREQ equ GAME+38
LIFT    equ GAME+39
SHLIFT  equ GAME+41
PILOT   equ GAME
; shared variables
RX0     equ VARS+0         ; rectangle: word column, width, tile row, height
RW      equ VARS+1
RY0     equ VARS+2
RH      equ VARS+3
SC0     equ VARS+4         ; occluder stamp area in absolute cells
SC1     equ VARS+5
SR0     equ VARS+6
SR1     equ VARS+7
AZ      equ VARS+8         ; actor depth, quarter metres
OPTR    equ VARS+9         ; overlay: frame address
OLEN    equ VARS+11        ; number of local dictionary pairs
OIDX    equ VARS+12        ; first destination byte, 0 = left guard
OTAB    equ VARS+13        ; 4 when shifted half a byte
OLIN    equ VARS+14        ; first buffer line
OSKIP   equ VARS+15        ; frame rows clipped off the top
OROWS   equ VARS+16
OMIR    equ VARS+17
; VARS+18 is unused.
VSLOT   equ VARS+19        ; zero, the only resident slot
OCOLS   equ VARS+20        ; bytes per row in the frame
SPANS   equ VARS+32        ; per column: first drawn row, end row
ORDER   equ VARS+112
NOBJ    equ 8
OBJ     equ VARS+256
O_ON    equ 0
O_BANK  equ 1
O_PTR   equ 2
O_LEN   equ 4
O_MIR   equ 5
O_X     equ 6
O_Y     equ 8
O_Z     equ 10
O_H     equ 11
O_W     equ 12
O_C0    equ 13
O_C1    equ 14
O_R0    equ 15
O_R1    equ 16
O_WAS   equ 17
O_P0    equ 18             ; previous box
O_KEY   equ 22             ; reserved, ptr, table size, mirror, x, y, depth as last drawn
O_SIZE  equ 32

