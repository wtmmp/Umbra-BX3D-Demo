 ; B = right tile, C = left. Pair indices address one of two 2K libraries.
    ; Each scanline has its own 256-byte page. A byte of the map is
    ; already a low address, independent of which line we need.
library: db 0
select:
    ld d,a
    cp 20
    ld a,high TILES
    jr c,$+4
    add a,8
    ld (library),a
    ld a,d
    ret
; A = column. Returns HL = first cell, C = first row, B = rows (0 if empty).
column:
    call select
    ; This view's headers are already in common RAM (filled once
    ; in vpaint).
    add a,a
    add a,a
    add a,low COLCACHE
    ld l,a
    ld h,high COLCACHE
    ld c,(hl)
    inc l
    ld b,(hl)
    inc l
    ld a,(hl)
    inc l
    ld h,(hl)
    ld l,a
    ret
loadcol:
    call select
    add a,a
    ld hl,VIEWPTR+6
    add a,l
    ld l,a
    jr nc,$+3
    inc h
    ld e,(hl)
    inc hl
    ld d,(hl)
    ex de,hl
    ld bc,0
    ld a,h
    or a
    jr z,.none
    ld de,MASKS
    add hl,de
    ld c,(hl)
    inc hl
    ld b,(hl)
    inc hl
.none:
    ex de,hl
    ld a,(cx)
    add a,a
    add a,a
    add a,low COLCACHE
    ld l,a
    ld h,high COLCACHE
    ld (hl),c
    inc l
    ld (hl),b
    inc l
    ld (hl),e
    inc l
    ld (hl),d
    ex de,hl
    ret
; The record pages stay fixed across every camera change.
peek:                      ; (for the laser's line of sight, game.asm) the byte at HL, in the current view
    ld a,(hl)
    ret
cx: db 0
px: db 0
cn: db 0
; Background for the whole rectangle goes into the shared buffer.
vfill:
    ld a,(RX0)
    ld (cx),a
    ld a,BUFP
    ld (px),a
    ld a,(RW)
    ld (cn),a
    ld a,(RH)
    ld e,a
    add a,a
    add a,a
    add a,a
    add a,a
    ld (.low+1),a
    jr nc,.col
    ld hl,px
    inc (hl)
.col:
    ld a,(cx)
    call column
    ld a,(library)
    add a,7
    ld (.page+1),a
    ld a,(px)
    ld d,a
.low: ld e,0
    ld (.sp+1),sp
    ex de,hl
    ld sp,hl
    ex de,hl
    ; Walk up from the bottom. BC contains the clip count and
    ; remaining rows. Each push writes an adjacent pair of tiles.
    ld a,(RY0)
    sub c
    ld e,a
    ld a,(RH)
    ld c,a
    add a,e
    jp m,.clear
    jp z,.clear
    cp b
    jr c,.within
    sub b
    jr z,.inside
    ld d,a
    ld a,c
    sub d
    jp c,.clear
    jp z,.clear
    ld c,a
    ex de,hl
    ld a,h
    ld hl,0
.tail:
    dup 8
    push hl
    edup
    dec a
    jr nz,.tail
    ex de,hl
.inside:
    ld a,b
    or a
    jr z,.clear
.within:
    ld e,a
    ld d,0
    add hl,de
    add hl,de
    cp c
    jr c,$+3
    ld a,c
    ld b,a
    ld a,c
    sub b
    ld c,a
.cell:
    dec hl
    ld a,(hl)
    ex af,af'
    dec hl
    ld a,(hl)
    exx
    ld e,a
    ex af,af'
    ld l,a
.page: ld h,0
    ld d,h
    dup 7
    ld b,(hl)
    ld a,(de)
    ld c,a
    push bc
    dec h
    dec d
    edup
    ld b,(hl)
    ld a,(de)
    ld c,a
    push bc
    exx
    djnz .cell
    ld a,c
    or a
    jr z,.sp
.clear:
    ld hl,0
.blank:
    dup 8
    push hl
    edup
    dec c
    jr nz,.blank
.sp: ld sp,0
    ld hl,cx
    inc (hl)
    inc hl
    inc (hl)
    inc hl
    dec (hl)
    jp nz,.col
    ret

; Terrain and towers nearer than the actor are put back on top of it,
; cut along their baked silhouettes.
vstamp:
    ld a,(AZ)
    sub 112
    ret c
    ld ixh,a
    ld a,(SC0)
    ld (cx),a
.col:
    ld hl,SC1
    ld a,(cx)
    cp (hl)
    ret nc
    call column
    ld a,b
    or a
    jr z,.next
    push hl
    pop iy                 ; IY = first cell
    ld a,c
    ld (.first+1),a
    ld l,b
    ld h,0
    add hl,hl
    ld c,iyl
    ld b,iyh
    add hl,bc
    ld a,(SR0)
    ld b,a
    ld a,(cx)
    ld c,a
    call jumpin
    ld a,(RX0)
    ld d,a
    ld a,(cx)
    sub d
    add a,BUFP
    ld (.buff+1),a
    ld a,(SR0)
    add a,a
    add a,a
    ld c,a
    ld a,(SR1)
    add a,a
    add a,a
    ld e,a
; Sorted near first inside a row. Both halves have 9-bit stencil
; indices, with their high bits in the low bits of the row byte.
.run:
    ld a,(hl)
    cp e
    jr nc,.next
    ld d,a
    inc hl
    ld b,(hl)
    inc hl
    cp c
    jr c,.pass
    ld a,b
    and 127
    cp ixh
    call c,.hide
.pass:
    bit 7,b
    jr nz,.run
    inc hl
    inc hl
    jr .run
.next:
    ld hl,cx
    inc (hl)
    jr .col
.hide:
    push hl
    push bc
    push de
    ld a,d
    rrca
    rrca
    and 63
    ld e,a
    ld a,d
    and 3
    bit 7,b
    jr nz,.opaque
    ld c,(hl)
    inc hl
    ld b,(hl)
    push bc
    jr .both
.opaque:
    ld a,4
.both:
    ld (.tag+1),a
    ld d,e
    ld a,d
.first:
    sub 0
    ld l,a
    ld h,0
    add hl,hl
    ld c,iyl
    ld b,iyh
    add hl,bc
    ld c,(hl)
    inc hl
    ld b,(hl)
    ld a,(library)
    ld h,a
    ld l,b
    ld (right),hl
    ld b,a
.buff: ld h,0
    ld a,(RY0)
    ld l,a
    ld a,d
    sub l
    add a,a
    add a,a
    add a,a
    add a,a
    ld l,a                 ; HL = buffer, BC = left tile
.tag: ld a,0
    cp 4
    jp z,stage.fullpair
    pop de                 ; E, D = mask numbers
    push af
    rra
    rra
    push de
    push hl
    ld a,e
    call .side
    pop hl
    pop de
    pop af
    inc l
    ld bc,(right)
    rra
    ld a,d
    call .side
    pop de
    pop bc
    pop hl
    ret
.side:
    ld e,a
    ld d,0
    jr nc,.small
    inc d
    jr .addr
.small:
    or a
    ret z
    dec a
    jr z,.solid
.addr:
    ex de,hl
    add hl,hl
    add hl,hl
    add hl,hl
    ld a,h
    add a,high MASKS
    ld h,a
    ld (.back+1),sp
    ld sp,hl
    ex de,hl
    dup 4
    pop de
    ld a,(bc)
    xor (hl)
    and e
    xor (hl)
    ld (hl),a
    inc b
    inc l
    inc l
    ld a,(bc)
    xor (hl)
    and d
    xor (hl)
    ld (hl),a
    inc b
    inc l
    inc l
    edup
.back: ld sp,0
    ret
.solid:
    dup 8
    ld a,(bc)
    ld (hl),a
    inc b
    inc l
    inc l
    edup
    ret
right: dw 0


; Each band skips directly to the first possible intersecting layer.
; The last page of the stencil buffer is workspace. Build it only
; when a different view has finished arriving, once per disk read.
index:
    ld de,09200h
.column:
    ld a,e
    ld (cx),a
    push de
    call loadcol
    pop de
    ld a,b
    or a
    jr z,.empty
    add a,a
    ld c,a
    ld b,0
    add hl,bc
    ld c,l
    ld b,32
.scan:
    ld a,(hl)
    cp b
    jr nc,.put
    inc hl
    bit 7,(hl)
    inc hl
    jr nz,.scan
    inc hl
    inc hl
    jr .scan
.put:
    ld a,l
    sub c
    ld (de),a
    ld a,e
    add a,40
    ld e,a
    ld a,b
    add a,32
    ld b,a
    cp 224
    jr c,.scan
    ld a,e
    sub 240
    ld e,a
.empty:
    inc e
    ld a,e
    cp 40
    jr c,.column
    ret
; B first row, C column, HL first layer. Preserve DE.
jumpin:
    ld a,b
    and 56
    ret z
    ld b,a
    add a,a
    add a,a
    add a,b
    sub 40
    add a,c
    ld c,a
    ld b,092h
    ld a,(bc)
    add a,l
    ld l,a
    ret nc
    inc h
    ret
