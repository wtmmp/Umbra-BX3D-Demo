; The second half of the laser's line of sight, in the room the stars leave at the end of their piece.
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
; NZ when something baked stands in front of the beam at (sfrom): nearer than sdep,
; and with this pixel inside its outline.
; Leave room for two pixels of sheath. The GDC increments a linear
; word address and would wrap out-of-range X onto the opposite edge.
hidden:
    ld hl,(sfrom)
    ld a,l
    sub 2
    ld a,h
    sbc a,0
    cp 2
    jr c,.xok
    jp nz,.outside
    ld a,l
    cp 126
    jp nc,.outside
.xok:
    ld de,(sfrom+2)
    ld a,e
    sub 2
    ld a,d
    sbc a,0
    or a
    jr z,.yok
    dec a
    jp nz,.outside
    ld a,e
    cp 142
    jp nc,.outside
.yok:
    ld a,l
    srl h
    rra
    srl h
    rra
    rrca
    rrca
    and 63
    ld c,a                 ; word column
    ld a,e
    srl d
    rra
    srl d
    rra
    rrca
    and 127
    ld b,a                 ; row of 8 lines
    add a,a
    add a,a
    ld b,a
    ld a,(scol)
    cp c
    jr nz,.look
    ld a,(srow)
    cp b
    jr z,.cell
.look:
    ld a,c
    ld (scol),a
    ld a,b
    ld (srow),a
    push bc
    ld a,c
    call VCOLUMN
    ld a,b
    pop de
    or a
    jr nz,.scan
    ld hl,.empty
    jr .save
.scan:
    ld c,a
    ld b,0
    add hl,bc
    add hl,bc
    ld a,d
    rrca
    rrca
    ld b,a
    ld c,e
    call stage.jumpin
.seek:
    ld a,(hl)
    cp d
    jr nc,.save
    inc hl
    bit 7,(hl)
    inc hl
    jr nz,.seek
    inc hl
    inc hl
    jr .seek
.save:
    ld (.cell+1),hl
.cell: ld hl,0
    ld a,(srow)
    add a,4
    ld e,a
    ld a,(sdep)
    sub 112
    jr c,.clear
    ld c,a
.layer:
    ld a,(hl)
    cp e
    jr nc,.clear
    ld d,a
    inc hl
    ld a,(hl)
    and 127
    cp c
    jr nc,.clear
    bit 7,(hl)
    jr nz,.outside
    inc hl
    push hl
    ld a,(sfrom)
    bit 3,a
    jr nz,.right
    srl d
    jr .mask
.right:
    inc hl
.mask:
    and 7
    ld b,a
    srl d
    ld l,(hl)
    ld h,0
    rl h
    add hl,hl
    add hl,hl
    add hl,hl
    ld a,(sfrom+2)
    and 7
    add a,l
    ld l,a
    ld a,h
    add a,high MASKS
    ld h,a
    ld a,(hl)
    inc b
.bit:
    rrca
    djnz .bit
    pop hl
    jr c,.outside
    inc hl
    inc hl
    jr .layer
.outside:
    ld a,1
    or a
    ret
.clear:
    xor a
    ret
.empty: db 255
