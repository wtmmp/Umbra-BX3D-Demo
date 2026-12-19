; The camera turn. While the view swings, the mesa is a wire mesh: the paving
; grid over the hills, the rim, the dais and the towers. Its vertices were
; projected offline for 48 angles. The Z80 only averages neighbouring sets and
; hands line parameters to the GDC, which draws and erases every line itself.
; Anchor and all motion records are resident in upper RAM.
ANCHOR equ 0d800h
E_ON    equ 0
E_SIZE  equ 16
NSLOT   equ NL+10
INK     equ 23h
RUB     equ 22h
VA      equ CUR+4*NV       ; ten more vertices: the three droids
VIS     equ CUR+4*NV+40
    assert LBUF+16*NSLOT<=SETX          ; the line records, the two vertex sets and the set being drawn
    assert 4*NV+VB<=SETY-SETX           ; each keep to their own part of the borrowed buffer
    assert SETY+4*NV+VB<=CUR
    assert VIS+VB+2<=YTAB
orbit:
    xor a
    ld (shake),a
    fifo
    cmd 70h
    par 0
    par 0
    mark 0ddh
    call vertices
    call rows
    call pose
    fifo                   ; one command clears all 16K words
    cmd 49h
    par 0
    par 0
    par 0
    cmd 4ah
    par 255
    par 255
    fifo
    cmd 4ch
    par 2
    par 255
    par 63
    cmd 20h
    par 0
    par 0
    fifo
    cmd 4ch
    par 0
    par 0
    par 0
    cmd 78h
    par 255
    par 255
    ld hl,LBUF             ; no line is on the screen yet
    ld de,16
    ld b,NSLOT
.none:
    ld (hl),0
    add hl,de
    djnz .none
.view:                     ; a baked set at one of the 24 view angles
    call arrive
    xor a
    ld (tsub),a
    ld hl,ANCHOR
    call whole
    call frame
    call next
    or a
    jr z,.done
    ld (dir),a
    ld hl,view
    add a,(hl)
    cp 24
    jr nz,$+3
    xor a
    cp 255
    jr nz,$+4
    ld a,23
    ld (hl),a
    call setview
    call pose
    call step
    ld a,1
    ld (tsub),a
    ld hl,SETX
    ld de,SETY
    call between
    call frame
    ld a,2
    ld (tsub),a
    ld hl,SETY
    call whole
    call frame
    ld a,3
    ld (tsub),a
    ld hl,SETY
    ld de,ANCHOR
    call between
    call frame
    jp .view
.done:
    fifo
    cmd 4ah
    par 255
    par 255
    cmd 4ch
    par 0
    par 0
    par 0
    ld hl,SPANS            ; the baked view repaints every column, top to bottom
    ld b,40
.span:
    ld (hl),0
    inc hl
    ld (hl),50
    inc hl
    djnz .span
    ld hl,OBJ+O_WAS
    ld de,O_SIZE
    ld b,NOBJ
.box:
    ld (hl),0
    add hl,de
    djnz .box
    jp clock
dir:  db 0
tsub: db 0
visp: dw 0
; Which way next? A = +1 or -1 views, 0 to stop here.
next:
    ld a,(turn)
    or a
    jr z,.held
    ld b,a
    xor a
    ld (turn),a
    sub b
    ret
.held:
    ld a,(spin)
    or a
    jr z,.pilot
    dec a
    ld (spin),a
    ld a,(dir)
    ret
.pilot:
    xor a
    ret
    include "motion.asm"
; The set as baked.
whole:
    ld de,CUR
    ld bc,4*NV
    assert (4*NV)%18 == 0
.copy:                     ; each LDI saves five clocks over the repeating LDIR
    dup 18
    ldi
    edup
    jp pe,.copy
    ld de,VIS
    ld bc,VB
    ldir
    ret
 ; Exact unsigned 16-bit averages, including transitions across a
; page boundary. One of the neighbours is consumed via POP.
between:
    ld (.back+1),sp
    ld sp,hl
    ex de,hl
    ld de,CUR
    ld ixl,2*NV/7
.word:
    dup 7
    pop bc
    ld a,(hl)
    add a,c
    ld c,a
    inc l
    ld a,(hl)
    adc a,b
    rra
    rr c
    ld b,a
    ld a,c
    ld (de),a
    inc e
    ld a,b
    ld (de),a
    inc de
    inc hl
    edup
    dec ixl
    jp nz,.word
    ex de,hl
    ld hl,0
    add hl,sp
.back: ld sp,0
    ld bc,VIS              ; a line shows when both sets show it
    ld ixl,VB
.bits:
    ld a,(de)
    and (hl)
    ld (bc),a
    inc bc
    inc hl
    inc de
    dec ixl
    jr nz,.bits
    ret
; ---------------------------------------------------------------- one frame
frame:
    call place
    ld hl,(avis)
    ld (VIS+VB),hl
    ld hl,VIS
    ld (visp),hl
    exx
    ld hl,LBUF
    ld c,0a0h
    exx
    call wlines
    mark 0dch
    call pump
    call input
    jp sound
wbyte:
    ld hl,(visp)
    ld a,(hl)
    inc hl
    ld (visp),hl
    ld (oneline.vis+1),a
    ret
; HL and DE = two vertices. HL' = this line's record of what it last drew:
; a flag, then the GDC parameters, so erasing is a replay in "reset" mode.
oneline:
    exx
    ld a,(hl)
    or a
    jr z,.clean
.w1:
    in a,(0a0h)
    and 4
    jr z,.w1
    ld a,RUB
    out (0a1h),a
    ld a,49h
    out (0a1h),a
    inc l
    outi
    outi
    outi
    ld a,4ch
    out (0a1h),a
    dup 9
    outi
    edup
    ld a,6ch
    out (0a1h),a
    ld a,l
    and 0f0h
    ld l,a
.clean:
.vis:
    ld a,0
    rrca
    ld (.vis+1),a
    jr c,.show
    ld (hl),0
    ld de,16
    add hl,de
    exx
    jp wlines.drawn
.show:
    ld (.slot+1),hl
    ld de,16
    add hl,de
    exx
    ; Aligned four-byte vertices never cross a page. Only advance the low bytes.
    assert (CUR & 3) == 0
    ld a,(de)              ; left to right
    sub (hl)
    ld c,a
    inc l
    inc e
    ld a,(de)
    sbc a,(hl)
    ld b,a
    inc l
    inc e
    or a                   ; test the high byte after advancing both pointers
    jp p,.fwd
    xor a
    sub c
    ld c,a
    sbc a,a
    sub b
    ld b,a
    ex de,hl
.fwd:                      ; BC = dx
    ld a,(de)
    sub (hl)
    ld ixl,a               ; keep the low-byte borrow for SBC below
    inc l
    inc e
    ld a,(de)
    sbc a,(hl)
    ld d,a
    ld e,ixl
    ld (.dy+1),de          ; SP is the edge list during this batch
    ld a,(hl)
    dec l
    ld ixh,a
    ld a,(hl)
    dec l
    ld d,(hl)
    dec l
    ld e,(hl)              ; DE = x
    add a,a
    ld l,a
    ld a,ixh
    adc a,a
    add a,high YTAB
    ld h,a
    ld a,(hl)
    inc l
    ld h,(hl)
    ld l,a
    ld a,e
    srl d
    rra
    srl d
    rra
    rrca
    rrca
    and 63
    add a,l
    ld l,a
    jr nc,$+3
    inc h                  ; HL = word address
    ld a,e
    rlca
    rlca
    rlca
    rlca
    and 0f0h
    ld ixl,a
.slot:
    ld de,0
    ld a,1
    ld (de),a
    inc e
.w2:
    in a,(0a0h)
    and 4
    jr z,.w2
    ld a,INK
    out (0a1h),a
    ld a,49h
    out (0a1h),a
    ld a,l
    ld (de),a
    inc e
    out (0a0h),a
    ld a,h
    ld (de),a
    inc e
    out (0a0h),a
    ld a,ixl
    ld (de),a
    inc e
    out (0a0h),a
    ld a,4ch
    out (0a1h),a
.dy: ld hl,0
    bit 7,h
    jr z,.down
    xor a
    sub l
    ld l,a
    sbc a,a
    sub h
    ld h,a
    or a
    sbc hl,bc
    add hl,bc
    ld a,10
    jr c,.flat
    ld a,11
    jr .steep
.down:
    or a
    sbc hl,bc
    add hl,bc
    ld a,9
    jr c,.flat
    ld a,8
.steep:                    ; the long axis is y
    ld (.long+1),hl
    ld h,b
    ld l,c
.long: ld bc,0
.flat:                     ; HL = short side, BC = long side, A = octant
    ld (de),a
    inc e
    out (0a0h),a
    ld a,c
    ld (de),a
    inc e
    out (0a0h),a
    ld a,b
    or 40h
    ld (de),a
    inc e
    out (0a0h),a
    add hl,hl
    ld (.twice+1),hl
    or a
    sbc hl,bc
    ld a,l
    ld (de),a
    inc e
    out (0a0h),a
    ld a,h
    and 3fh
    ld (de),a
    inc e
    out (0a0h),a
    sbc hl,bc
    ld a,l
    ld (de),a
    inc e
    out (0a0h),a
    ld a,h
    and 3fh
    ld (de),a
    inc e
    out (0a0h),a
.twice: ld hl,0
    ld a,l
    ld (de),a
    inc e
    out (0a0h),a
    ld a,h
    and 3fh
    ld (de),a
    out (0a0h),a
    ld a,6ch
    out (0a1h),a
    jp wlines.drawn
; Vertex indices are a quarter of the byte address.
wlines:
    ld hl,STRIPS
    ld (.addr+1),hl
    ld (.restore+1),sp
    ld iyh,NL/8
.group:
    ld a,iyh
    and 1
    call z,linebeat
    call pump
    call wbyte
    ld iyl,8
    jr .edge
.next:
    dec iyh
    jr nz,.group
    call linebeat
    call pump
    call wbyte
    ld iyl,NL & 7
    jr .edge
.actor:
    call wbyte
    ld iyl,7
    jr .edge
.last:
    call wbyte
    ld iyl,3
.edge:
    ; One stack switch per batch. No PUSH, CALL or interrupt
    ; while the immutable edge pointers are being consumed.
.addr:
    ld sp,0
.read:
    pop hl
    pop de
    jp oneline
.drawn:
    dec iyl
    jr nz,.read
    ld (.addr+1),sp
.restore:
    ld sp,0
    ld a,iyh
    or a
    jr nz,.next
    ld hl,(.addr+1)
    ld de,STRIPS+4*NL
    or a
    sbc hl,de
    jr z,.actor
    ld a,l
    cp 28
    jr z,.last
    ret
endrun:
vertices:
    ; Beam repair and view-column headers are dead until the repaint.
    ; Expand the compact edge indices once for all 97 frames.
    assert 4*NSLOT<=LBUF-STRIPS
    ld hl,links
    ld de,STRIPS
    ld b,2*NSLOT
.next:
    ld a,(hl)
    inc hl
    push hl
    ld l,a
    ld h,0
    add hl,hl
    add hl,hl
    ld a,l
    add a,low CUR
    ld (de),a
    inc de
    ld a,h
    adc a,high CUR
    ld (de),a
    inc de
    pop hl
    djnz .next
    ret
links:
    incbin "build/edges.bin"
actors:
    db NV,NV+1,NV+1,NV+2,NV+2,NV+3,NV+3,NV,NV+4,NV+5,NV+5,NV+6,NV+6,NV+4
    db NV+7,NV+8,NV+8,NV+9,NV+9,NV+7

