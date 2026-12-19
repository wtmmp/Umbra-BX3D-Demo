; All eight object records fit on one page. Keep the low address and
; the depth together. Insert from the near end, preserving equal-depth
; order without dereferencing objects inside the insertion loop.
sort:
    assert low OBJ == 0 && O_SIZE*NOBJ == 256
    ld hl,ORDER
    ld de,OBJ
.next:
    ld a,(de)
    or a
    jr z,.skip
    ld a,e
    add a,O_Z
    ld e,a
    ld a,(de)
    ld b,a
    ld a,e
    and 0e0h
    ld e,a
    ld c,l
.shift:
    ld a,l
    cp low ORDER
    jr z,.here
    dec l
    ld a,(hl)
    cp b
    jr nc,.after
    inc l
    inc l
    ld (hl),a
    dec l
    dec l
    dec l
    ld a,(hl)
    inc l
    inc l
    ld (hl),a
    dec l
    dec l
    jr .shift
.after:
    inc l
.here:
    ld (hl),e
    inc l
    ld (hl),b
    ld l,c
    inc l
    inc l
.skip:
    ld a,e
    add a,O_SIZE
    ld e,a
    jr nc,.next
    ld (hl),255
    ret

; Redraw only rectangles whose sprite changed. Everything else on screen
; is already right and is left alone.
drawall:
    ld a,2
    ld (collecting),a
    call sort
    ld ix,OBJ
.next:
    call .one
    ld a,ixl
    add a,O_SIZE
    ld ixl,a
    jr nc,.next
    ret
.one:
    ld a,(ix+O_ON)
    cp (ix+O_WAS)
    jr nz,.changed
    or a
    ret z
    push ix
    pop hl
    inc hl
    ld d,h
    ld a,l
    add a,O_KEY-1
    ld e,a                 ; objects never straddle a page
    dup 10
    ld a,(de)
    cp (hl)
    jr nz,.changed
    inc l
    inc e
    edup
    ret
.changed:
    ld a,(ix+O_WAS)
    or a
    jr z,.new
    ld a,(ix+O_ON)
    or a
    jr z,.old
    ; union
    ld a,(ix+O_C0)
    cp (ix+O_P0)
    jr c,$+5
    ld a,(ix+O_P0)
    ld (RX0),a
    ld b,a
    ld a,(ix+O_C1)
    cp (ix+O_P0+1)
    jr nc,$+5
    ld a,(ix+O_P0+1)
    sub b
    ld (RW),a
    cp 7
    jr nc,.both
    ld c,a
    ld a,(ix+O_R0)
    cp (ix+O_P0+2)
    jr c,$+5
    ld a,(ix+O_P0+2)
    ld (RY0),a
    ld b,a
    ld a,(ix+O_R1)
    cp (ix+O_P0+3)
    jr nc,$+5
    ld a,(ix+O_P0+3)
    sub b
    ld (RH),a
    cp 17
    jr nc,.both
    call drect
    jr .keep
.both:
    call oldrect
.new:
    call newrect
    jr .keep
.old:
    call oldrect
.keep:
    ld a,(ix+O_ON)
    ld (ix+O_WAS),a
    push ix
    pop hl
    ld d,h
    ld a,l
    add a,O_C0
    ld c,a
    ld a,l
    add a,O_P0
    ld e,a
    push hl
    ld l,c
    dup 4
    ldi
    edup
    pop hl
    inc hl
    dup 10
    ldi
    edup
    ret
newrect:
    push ix
    pop hl
    ld de,O_C0
    jr boxrect
oldrect:
    push ix
    pop hl
    ld de,O_P0
boxrect:
    add hl,de
    ld a,(hl)
    ld (RX0),a
    inc hl
    ld b,a
    ld a,(hl)
    sub b
    ret z
    ret c
    ld (RW),a
    inc hl
    ld a,(hl)
    ld (RY0),a
    inc hl
    ld b,a
    ld a,(hl)
    sub b
    ret z
    ret c
    ld (RH),a
; Compose one rectangle away from the screen, then send it once.
drect:
    ld a,(WETPEND)
    or a
    call nz,mergewet
    ld a,(collecting)
    or a
    call nz,trimrect
    ret c
    push ix
    prof 1
    call VFILL
    call GAME+27           ; the pond's ripple goes in over the water, under the sprites
    prof 2
    ld hl,ORDER
.next:
    ld a,(hl)
    cp 255
    jr z,.send
    ld e,a
    ld d,high OBJ
    inc l
    inc l
    push hl
    push de
    pop ix
    call layer
    pop hl
    jr .next
.send:
    prof 5
    call stream
    prof 2
    pop ix
    ret
layer:
    ; Reject either side before writing any clip coordinates.
    ld hl,(RX0)
    ld a,(ix+O_C1)
    cp l
    ret c
    ret z
    ld b,a
    ld a,h
    add a,l
    ld c,(ix+O_C0)
    cp c
    ret c
    ret z
    cp b
    jr c,$+3
    ld a,b
    ld (SC1),a
    ld a,l
    cp c
    jr nc,$+3
    ld a,c
    ld (SC0),a
    ld hl,(RY0)
    ld a,(ix+O_R1)
    cp l
    ret c
    ret z
    ld b,a
    ld a,h
    add a,l
    ld c,(ix+O_R0)
    cp c
    ret c
    ret z
    cp b
    jr c,$+3
    ld a,b
    ld (SR1),a
    ld a,l
    cp c
    jr nc,$+3
    ld a,c
    ld (SR0),a
    ; Intersecting sprite starts in [-127,127] relative scanlines.
    ld a,l
    add a,a
    add a,a
    add a,a
    ld c,a
    ld a,(ix+O_Y)
    sub c
    ld c,(ix+O_H)
    ld b,0
    jp p,.below
    ld b,a
    add a,c
    ld c,a
    xor a
    sub b
    ld b,a
    xor a
.below:
    ld (OLIN),a
    ld l,a
    ld a,b
    ld (OSKIP),a
    ld a,h
    add a,a
    add a,a
    add a,a
    sub l
    cp c
    jr c,$+3
    ld a,c
    ld (OROWS),a
    or a
    ret z
    ; Relative bytes are within [-16,15]. Only the low eight bits
    ; of the pixel difference plus the 128-pixel bias are needed.
    ld a,(RX0)
    add a,a
    add a,a
    add a,a
    add a,a
    ld b,a
    ld a,(ix+O_X)
    sub b
    xor 128
    ld l,a
    and 4
    ld (OTAB),a
    ld a,l
    rrca
    rrca
    rrca
    and 31
    ld l,a
    ld a,(ix+O_MIR)
    ld (OMIR),a
    or a
    jr z,.plain
    ld a,l
    add a,(ix+O_W)
    dec a
    ld l,a
.plain:
    ld a,l
    ld (OIDX),a
    ld a,(ix+O_W)
    ld (OCOLS),a
    ld l,(ix+O_PTR)
    ld h,(ix+O_PTR+1)
    ld (OPTR),hl
    ld a,(ix+O_LEN)
    ld (OLEN),a
    ld a,(ix+O_Z)
    ld (AZ),a
    prof 3
    ld a,7
    call charge
    call cel.overlay
    prof 4
    call VSTAMP
    prof 2
    ret
; The buffer goes out column by column: even lines, then odd lines.
stream:
    call cellbeat
    ld a,(RY0)
    ld l,a
    ld h,0
    ld d,a
    ld e,0
    dup 6
    add hl,hl
    edup
    add hl,de
    ld a,(RX0)
    add a,l
    ld l,a
    jr nc,$+3
    inc h
    ex de,hl
    ld a,(RW)
    ld b,a
    ld h,BUFP
.col:
    push bc
    ld l,0
    call .half
    ld a,e
    add a,40
    ld e,a
    jr nc,$+3
    inc d
    ld l,2
    call .half
    ld a,e
    sub 39
    ld e,a
    jr nc,$+3
    dec d
    inc h
    pop bc
    djnz .col
    ret
.half:
    push hl
    fifo
    seekde
    cmd 20h
    ld a,(RH)
    inc a
    srl a
    ld ixl,a
    ld c,0a0h
    jr c,.cell
    fifo
    jp .second
.cell:
    in a,(0a0h)
    and 4
    jr z,.cell
    dup 4
    outi
    outi
    inc l
    inc l
    edup
.second:
    dup 4
    outi
    outi
    inc l
    inc l
    edup
    dec ixl
    jp nz,.cell
    pop hl
    ret

; The camera swings to another baked view. Sprites are composed into each
; strip as it passes them, so nobody disappears during the sweep.
swing:
    call sort
    ; Sprites can stand above the skyline. Their cells must be cleared too.
    ld ix,OBJ
    ld b,NOBJ
.mark:
    ld a,(ix+O_WAS)
    or a
    jr z,.clean
    ld c,(ix+O_P0)
.strip:
    ld a,c
    cp (ix+O_P0+1)
    jr nc,.clean
    inc c
    add a,a
    add a,low SPANS
    ld l,a
    ld h,high SPANS
    ld a,(ix+O_P0+2)
    cp (hl)
    jr nc,$+3
    ld (hl),a
    inc hl
    ld a,(ix+O_P0+3)
    cp (hl)
    jr c,$+3
    ld (hl),a
    jr .strip
.clean:
    ld de,O_SIZE
    add ix,de
    djnz .mark
    xor a
.col:
    ld (.c+1),a
    ld b,a
    ld a,b
    call VPAINT
    call paintbeat
    ld ix,OBJ
    ld b,NOBJ
.obj:
    ld a,(ix+O_ON)
    or a
    jr z,.skip
    ld a,(.c+1)
    inc a
    cp (ix+O_C1)
    jr nz,.skip
    push bc
    call newrect
    call drawall.keep
    pop bc
.skip:
    ld de,O_SIZE
    add ix,de
    djnz .obj
.c:
    ld a,0
    inc a
    cp 40
    jr nz,.col
    ld ix,OBJ
    ld b,NOBJ
.gone:
    ld a,(ix+O_ON)
    ld (ix+O_WAS),a
    ld de,O_SIZE
    add ix,de
    djnz .gone
    ret
; Put the scene back under a faded laser. HL points at triples in common
; RAM: column, first row, rows. 255 ends the list. A = most rectangles to
; repair now. Returns HL at the rest, Z when nothing is left.
unbeam:
    ld (.left),a
.strip:
    ld a,(hl)
    cp 255
    ret z
    ld a,(.left)
    dec a
    ld (.left),a
    ret m
    ld a,(hl)
    ld (RX0),a
    ld c,a
    inc hl
    ld d,(hl)
    inc hl
    ld e,(hl)
    inc hl
    ld a,d
    ld (RY0),a
    ld a,e
    ld (RH),a
    ld b,1
.wider:                    ; join neighbours that cover the same rows
    ld a,b
    cp 6
    jr nc,.go
    add a,c
    cp (hl)
    jr nz,.go
    push hl
    inc hl
    ld a,(hl)
    cp d
    jr nz,.no
    inc hl
    ld a,(hl)
    cp e
    jr nz,.no
    pop af
    inc hl
    inc b
    jr .wider
.no:
    pop hl
.go:
    ld a,b
    ld (RW),a
    push hl
    call drect
    pop hl
    jp .strip
.left: db 0
