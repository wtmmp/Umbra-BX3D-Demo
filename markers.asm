; ---------------------------------------------------------------- the droids
; on, from x, from y, to x, to y, height
A_SIZE  equ 10
act: ds A_SIZE*3
avis: dw 0
pose:
    ; The live renderer clears LIFT when it finishes the sprites.
    ; Restore the full jump or stair height only for the hero.
    ld hl,(JUMP)
    ld (LIFT),hl
    ld ix,hero
    ld iy,act
    ld b,3
.one:
    push bc
    ld a,(ix+E_ON)
    ld (iy+0),a
    or a
    jr z,.next
    push iy
    call where3
    ; Wire markers have their own ten-byte records. They are not
    ; indexed by sprite slot, so project them directly.
    add hl,hl
    add hl,hl
    ld (ph),hl
    push ix
    call project
    pop ix
    pop iy
    ld hl,(sx)
    ld (iy+5),l
    ld (iy+6),h
    ld hl,(sy)
    ld (iy+7),l
    ld (iy+8),h
    ld a,(zi)
    ld e,a
    ld d,0
    ld hl,vrecip
    add hl,de
    ld a,(hl)
    srl a
    srl a
    ld (iy+9),a
.next:
    ld hl,0
    ld (LIFT),hl
    ld de,E_SIZE
    add ix,de
    ld de,A_SIZE
    add iy,de
    pop bc
    djnz .one
    ret
arrive:
    ld iy,act
    ld b,3
.one:
    ld a,(iy+5)
    ld (iy+1),a
    ld a,(iy+6)
    ld (iy+2),a
    ld a,(iy+7)
    ld (iy+3),a
    ld a,(iy+8)
    ld (iy+4),a
    ld de,A_SIZE
    add iy,de
    djnz .one
    ret
; Put the droids' outlines after the mesh vertices.
place:
    ld hl,0
    ld (avis),hl
    ld iy,act
    ld ix,VA
    call .where
    jr c,.foe1
    ld a,c                 ; the player: a diamond
    srl a
    srl a
    ld b,a
    ld (ix+0),l
    ld (ix+1),h
    ld (ix+2),e
    ld (ix+3),d
    ld (ix+8),l
    ld (ix+9),h
    ld a,l
    sub b
    ld (ix+4),a
    ld a,h
    sbc a,0
    ld (ix+5),a
    ld a,l
    add a,b
    ld (ix+12),a
    ld a,h
    adc a,0
    ld (ix+13),a
    ex de,hl               ; HL = y
    ld b,0
    or a
    sbc hl,bc
    ld (ix+10),l
    ld (ix+11),h
    srl c
    add hl,bc
    ld (ix+6),l
    ld (ix+7),h
    ld (ix+14),l
    ld (ix+15),h
    ld a,0fh
    ld (avis),a
.foe1:
    ld de,A_SIZE
    add iy,de
    ld de,16
    add ix,de
    call .where
    jr c,.foe2
    call .cone
    ld hl,avis
    ld a,(hl)
    or 70h
    ld (hl),a
.foe2:
    ld de,A_SIZE
    add iy,de
    ld de,12
    add ix,de
    call .where
    ret c
    call .cone
    ld a,7
    ld (avis+1),a
    ret
.cone:                     ; a droid: base left, base right, head
    ld a,c
    srl a
    srl a
    ld b,a
    ld a,l
    sub b
    ld (ix+0),a
    ld a,h
    sbc a,0
    ld (ix+1),a
    ld a,l
    add a,b
    ld (ix+4),a
    ld a,h
    adc a,0
    ld (ix+5),a
    ld (ix+2),e
    ld (ix+3),d
    ld (ix+6),e
    ld (ix+7),d
    ld (ix+8),l
    ld (ix+9),h
    ld a,e
    sub c
    ld (ix+10),a
    ld a,d
    sbc a,0
    ld (ix+11),a
    ret
; HL = x, DE = y, C = height. Carry when the droid is absent or leaves the screen.
.where:
    ld a,(iy+0)
    or a
    scf
    ret z
    ld l,(iy+5)
    ld h,(iy+6)
    ld e,(iy+1)
    ld d,(iy+2)
    or a
    sbc hl,de
    call .part
    add hl,de
    push hl
    ld l,(iy+7)
    ld h,(iy+8)
    ld e,(iy+3)
    ld d,(iy+4)
    or a
    sbc hl,de
    call .part
    add hl,de
    ex de,hl
    pop hl
    ld c,(iy+9)
    push hl
    ld a,h
    cp 3
    jr nc,.out
    ld bc,-24
    add hl,bc
    jr nc,.out
    ld bc,-592
    add hl,bc
    jr c,.out
    ld a,d
    cp 2
    jr nc,.out
    ld h,d
    ld l,e
    ld bc,-396
    add hl,bc
    jr c,.out
    ld a,(iy+9)
    add a,4
    ld c,a
    ld b,0
    ld h,d
    ld l,e
    or a
    sbc hl,bc
    jr c,.out
    pop hl
    ld c,(iy+9)
    or a
    ret
.out:
    pop hl
    scf
    ret
.part:                     ; HL = HL * step / 4
    ld a,(tsub)
    or a
    jr nz,.one
    ld hl,0
    ret
.one:
    dec a
    jr nz,.two
    sra h
    rr l
    sra h
    rr l
    ret
.two:
    dec a
    jr nz,.three
    sra h
    rr l
    ret
.three:
    push de
    ld d,h
    ld e,l
    sra d
    rr e
    sra d
    rr e
    or a
    sbc hl,de
    pop de
    ret

; Row addresses, 40 words per line.
rows:
    ld hl,YTAB
    ld de,0
    ld bc,400
.row:
    ld (hl),e
    inc hl
    ld (hl),d
    inc hl
    ld a,e
    add a,40
    ld e,a
    jr nc,$+3
    inc d
    dec bc
    ld a,b
    or c
    jr nz,.row
    ret
    include "motor.inc"
