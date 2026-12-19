 ; The two full-byte dictionaries survive rotations. The four pairs
; of half-byte dictionaries share space with the camera's X/Y tables.
ROT     equ 0c200h
REV     equ REVERSE
BOTH    equ 0c600h
MRIGHT  equ 0cd00h
prepare:
    xor a
    ld (last+1),a
    ld (last+3),a
    ld (last+5),a
    ld (last+7),a
    ld hl,BOOK
    ld de,ROT
    ld b,high (ROT+512)
    call fixed
    ld hl,REV
    ld de,BOTH
    ld b,high MRIGHT
fixed:
    ld c,0
.one:
    ld a,(hl)
    dup 4
    rlca
    edup
    or 0fh
    ld (de),a
    ld a,(hl)
    dup 4
    rlca
    edup
    or 0f0h
    ld (bc),a
    inc d
    inc h
    inc b
    ld a,(hl)
    dup 4
    rlca
    edup
    and 240
    ld (de),a
    ld a,(hl)
    dup 4
    rlca
    edup
    and 15
    ld (bc),a
    dec d
    dec h
    dec b
    inc l
    inc c
    inc e
    ld a,l
    cp FIXED
    jr c,.one
    ret

last: ds 8
overlay:
    ; Select one permutation per pose and fill only its suffix.
    ld a,(OMIR)
    ld b,a
    ld a,(OTAB)
    rrca
    add a,b
    ld hl,planes
    ld e,a
    ld d,0
    add hl,de
    ld a,(hl)
    ld ixh,a
    cp high BOTH
    ld a,high (ROT+512)
    jr c,$+4
    ld a,high MRIGHT
    ld (rhs+1),a
    ld (plane.other+1),a
    ld a,(OLEN)
    or a
    ld hl,(OPTR)
    jr z,.ready
    ld b,a
    push hl
    ld hl,last
    add hl,de
    add hl,de
    pop de
    ld a,(hl)
    ld (hl),e
    inc hl
    cp e
    jr nz,.replace
    ld a,(hl)
    cp d
    jr nz,.replace
    ld l,b
    ld h,0
    add hl,hl
    add hl,de
    jr .ready
.replace:
    ld (hl),d
    ex de,hl
    ld a,ixh
    ld d,a
    ld a,(OMIR)
    or a
    ld a,18h              ; JR over reversal
    jr z,$+4
    ld a,30h              ; JR NC after SCF (fall through)
    ld (plane.reverse),a
    ld a,(OTAB)
    or a
    ld a,18h
    jr z,$+4
    ld a,30h
    ld (plane.rotate),a
    push hl
    ld hl,0f0f6h          ; OR 240 for right keep
    ld (plane.hi),hl
    ld h,15
    ld (plane.lo),hl
    pop hl
    push bc
    call plane
    pop bc
    inc d
    ld a,(plane.other+1)
    inc a
    ld (plane.other+1),a
    push hl
    ld hl,0fe6h           ; AND 15 for right ink
    ld (plane.hi),hl
    ld h,240
    ld (plane.lo),hl
    pop hl
    call plane
.ready:
    ld a,(OCOLS)
    ld (cols),a
    ld a,(OIDX)
    ld (idx),a
    ld a,(RW)
    add a,a
    add a,16
    ld (.end+1),a
.col:
    ld a,(idx)
    cp 16
    jr nc,.end
    cp 15
    jr nz,.outside
    ld a,(OTAB)
    or a
    jr z,.outside
    jr .span
.end:
    cp 0
    jr nc,.outside
.span:
    ld a,(hl)
    inc hl
    cp 255
    jp z,.next
    ld c,a
    ld a,(hl)
    inc hl
    push af
    and 127
    ld b,a
    ex de,hl
    ld l,a
    ld h,0
    add hl,de
    push hl
    ld hl,OSKIP
    ld a,c
    sub (hl)
    jr nc,.top
    ld l,a
    add a,b
    jr nc,.gone
    jr z,.gone
    ld b,a
    ld a,l
    neg
    ld l,a
    ld h,0
    add hl,de
    ex de,hl
    xor a
.top:
    ld c,a
    ld a,(OROWS)
    sub c
    jr c,.gone
    jr z,.gone
    cp b
    jr c,$+3
    ld a,b
    ld ixl,a
    ld a,(OLIN)
    add a,c
    add a,a
    ld c,a
    ld (pairs),de
    ld a,(idx)
    ld b,a
    ld a,(OTAB)
    or a
    jr nz,.split
    ld a,ixh
    call direct
    jr .gone
.split:
    ld a,b
    cp 15
    jr z,.rightonly
    push bc
    ld a,ixh
    call direct
    pop bc
.rightonly:
    inc b
    ld a,(.end+1)
    cp b
    jr z,.gone
    call halfspan
.gone:
    pop hl
    pop af
    rlca
    jp nc,.span
    jr .next
.outside:
    ld d,0
.over:
    ld a,(hl)
    inc hl
    cp 255
    jr z,.next
    ld a,(hl)
    inc hl
    ld e,a
    res 7,e
    add hl,de
    rlca
    jr nc,.over
.next:
    ld a,(OMIR)
    or a
    ld a,(idx)
    jr z,.right
    dec a
    dec a
.right:
    inc a
    ld (idx),a
    ld a,(cols)
    dec a
    ld (cols),a
    jp nz,.col
    ret
cols: db 0
idx: db 0
pairs: dw 0

; Both halves now take exactly the same inner loop as aligned rows.
    macro row reg
    ld l,reg
    ld a,(de)
    and (hl)
    inc h
    or (hl)
    dec h
    ld (de),a
    inc e
    inc e
    endm
halfspan:
rhs: ld a,0
direct:
    ld h,a
    ld a,b
    srl a
    ld d,a
    ld a,c
    adc a,0
    ld e,a
    ld a,d
    add a,BUFLO
    ld d,a
    ld (stack+1),sp
    ld sp,(pairs)
    ld a,ixl
    srl a
    jr nc,.even
    ex af,af'
    pop bc
    dec sp
    row c
    ex af,af'
    or a
    jp z,stack
.even:
    ; A counts pairs. Jump into an unrolled eight-row loop.
    ld c,a
    add a,3
    rrca
    rrca
    and 63
    ex af,af'
    ld a,c
    and 3
    jr z,.eight
    dec a
    jr z,.two
    dec a
    jr z,.four
    jr .six
.group:
    ex af,af'
.eight:
    pop bc
    row c
    row b
.six:
    pop bc
    row c
    row b
.four:
    pop bc
    row c
    row b
.two:
    pop bc
    row c
    row b
    ex af,af'
    dec a
    jr nz,.group
stack:
    ld sp,0
    ret


planes: db high BOOK,high REV,high ROT,high BOTH
plane:
    ld e,FIXED
.copy:
    ld a,(hl)
    inc hl
    scf
.reverse:
    jr .rot
    exx
    ld l,a
    ld h,high REVBITS
    ld a,(hl)
    exx
.rot:
    scf
.rotate:
    jr .put
    dup 4
    rlca
    edup
    ld c,a
.hi: or 15
    push de
.other: ld d,0
    ld (de),a
    pop de
    ld a,c
.lo: or 240
.put:
    ld (de),a
    inc e
    djnz .copy
    ret
