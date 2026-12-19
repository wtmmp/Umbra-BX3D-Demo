; A = column. Stream the complete new column straight from the library.
; Rows that were lit in the last view and are empty now are cleared.
vpaint:
    ld (cx),a
    ld a,(cx)
    call loadcol
    push hl
    ld a,(cx)
    add a,a
    ld hl,SPANS
    add a,l
    ld l,a
    ld d,(hl)              ; old first
    inc hl
    ld e,(hl)              ; old end
    ld a,b
    or a
    jr nz,.some
    ld c,d
    ld a,d
    cp e
    jr c,.some
    pop hl
    ret
.some:
    ld a,c
    add a,b
    ld (hl),a              ; new end
    dec hl
    ld (hl),c
    ld h,a                 ; new end
    cp e
    jr nc,$+3
    ld a,e
    sub h
    ld (tail),a
    ld a,c
    cp d
    jr c,$+3
    ld a,d
    ld l,a                 ; first row to touch
    ld a,c
    sub l
    ld (lead),a
    ld a,b
    ld (body),a
    or a
    jr nz,.keep
    ld a,(cx)              ; an empty column leaves an empty span
    add a,a
    ld de,SPANS
    add a,e
    ld e,a
    ld a,50
    ld (de),a
    inc de
    xor a
    ld (de),a
.keep:
    ; word address = row*320 + column
    ld a,l
    ld h,a
    ld l,0                 ; row*256
    ld e,a
    ld d,0
    ex de,hl
    dup 6
    add hl,hl
    edup
    add hl,de              ; row*64 + row*256
    ld a,(cx)
    add a,l
    ld l,a
    jr nc,$+3
    inc h
    ex de,hl
    pop hl
    push de
    push hl
    call .half
    pop hl
    pop de
    ld a,e
    add a,40
    ld e,a
    jr nc,$+3
    inc d
    ; the odd lines: the same cells, one row further into each tile
    ; The odd scanlines start one page after the even ones.
    ld a,(library)
    inc a
    ld (library),a
    jr .half
.half:
    fifo
    seekde
    cmd 20h
    ld a,(lead)
    call .black
    ld a,(body)
    or a
    jp z,.after
    inc a
    srl a                  ; two cells per turn
    ld ixl,a
    ld (.sp+1),sp
    ld sp,hl
    jp c,.pair             ; carry clear means an odd count
    in a,(0a0h)
    and 4
    jr z,$-4
    jp .second
.pair:
    in a,(0a0h)
    and 4
    jr z,.pair
    pop bc
    ld l,c
    ld e,b
    ld a,(library)
    ld h,a
    ld d,a
    dup 3
    ld a,(hl)
    out (0a0h),a
    ld a,(de)
    out (0a0h),a
    inc h
    inc h
    inc d
    inc d
    edup
    ld a,(hl)
    out (0a0h),a
    ld a,(de)
    out (0a0h),a
.second:
    pop bc
    ld l,c
    ld e,b
    ld a,(library)
    ld h,a
    ld d,a
    dup 3
    ld a,(hl)
    out (0a0h),a
    ld a,(de)
    out (0a0h),a
    inc h
    inc h
    inc d
    inc d
    edup
    ld a,(hl)
    out (0a0h),a
    ld a,(de)
    out (0a0h),a
    dec ixl
    jp nz,.pair
.sp:
    ld sp,0
.after:
    ld a,(tail)
.black:
    or a
    ret z
    ld b,a
.dark:
    fifo
    xor a
    dup 8
    out (0a0h),a
    edup
    djnz .dark
    ret
lead: db 0
body: db 0
tail: db 0
