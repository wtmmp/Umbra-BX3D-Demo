; UMBRA: ORBIT. NCR Decision Mate V, CP/M-80, Z80A at 4 MHz, one 320 KB floppy.
; Every view of the arena and every pose of the droids was rendered offline.
; At runtime the Z80 indexes tiles, lays sprites over them and runs the fight.
    include "defs.inc"
    org 100h
    jp entry
entry:
    ld sp,STACK
    ld hl,(6)
    ld de,0d000h
    or a
    sbc hl,de
    jp c,0
    mark 0d7h
    ld hl,VARS
    ld de,VARS+1
    ld bc,STACK-VARS-33
    ld (hl),0
    ldir
    di
    call getview
    ld hl,0
    ld (mtime),hl
    ld a,0c3h
    ld (sound),a           ; enable the single note sender after boot
restart:
    call newgame
    mark 0dbh
loop:
    mark 0d9h
    call clock
    call input
    ld a,(paused)
    or a
    jr nz,.pause
    prof 10
    call world
    call GAME+33           ; the player's feet: jumping, falling, landing
    prof 11
    call camera
    call scene
    prof 12
    call present
    call STARS+3
    call GAME+3
    prof 0
    jr .hold
.pause:
    ld b,142               ; ~2048 cycles per music tick, still poll the keyboard
    djnz $
    ld a,1
    call charge
.hold:
    call sound
    mark 0d8h
    jr loop

; ---------------------------------------------------------------- start-up
ready:
    fifo
    ret
    include "media.asm"
dzx0:
    ld bc,0ffffh
    push bc
    inc bc
    ld a,80h
.literals:
    call .elias
    ldir
    add a,a
    jr c,.new
    call .elias
.copy:
    ex (sp),hl
    push hl
    add hl,de
    ldir
    pop hl
    ex (sp),hl
    add a,a
    jr c,.new
    push af
    ld a,(.period)
    dec a
    jr nz,.keep
    push hl
    push de
    call pump
.music:
    call unpackbeat
    pop de
    pop hl
    ld bc,0
    ld a,12
.keep:
    ld (.period),a
    pop af
    jr .literals
.period: db 12
.new:
    pop bc
    ld c,0feh
    call .loop
    inc c
    ret z
    ld b,c
    ld c,(hl)
    inc hl
    rr b
    rr c
    push bc
    ld bc,1
    call nc,.back
    inc bc
    jr .copy
.elias:
    inc c
.loop:
    add a,a
    jr nz,.skip
    ld a,(hl)
    inc hl
    rla
.skip:
    ret c
.back:
    add a,a
    rl c
    rl b
    jr .loop

; ---------------------------------------------------------------- time, keys, sound
; The game runs with interrupts disabled. Do not depend on a live
; external counter. Account for measured Z80 work in 2048-cycle units.
; Music takes short samples throughout an update. Physics takes one
; 16-bit difference, clamped to protect the collision step.
clock:
    ld hl,(mtime)
    ld de,(past)
    ld (past),hl
    or a
    sbc hl,de
    ld a,h
    or a
    ld a,200
    jr nz,.set
    ld a,l
    cp 8
    jr nc,$+4
    ld a,8
    cp 200                 ; never let one slow frame teleport anybody
    jr c,$+4
    ld a,200
.set:
    ld (dt),a
    ; 4 ms and 16 ms steps, carrying the remainders
    ld hl,left8
    ld c,a
    and 7
    add a,(hl)
    ld b,0
    cp 8
    jr c,$+5
    sub 8
    inc b
    ld (hl),a
    ld a,c
    rrca
    rrca
    rrca
    and 31
    add a,b
    ld (dt8),a
    ld hl,left32
    add a,(hl)
    ld c,a
    and 3
    ld (hl),a
    ld a,c
    rrca
    rrca
    and 63
    ld (dt32),a
    ret
left8: db 0
left32: db 0
dt32: db 0
past: dw 0
mtime: dw 0
dt: db 0
dt8: db 0
input:
    in a,(41h)
    and 1
    ret z
    in a,(40h)
    or 20h
    ld hl,keys
    ld b,(keysend-keys)/3
.find:
    cp (hl)
    inc hl
    jr z,.go
    inc hl
    inc hl
    djnz .find
    ret
.go:
    ld e,(hl)
    inc hl
    ld d,(hl)
    push de
    ret
keys:
    db 'w'
    dw moves.n
    db 'e'
    dw moves.ne
    db 'd'
    dw moves.e
    db 'c'
    dw moves.se
    db 'x'
    dw moves.s
    db 'z'
    dw moves.sw
    db 'a'
    dw moves.w
    db 'q'
    dw moves.nw
    db 's'
    dw moves.stop
    db ' '
    dw moves.fire
    db 'j'
    dw moves.left
    db 'l'
    dw moves.right
    db 'v'
    dw moves.pilot
    db 'p'
    dw moves.pause
    db 'm'
    dw moves.mute
    db 'u'
    dw moves.orbitl
    db 'o'
    dw moves.orbitr
    db 'k'
    dw moves.jump
keysend:
moves:
.n: ld a,0
    jr .go
.ne: ld a,1
    jr .go
.e: ld a,2
    jr .go
.se: ld a,3
    jr .go
.s: ld a,4
    jr .go
.sw: ld a,5
    jr .go
.w: ld a,6
    jr .go
.nw: ld a,7
    jr .go
.stop: ld a,255
.go:
    ld (walk),a
    jr .human
.fire:
    ld a,1
    ld (trigger),a
.human:
    xor a
    ld (demo),a
    ld (paused),a
    ld (spin),a
    ret
.jump:
    ld a,1
    ld (JUMPREQ),a
    jr .human
.orbitl:
    ld a,255
    jr $+4
.orbitr:
    ld a,1
    ld (turn),a
    call .human
    ld a,23
    ld (spin),a
    ret
.left:
    ld a,255
    jr .turn
.right:
    ld a,1
.turn:
    ld (turn),a
    jr .human
.pilot:
    ld a,1
    ld (demo),a
    ret
.pause:
    ld a,(paused)
    xor 1
    ld (paused),a
    ret
.mute:
    ld a,(mute)
    xor 1
    ld (mute),a
    ret
walk: db 255
trigger: db 0
turn: db 0
spin: db 0               ; views still to go in a full orbit
demo: db 1
paused: db 0
mute: db 0
; Never interleave effects with a multibyte keyboard sound command.
tone: ret
sound: ret                 ; patched to JP after getview
    dw PONDEX
; Add A ticks. Preserve all registers except AF, including across
; video and disk service points. Wrap of the 16-bit counter is intended.
charge:
    push hl
    ld hl,mtime
    add a,(hl)
    ld (hl),a
    jr nc,.done
    inc hl
    inc (hl)
.done:
    pop hl
    ret
    include "fight.asm"
    include "math.asm"

GAME:
    module rules
    include "game.asm"
    endmodule
STARS:
    module sky
    include "stars.asm"
    endmodule
SIGHT:
    module ray
    include "sight.asm"
    endmodule
HIDDEN:
    module testpixel
    include "sight2.asm"
    endmodule
COMMON:
    module comp
    include "common.asm"
    endmodule
DRAWALL equ comp.drawall
SWING equ comp.swing
UNBEAM equ comp.unbeam
VIEWRES:
    module stage
    include "viewres.asm"
    endmodule
VFILL equ stage.vfill
VSTAMP equ stage.vstamp
VPAINT equ stage.vpaint
VCOLUMN equ stage.column
VPEEK equ stage.peek
SPRRES:
    module cel
    include "sprres.asm"
    endmodule
WIRE equ 0d000h
PONDGO:
    call lake.step
    ret
PONDEX equ lake.music
PONDNV equ lake.newview
PONDSC equ lake.script
    module lake
    include "pond.asm"
    endmodule
    align 256
REVERSE:
    incbin "build/reverse.bin"
BOOK:
    incbin "build/book.bin"
MAP:
    incbin "build/map.bin"
DIR:
    include "build/sprites.inc"
    module mesh
    include "markers.asm"
    endmodule
    module stage
; A solid layer restores both halves together with no mask reads.
fullpair:
    ld de,(right)
    dup 8
    ld a,(bc)
    ld (hl),a
    inc l
    ld a,(de)
    ld (hl),a
    inc l
    inc b
    inc d
    edup
    pop de
    pop bc
    pop hl
    ret
    endmodule
; The projection cache lives in the alignment gap before the square tables.
basebeat:
    ld a,(demo)
    add a,a
    add a,8
    ld b,a
    ld a,(walk)
    inc a
    ld a,b
    jp z,charge
    add a,3
    jp charge
endcore:
    assert previous+124<=squares
    assert endcore<=MASKS
    assert zi-camkey==11
    disp WIRE
    module mesh
    include "wire.asm"
    endmodule
    module stage
    include "repaint.asm"
    endmodule
; Service points in the wire sweep, DMA waits and decompressor.
linebeat:
    ld a,12
    jr beat
seektime:
    ld a,9
    jr beat
xfertime:
    ld a,4
    jr beat
unpackbeat:
    ld a,5
    jr beat
paintbeat:
    ld a,9
beat:
    call charge
    jp sound
; Each dirty cell is one 16 x 8 word tile. RW and RH are nonzero.
cellbeat:
    ld a,(RW)
    ld b,a
    ld a,(RH)
    ld c,a
    xor a
.row:
    add a,c
    djnz .row
    jp charge
wireend:
    ent
    assert wireend<=0d800h
    disp 0fb00h
    module lake
    include "build/lastwaves.inc"
    endmodule
REVBITS:
    incbin "build/revbits.bin"
    ent
