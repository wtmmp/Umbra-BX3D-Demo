; ---------------------------------------------------------------- arithmetic
; DE = D*E from quarter squares.
mul8:
    ld a,d
    sub e
    jr nc,$+4
    neg
    ld c,a
    ld b,high squares
    ld h,b
    ld a,d
    add a,e
    ld l,a
    jr nc,$+3
    inc h
    ld a,(bc)
    ld e,a
    ld a,(hl)
    sub e
    ld e,a
    inc h
    inc h
    inc b
    inc b
    ld a,(bc)
    ld d,a
    ld a,(hl)
    sbc a,d
    ld d,a
    ret
; HL = HL * A / 256. HL signed, A magnitude, B bit 7 its sign.
mulf:
    ld c,a
    ld a,h
    or l
    ret z
    ld a,h
    xor b
    push af
    bit 7,h
    jr z,.plus
    xor a
    sub l
    ld l,a
    sbc a,a
    sub h
    ld h,a
.plus:
    ld a,h
    ld (.h+1),a
    ld a,c
    ld (.m+1),a
    ld d,l
    ld e,c
    call mul8
    ld a,d
    ld (.l+1),a
.h: ld d,0
    inc d
    dec d
    jr z,.byte
.m: ld e,0
    call mul8
.l: ld a,0
    add a,e
    ld l,a
    ld a,d
    adc a,0
    ld h,a
    jr .sign
.byte:
    ld l,a
    ld h,d
.sign:
    pop af
    ret p
negate:
    xor a
    sub l
    ld l,a
    sbc a,a
    sub h
    ld h,a
    ret
; DE = sine of angle A times distance C (units), signed.
sine:
    ld l,a
    ld h,high sines
    push af
    ld d,(hl)
    ld e,c
    call mul8
    pop af
    ld l,d
    ld h,0
    rla
    call c,negate
    ex de,hl
    ret
; World point px, pz at height ph -> sx, sy, depth index zi.
; One world unit is 1/204.8 m. The same camera rendered the baked views.
project:
    ld ix,coef
    call .axis             ; side
    push hl
    call .axis             ; depth
    ld de,K1
    add hl,de
    push hl
    ld hl,(ph)
    ld a,SINPAGE
    ld b,80h
    call product
    pop de
    add hl,de
    dup 3                  ; depth/32
    add hl,hl
    edup
    ld a,h
    sub ZBASE
    ld (zi),a
    call .axis             ; down the screen
    ld de,K2
    add hl,de
    push hl
    ld hl,(ph)
    ld a,COSPAGE
    ld b,0
    call product
    pop de
    add hl,de
    ld de,vrecip
    call .scale
    ex de,hl
    ld hl,268
    or a
    sbc hl,de
    ld (sy),hl
    pop hl
    ld de,recip
    call .scale
    ld de,320
    add hl,de
    ld (sx),hl
    ret
.scale:
    ld a,(zi)
    push hl
    ld l,a
    ld h,0
    add hl,de
    ld a,(hl)
    pop hl
    ld b,0
    call mulf
    ld de,4
    add hl,de
    dup 3
    sra h
    rr l
    edup
    ret
.axis:
    ld hl,(px)
    ld a,(ix+0)
    ld b,(ix+1)
    call product
    push hl
    ld hl,(pz)
    ld a,(ix+2)
    ld b,(ix+3)
    call product
    pop de
    add hl,de
    ld de,4
    add ix,de
    ret
 ; Camera products use the same exact 8.8 constants as the full bake.
product:
    bit 0,b
    jr z,.small
    bit 7,b
    ret z
    jp negate
.small:
    or a
    jp nz,mulf
    ld hl,0
    ret
camkey: db 0
px: dw 0
pz: dw 0
ph: dw 0
sx: dw 0
sy: dw 0
zi: db 0
coef: ds 12
; HL = x, DE = z. A = map byte.
ground:
    ; Extract the 128x128 map coordinates. BC must survive this call.
    push bc
    add hl,hl
    add hl,hl
    ld a,h
    add a,64
    and 127
    srl a
    ld b,a
    ld a,0
    rla
    ld c,a
    ex de,hl
    add hl,hl
    add hl,hl
    ld a,h
    add a,64
    and 127
    bit 0,a
    jr z,.even
    inc c
    inc c
.even:
    and 126
    ld l,a
    ld h,high MAP
    ld e,(hl)
    inc l
    ld d,(hl)
    ld hl,MAP+128
    add hl,de
    ld a,b
    sub (hl)
    jr c,.wall
    ld e,a
    ld d,0
    inc hl
    ld a,b
    cp (hl)
    jr nc,.wall
    ld a,(hl)
    sub b
    inc hl
    add hl,de
    ld b,a
    ld a,(hl)
    cp 150
    jr c,.end
    cp 200
    jr nc,.end
    sub 150
    add a,a
    add a,a
    add a,b
    add a,c
    ld e,a
    add hl,de
    ld a,(hl)
.end:
    pop bc
    ret
.wall:
    ld a,254
    pop bc
    ret
; DE = dx, HL = dz. A = bearing, C = distance in 1/6.4 m.
bearing:
    xor a
    bit 7,h
    jr z,.z
    call negate
    ld a,1
.z: ld (.sz+1),a
    call .byte
    ld c,a
    ex de,hl
    xor a
    bit 7,h
    jr z,.x
    call negate
    ld a,1
.x: ld (.sx+1),a
    call .byte
    ld b,a                 ; B = |dx|, C = |dz|
    ld h,high logs
    cp c
    jr c,.steep
    ld l,a
    ld a,(hl)
    ld l,c
    sub (hl)
    ld l,a
    ld h,high arcs
    ld a,64
    sub (hl)
    ld e,a
    ld a,c
    srl a
    add a,b
    jr .fold
.steep:
    ld l,c
    ld a,(hl)
    ld l,b
    sub (hl)
    ld l,a
    ld h,high arcs
    ld e,(hl)
    ld a,b
    srl a
    add a,c
.fold:
    jr nc,$+4
    ld a,255
    ld c,a
    ld a,e
.sz:
    ld b,0
    dec b
    jr nz,.up
    neg
    add a,128
.up:
.sx:
    ld b,0
    dec b
    ret nz
    neg
    ret
.byte:
    add hl,hl
    add hl,hl
    add hl,hl
    ld a,h
    ret
random:
    ld hl,(seed)
    ld a,h
    rra
    ld a,l
    rra
    xor h
    ld h,a
    ld a,l
    rra
    ld a,h
    rra
    xor l
    ld l,a
    xor h
    ld h,a
    ld (seed),hl
    ret
seed: dw 0ace1h
 ; Between camera sweeps, reuse the span list as a coverage record.
; Every composition already includes all intersecting actors and water.
; For each column remember a continuous interval sent this update.
; Claims expire before the next additive stroke or any subsequent tick.
collecting: db 0
beginpaint:
    ld (.restore+1),sp
    ld sp,SPANS+80
    ld hl,0
    ld b,5
.loop:
    dup 8
    push hl
    edup
    djnz .loop
.restore:
    ld sp,0
    ld a,1
    ld (collecting),a
    ret
trimrect:
    dec a
    call nz,beginpaint
    ld hl,(RX0)           ; H = width, L = column
    ld b,h
    ld a,l
    add a,a
    add a,low SPANS
    ld l,a
    ld h,high SPANS
    ld de,00ffh           ; D,E = intersection of earlier intervals
    push hl
    ld a,b
    ld c,a
.test:
    ld a,(hl)
    cp d
    jr c,$+3
    ld d,a
    inc l
    ld a,(hl)
    cp e
    jr nc,$+3
    ld e,a
    inc l
    djnz .test
    pop hl
    ld b,c
    ld a,(RY0)
    ld c,a
    ld a,(RH)
    add a,c
    push de
    ld e,a
.save:
    ld (hl),c
    inc l
    ld (hl),e
    inc l
    djnz .save
    pop de
    ld b,a                ; B = end, C = start
    ld a,d
    cp e
    ret nc                ; no common coverage
    ld a,c
    cp d
    jr c,.above
    cp e
    ret nc
    ld a,e
    cp b
    jr nc,.done
    ld (RY0),a
    ld a,b
    sub e
    ld (RH),a
    ret
.above:
    ld a,d
    cp b
    ret nc
    ld a,b
    dec a
    cp e
    ret nc
    ld a,d
    sub c
    ld (RH),a
    ret
.done:
    scf
    ret

    include "build/tables.inc"
