; One record per 15-degree interval. 15+15 visibility bytes,
; 126 signed XY displacements and one packed curvature nibble per vertex.
; The same corrections work in reverse because floor((a+b)/2)
; is symmetric. Endpoint updates are exact integer additions.
    include "build/links.inc"
pointer:
    add a,a
    ld e,a
    ld d,0
    ld hl,steps
    add hl,de
    ld e,(hl)
    inc hl
    ld d,(hl)
    ex de,hl
    ret
step:
    ld hl,ANCHOR
    ld de,SETX
    ld bc,4*NV+VB
    ldir
    ld a,(view)
    call pointer
    push hl
    ld de,ANCHOR+4*NV
    ld bc,VB
    ldir
    pop hl
    ld a,(dir)
    inc a
    ld de,044edh           ; NEG for the reverse direction
    jr z,.chosen
    ld a,(view)
    dec a
    jp p,.ok
    ld a,23
.ok:
    call pointer
    ld de,0                ; two NOPs for forward
.chosen:
    ld (.x),de
    ld (.y),de
    ld bc,VB
    add hl,bc
    ld de,SETY+4*NV
    ldir
    ld (.restore+1),sp
    ld sp,hl
    ld de,2*NV
    add hl,de
    ld (.correction+1),hl
    exx
.correction:
    ld de,0
    ld h,0fah
    exx
    ld hl,ANCHOR
    ld de,SETY
    ld iyh,NV
.word:
    pop bc
    ; DE' advances once for each pair of vertices. The high
    ; digits of Y choose a 16-entry block of each signed table.
    ld a,iyh
    rra
    exx
    ld a,(de)
    jr nc,.even
    inc de
    jr .index
.even:
    rrca
    rrca
    rrca
    rrca
.index:
    and 15
    or 128
    ld l,a
    exx
    ld a,b
    exx
    cp 80
    jr c,.first
    sub 80
    set 4,l
    cp 80
    jr c,.first
    sub 80
    res 4,l
    set 5,l
.first:
    sub 40
    exx
    ld b,a
    ld a,c
.x: nop
    nop
    ld c,a
    sra a
    exx
    add a,(hl)
    exx
    jp m,.xm
    add a,(hl)
    ld (de),a
    inc de
    inc l
    ld a,(hl)
    adc a,0
    jr .xh
.xm:
    add a,(hl)
    ld (de),a
    inc de
    inc l
    ld a,(hl)
    adc a,255
.xh:
    ld (de),a
    inc de
    dec l
    ld a,c
    rlca
    sbc a,a
    ld iyl,a
    ld a,c
    add a,(hl)
    ld (hl),a
    inc l
    ld a,iyl
    adc a,(hl)
    ld (hl),a
    inc hl
    ld a,b
.y: nop
    nop
    ld b,a
    sra a
    exx
    set 6,l
    add a,(hl)
    exx
    jp m,.ym
    add a,(hl)
    ld (de),a
    inc de
    inc l
    ld a,(hl)
    adc a,0
    jr .yh
.ym:
    add a,(hl)
    ld (de),a
    inc de
    inc l
    ld a,(hl)
    adc a,255
.yh:
    ld (de),a
    inc de
    dec l
    ld a,b
    rlca
    sbc a,a
    ld c,a
    ld a,b
    add a,(hl)
    ld (hl),a
    inc l
    ld a,c
    adc a,(hl)
    ld (hl),a
    inc hl
    dec iyh
    jp nz,.word
.restore:
    ld sp,0
    ret

