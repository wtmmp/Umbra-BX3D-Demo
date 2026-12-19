; Line of sight through the active view.
SV      equ VARS+130       ; working memory, in what the drawing code leaves of its page
sfrom   equ SV             ; the point the walk has reached
sto     equ SV+4
sdep    equ SV+8
sdd     equ SV+9
sdx     equ SV+11
sdy     equ SV+13
smaj    equ SV+15
smin    equ SV+17
serr    equ SV+19
sderr   equ SV+21
sleft   equ SV+23
svis    equ SV+25
sseen   equ SV+26
snp     equ SV+27
scol    equ SV+28
srow    equ SV+29
sp0     equ SV+30
sp1     equ SV+34
spieces equ SV+38
; The laser's line of sight. The beam runs from one point on the screen to another
; and is some depth away at each end; the bake knows, cell by cell, what stands in
; front of that depth and with what outline. The beam is walked two pixels at a
; time and kept only where nothing baked is in front of it: pillars, the hut's
; walls and the beams over its windows, rocks, the brow of a hill.
PIECES  equ 7
sight:
    ld hl,from
    ld de,sfrom
    ld bc,8
    ldir
    ld a,(dfrom)
    ld (sdep),a
    ld b,a
    ld a,(dto)
    sub b
    ; Patch the signed increments once per shot, including the original
    ; byte wrap of double the absolute difference.
    ld c,34h              ; INC (HL)
    bit 7,a
    jr z,.positive
    inc c                  ; DEC (HL)
    neg
.positive:
    add a,a
    ld (.dd+1),a
    ld a,c
    ld (.adjust),a
    ; which way it runs, and how far
    ld hl,(sto)
    ld de,(sfrom)
    or a
    sbc hl,de
    ld a,23h              ; INC HL
    bit 7,h
    jr z,$+4
    ld a,2bh              ; DEC HL
    ld (.xs),a
    ld (.xs+1),a
    call .abs
    ld (sdx),hl
    ex de,hl
    ld hl,(sto+2)
    ld bc,(sfrom+2)
    or a
    sbc hl,bc
    ld a,23h              ; INC HL
    bit 7,h
    jr z,$+4
    ld a,2bh              ; DEC HL
    ld (.ys),a
    ld (.ys+1),a
    call .abs
    ld (sdy),hl
    or a
    sbc hl,de              ; carry: more across than down
    ld hl,(sdx)
    ld de,(sdy)
    jr c,.flat
    ex de,hl
    ld a,1
    jr .known
.flat:
    xor a
.known:
    or a
    ld a,18h              ; JR .down
    jr nz,$+4
    ld a,38h              ; JR C after OR A
    ld (.steep),a
    ld (.major+1),hl
    ld (.major2+1),hl
    ld (.minor+1),de
    ld (smaj),hl
    ld (smin),de
    srl h
    rr l                   ; steps of two pixels
    ld a,h
    or l
    ret z
    ld (sleft),hl
    ld hl,0
    ld (serr),hl
    ld (sderr),hl
    xor a
    ld (snp),a
    ld (svis),a
    ld (sseen),a
    ld a,255
    ld (scol),a
    ld (srow),a
    call HIDDEN
    jr nz,.sample
    ld hl,sseen
    set 0,(hl)
    jr .sample
.step:
    call HIDDEN
.sample:            ; Z: this point of the beam shows
    ld a,0
    jr nz,$+3
    inc a
    ld hl,svis
    cp (hl)
    jr z,.same
    ld (hl),a
    or a
    jr z,.ends
    ld hl,(sfrom)          ; a stretch that shows begins here
    ld (sp0),hl
    ld hl,(sfrom+2)
    ld (sp0+2),hl
    jr .same
.ends:
    call .piece
.same:
    ld a,(svis)
    or a
    jr z,.dark
    ld hl,(sfrom)
    ld (sp1),hl
    ld hl,(sfrom+2)
    ld (sp1+2),hl
    ld hl,sseen            ; bit 0: the muzzle shows; bit 1: so does where it lands (so far)
    set 1,(hl)
    jr .moved
.dark:
    ld hl,sseen
    res 1,(hl)
.moved:
    ; two pixels on along the longer way, the other way and the depth keeping pace
    or a
.steep: jr .down
    call .xstep
    call .lean
    call c,.ystep
    jr .deep
.down:
    call .ystep
    call .lean
    call c,.xstep
.deep:
    ld hl,(sderr)
.dd: ld de,0
    add hl,de
.major: ld de,0
.more:
    or a
    sbc hl,de
    jr c,.kept
    exx
    ld hl,sdep
.adjust: inc (hl)
    exx
    jr .more
.kept:
    add hl,de
    ld (sderr),hl
    ld hl,(sleft)
    dec hl
    ld (sleft),hl
    ld a,h
    or l
    jp nz,.step
    ld a,(svis)
    or a
    call nz,.piece
    ; hand the pieces to the beam
    ld a,(snp)
    ld (npiece),a
    ld a,(sseen)
    ld (seen),a
    ld hl,spieces
    ld de,piece
    ld bc,8*PIECES
    ldir
    ret
.xstep:
    ld hl,(sfrom)
.xs:
    inc hl
    inc hl
    ld (sfrom),hl
    ret
.ystep:
    ld hl,(sfrom+2)
.ys:
    inc hl
    inc hl
    ld (sfrom+2),hl
    ret
.lean:                     ; carry when the shorter way is due a step too
    ld hl,(serr)
.minor: ld de,0
    add hl,de
.major2: ld de,0
    or a
    sbc hl,de
    jr nc,.due
    add hl,de
    ld (serr),hl
    or a
    ret
.due:
    ld (serr),hl
    scf
    ret
.abs:
    bit 7,h
    ret z
    xor a
    sub l
    ld l,a
    sbc a,a
    sub h
    ld h,a
    ret
.piece:                    ; the stretch from sp0 to sp1, left end first
    ld a,(snp)
    cp PIECES
    ret nc
    inc a
    ld (snp),a
    dec a
    add a,a
    add a,a
    add a,a
    ld e,a
    ld d,0
    ld hl,spieces
    add hl,de
    ex de,hl
    ld hl,(sp0)
    ld bc,(sp1)
    or a
    sbc hl,bc
    ld hl,sp0
    jr c,.order
    jr z,.order
    ld hl,sp1
    ld bc,4
    ldir
    ld hl,sp0
    ld bc,4
    ldir
    ret
.order:
    ld bc,8
    ldir
    ret
