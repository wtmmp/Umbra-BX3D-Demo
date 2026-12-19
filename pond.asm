; A local, moving shallow-water patch. Two signed 16 x 16 time slices
; cover the water around contact. Only the 14 x 14 interior is integrated.
; The outside cells are guards. Samples are fixed to screen coordinates
; within a camera view. Rebase both slices when the walker leaves the centre.
E_X     equ 1
E_Z     equ 3
E_T     equ 8
E_SIZE  equ 16
PERIOD  equ 184           ; timer ticks per finite-difference step

step:
    call music
    ld a,(force)
    ld (prior),a
    xor a
    ld (PVIEW+1),a
    ld (redo),a
    ld (force),a
    ld a,(POKES)
    or a
    call nz,contact
    ld a,(live)
    or a
    jr z,.out
    ld hl,(rclock)
    ld de,-PERIOD
    add hl,de
    jr nc,.early
    ld a,h
    or a
    jr nz,.late
    ld a,l
    cp 20
    jr c,.time
.late:
    ld hl,0
.time:
    ld (rclock),hl
    ld hl,live
    dec (hl)
    jr nz,.run
    call wipe
    jr .out
.run:
    call solve
.early:
    ld a,(force)
    or a
    jr z,.check
    call disturb
    ; Write every displacement into the field. Publish a new contact,
    ; a turn, a splash or a rebase immediately. Closely spaced samples
    ; on the same heading share the next integration and display pass.
    ld a,(walk)
    ld hl,direction
    cp (hl)
    ld (hl),a
    jr nz,.render
    ld a,(prior)
    or a
    jr z,.render
.check:
    ld a,(redo)
    or a
    jr z,.out
.render:
    call shade
    call paint
    ld a,1
    ld (redo),a
    call join
    ld a,(PVIEW+1)
    or a
    jr z,.out
    ld hl,retired
    ld de,LSTRIPS+12
    ld bc,13
    ldir
.out:
    ld a,(redo)
    ret

; h[t+1] = damp(2h[t] + 0.4 Laplacian(h[t]) - h[t-1]).
; A five-point signed sum stays within +/-125. Limit the output before
; returning it to the field. The first and last rows and columns stay zero.
solve:
    ; SP reads a pair from the left neighbour. DE reads the right
    ; column and HL slides over the three values in the centre.
    ; The other register bank retains the output and both lookups.
    ld (.back+1),sp
    ld a,(front)
    ld h,a
    ld l,1
    ld sp,hl
    ld d,a
    ld e,33
    ld l,16
    exx
    xor 1
    ld (front),a
    ld h,a
    ld l,17
    ld b,high mean5
    ld d,high decay
.col:
    exx
    ld ixl,7
.pair:
    pop bc
    dup 2,k
      ld a,(de)
      inc e
      if k == 0
        add a,c
      else
        add a,b
      endif
      add a,(hl)
      inc l
      add a,(hl)
      inc l
      add a,(hl)
      dec l
      exx
      ld c,a
      ld a,(bc)
      sub (hl)
      ld e,a
      ld a,(de)
      ld (hl),a
      inc l
      exx
    edup
    dec ixl
    jr nz,.pair
    pop bc                ; skip guard cells
    inc e
    inc e
    inc l
    inc l
    exx
    ; Soft outer row and column, to avoid a rectangular reflected front.
    ld a,l
    sub 14
    cp 32
    jr c,.edge
    cp 224
    jr nc,.edge
    ld l,a
    sra (hl)
    ld a,l
    add a,13
    ld l,a
    sra (hl)
    inc l
    jr .tail
.edge:
    ld l,a
    dup 14
      sra (hl)
      inc l
    edup
.tail:
    inc l
    inc l
    ld a,l
    cp 241
    jp nz,.col
.back: ld sp,0
    ld a,1
    ld (redo),a
    ret

; A field shift uses one 256-byte temporary page. Leave a zero border,
; including at the corners where the two axes move together.
scroll:
    ld a,(offx)
    add a,a
    add a,a
    add a,a
    add a,a
    add a,a
    ld b,a
    ld a,(offy)
    add a,b
    ld (.delta+1),a
    ld a,(offx)
    add a,a
    ld c,0
    jp p,.east
    neg
    ld c,a
.east:
    ld b,a
    ld a,14
    sub b
    ld (.cols+1),a
    ld a,c
    rlca
    rlca
    rlca
    rlca
    add a,17
    ld c,a
    ld a,(offy)
    or a
    jp p,.south
    neg
    ld b,a
    add a,c
    ld c,a
    ld a,b
.south:
    ld b,a
    ld a,14
    sub b
    ld (.rows+1),a
    ld a,c
    ld (.start+1),a
    ld a,high field0
    call .one
    ld a,high field1
.one:
    ld (.page+1),a
    ld (.rest+1),sp
    ld sp,nodes+256
    ld hl,0
    ld b,16
.clearpage:
    dup 8
    push hl
    edup
    djnz .clearpage
.rest: ld sp,0
.page: ld h,0
    ld d,high nodes
.start: ld e,0
.cols: ld a,0
.loop:
    ex af,af'
    ld a,e
.delta: add a,0
    ld l,a
    ld a,e
    add a,16
.rows: ld bc,0
    ldir
    ld e,a
    ex af,af'
    dec a
    jr nz,.loop
    ld d,h
    ld e,0
    ld hl,nodes
    ld bc,256
    ldir
    ret

; Write new pressure immediately, even on a frame between simulation ticks.
; World motion drives the contact, so merely swivelling a gun produces no waves.
contact:
    xor a
    ld (POKES),a
    ld hl,(POKES+1)
    ld de,(POKES+3)
    ld (nx),hl
    ld (ny),de
    ld a,(PVIEW)
    cp 3
    jr z,.hero
    ld a,(live)
    cp 5
    jr c,.hero
    ld a,(owner)
    cp 3
    ret z
.hero:
    call wet
    ret z
    ld hl,(nx)
    dup 3
    srl h
    rr l
    edup
    ld a,l
    sub 3
    ld (newx),a
    ld hl,(ny)
    res 0,l
    ld de,-14
    add hl,de
    ld (newy),hl
    ld a,(live)
    or a
    jr z,.fresh
    ld a,(newx)
    ld hl,xb
    sub (hl)
    ld (offx),a
    add a,3
    cp 7
    jr nc,.far
    ld hl,(newy)
    ld de,(yb)
    or a
    sbc hl,de
    sra h
    rr l
    ld a,l
    ld (offy),a
    add a,6
    cp 13
    jr nc,.far
    ; Use a little slack so a short foot movement does not force a copy.
    ld a,(offx)
    add a,1
    cp 3
    jr nc,.move
    ld a,(offy)
    add a,2
    cp 5
    jr c,.poke
.move:
    ld a,1
    ld (redo),a
    call scroll
    jr .place
.far:
    ; A distant player gets immediate priority. Keep the four old
    ; repair columns separately, so the space between is never blitted.
    ld a,(PVIEW)
    cp 3
    ret nz
    call wipe
    ld hl,LSTRIPS
    ld de,retired
    ld bc,13
    ldir
    ld a,1
    ld (PVIEW+1),a
.fresh:
    ld a,1
    ld (redo),a
    ld a,high field0
    ld (front),a
    ld hl,field0
    ld de,field0+1
    ld bc,511
    ld (hl),0
    ldir
    ld hl,0
    ld (rclock),hl
.place:
    ld a,(newx)
    ld (xb),a
    ld hl,(newy)
    ld (yb),hl
.poke:
    ld a,(PVIEW)
    ld (owner),a
    ld a,(POKES+5)
    cp 100
    jr c,.stride
    ld a,2
    ld (POKES),a
    ld (redo),a
    ld a,24
    ld (force),a
    ld a,15
    ld (live),a
    ret
.stride:
    srl a
    srl a
    add a,5
    cp 19
    jr c,$+4
    ld a,18
    ld (force),a
    ld a,10
    ld (live),a
    ret

disturb:
    ld a,(xb)
    add a,a
    add a,a
    add a,a
    ld b,a
    ld a,(nx)
    sub b
    add a,2
    and 0fch
    add a,a
    add a,a
    ld b,a
    ld a,(yb)
    ld c,a
    ld a,(ny)
    sub c
    inc a
    srl a
    add a,b
    ld l,a
    ld a,(front)
    ld h,a
    ld a,(force)
    push hl
    pop ix
    cp 24
    jr c,.walk
    ld (ix),-24
    dup 2,k
      ld (ix+1-2*k),-19
      ld (ix+16-32*k),-19
      ld (ix+2-4*k),-4
      ld (ix+32-64*k),-4
      ld (ix+15-30*k),-12
      ld (ix+17-34*k),-12
      ld (ix+3-6*k),10
      ld (ix+48-96*k),10
      ld (ix+31-62*k),6
      ld (ix+33-66*k),6
      ld (ix+18-36*k),6
      ld (ix+14-28*k),6
      ld (ix+30-60*k),9
      ld (ix+34-68*k),9
    edup
    ret
.walk:
    neg
    ld (hl),a
    sra a
    ld (ix-1),a
    ld (ix+1),a
    ld (ix-16),a
    ld (ix+16),a
    sra a
    ld (ix+15),a
    ld (ix+17),a
    ld (ix-15),a
    ld (ix-17),a
    neg
    ld (ix+2),a
    ld (ix-2),a
    ld (ix+32),a
    ld (ix-32),a
    ret

; A specular crest is bright where the surface rises, dark where it recedes.
; Mix the screen vertical slope into that velocity for directional light.
; One vertical pair per nibble, low on even columns and high on odd.
shade:
    ld a,(front)
    ld h,a
    xor 1
    ld d,a
    ld l,0
    ld e,l
    ld ix,nodes
    ld b,high light0
.col:
    ld a,(de)
    neg
    add a,(hl)
    add a,(hl)
    inc l
    sub (hl)
    inc e
    ld c,a
    ld a,(bc)
    ex af,af'
    ld iyh,7
.pair:
    dup 2,k
      ld a,(de)
      neg
      add a,(hl)
      add a,(hl)
      inc l
      sub (hl)
      inc e
      ld c,a
      ld a,(bc)
      add a,a
      add a,a
      ld c,a
      ex af,af'
      or c
      ld (ix+k),a
      ld a,c
      rrca
      rrca
      ex af,af'
    edup
    inc ixl
    inc ixl
    dec iyh
    jr nz,.pair
    inc e
    inc l
    ld a,l
    ld ixl,a
    ld a,b
    xor (high light0) ^ (high light1)
    ld b,a
    ld a,l
    cp 240
    jp nz,.col
    ret

; Rasterise the corner slopes. Each lookup supplies one half of a byte.
; Only visible water receives ink, down to the individual shoreline pixel.
paint:
    ld hl,RBOX
    ld de,old
    ld bc,6
    ldir
    ld hl,RBOX
    ld (hl),1
    ld a,(xb)
    inc hl
    ld (hl),a
    inc hl
    ld (hl),RBW
    ld de,(yb)
    ld (RBOX+3),de
    ld hl,RBOX+5
    ld (hl),RBH
    inc hl
    ld (hl),RBH*2

    call window
    ld hl,shape+RBH-1
    ld (.mask+1),hl
    ld hl,RB+RBH*2
    ld (.stack+1),hl
    ld (.restore+1),sp
    ld ix,nodes+13
    ld a,RBW
.col:
    ex af,af'
.stack: ld sp,0
    exx
.mask: ld hl,0
    exx
    ld e,14
.row:
    ld a,(ix+16)
    ld d,a
    or (ix+0)
    ld l,a
    ld a,d
    or (ix+32)
    ld c,a
    or l
    jr nz,.ink
    exx
    ld de,00ffh
    push de
    push de
    dec hl
    dec hl
    exx
    jr .nextrow
.ink:
    ld h,high ink01
    ld b,high ink11
    dup 2
      ld a,(bc)
      or (hl)
      exx
      and (hl)
      ld d,a
      exx
      inc h
      inc b
      ld a,(bc)
      or (hl)
      exx
      and (hl)
      cpl
      ld e,a
      push de
      dec hl
      exx
      inc h
      inc b
    edup
.nextrow:
    dec ixl
    dec e
    jp nz,.row
    ld a,ixl
    add a,46
    ld ixl,a
    ld hl,(.stack+1)
    ld de,RBH*2
    add hl,de
    ld (.stack+1),hl
    ld hl,(.mask+1)
    ld de,RBH
    add hl,de
    ld (.mask+1),hl
    ex af,af'
    dec a
    jp nz,.col
.restore: ld sp,0
    ret

wipe:
    ld a,(RBOX)
    or a
    ret z
    ld hl,RBOX+1
    ld de,dbox
    ld bc,5
    ldir
    xor a
    ld (RBOX),a
    inc a
    ld (redo),a
    jp mark
; HL = x, DE = y of a pixel. NZ when it is water the camera can see. Keeps B.
wet:
    push bc
    ld a,h
    or a
    jr z,.x
    ld a,l                 ; x of 256 and more: bytes 32 and up
.x:
    dup 3
    srl h
    rr l
    edup
    ld a,(mx0)
    ld c,a
    ld a,l
    sub c
    jr c,.no
    ld c,a
    ld a,(mw)
    dec a
    cp c
    jr c,.no
    ld hl,(my0)
    ex de,hl
    or a
    sbc hl,de
    jr c,.no
    ld a,h
    or a
    jr nz,.no
    ld a,(mh)
    dec a
    cp l
    jr c,.no
    ld b,l
    ld a,c
    call maskat
    call seek
    ld a,(nx)
    and 7
    ld b,a
    ld a,(hl)
    inc b
.bit:
    rrca
    djnz .bit
    sbc a,a                ; the pixel's bit, as 0 or 255
    pop bc
    or a
    ret
.no:
    pop bc
    xor a
    ret
; The strips of the screen to put together again: everything the picture covers now
; and everything it covered before.
join:
    ld hl,RBOX+1
    ld de,dbox
    ld bc,5
    ldir
    ld a,(old)
    or a
    jr z,mark
    ld a,(RBOX+1)
    ld c,a
    ld a,(old+1)
    cp c
    jr nc,$+3
    ld c,a                 ; the first column of the two
    ld a,(RBOX+1)
    ld hl,RBOX+2
    add a,(hl)
    ld b,a
    ld a,(old+1)
    ld hl,old+2
    add a,(hl)
    cp b
    jr c,$+3
    ld b,a                 ; and the further end
    ld a,c
    ld (dbox),a
    ld a,b
    sub c
    ld (dbox+1),a
    ld hl,(RBOX+3)
    ld de,(old+3)
    or a
    sbc hl,de
    add hl,de
    jr c,$+3
    ex de,hl               ; the higher first line
    ld (dbox+2),hl
    push hl
    ld hl,(RBOX+3)
    ld a,(RBOX+5)
    ld e,a
    ld d,0
    add hl,de
    push hl
    ld hl,(old+3)
    ld a,(old+5)
    ld e,a
    add hl,de
    pop de
    or a
    sbc hl,de
    add hl,de
    jr nc,$+3
    ex de,hl               ; the lower end
    pop de
    or a
    sbc hl,de
    ld a,l
    ld (dbox+4),a
; The box at dbox as strips: (word column, first row, rows) for each word column, then 255.
mark:
    ld a,(dbox)
    ld c,a
    ld hl,dbox+1
    add a,(hl)
    dec a
    srl a
    srl c
    sub c
    inc a
    cp 10
    jr c,$+4
    ld a,9
    ld b,a                 ; word columns
    ld hl,(dbox+2)
    ld a,(dbox+4)
    ld e,a
    ld d,0
    push hl
    add hl,de
    dec hl
    dup 3
    srl h
    rr l
    edup
    ld e,l                 ; last row
    pop hl
    dup 3
    srl h
    rr l
    edup
    ld a,e
    sub l
    inc a
    ld e,a                 ; rows
    ld d,l                 ; first row
    ld hl,LSTRIPS
.strip:
    ld (hl),c
    inc hl
    ld (hl),d
    inc hl
    ld (hl),e
    inc hl
    inc c
    djnz .strip
    ld (hl),255
    ret
; A = view: the shape of the water in it, unpacked.
 ; Each mask column is a sequence of (exclusive end, coverage) pairs.
maskat:
    add a,a
    ld l,a
    ld h,0
    ld de,(columns)
    add hl,de
    ld e,(hl)
    inc hl
    ld d,(hl)
    ld hl,MASKS
    add hl,de
    ret
seek:
    ld a,b
.loop:
    cp (hl)
    inc hl
    ret c
    inc hl
    jr .loop
window:
    ld a,(xb)
    ld hl,mx0
    sub (hl)
    ld c,a
    ld hl,(yb)
    ld de,(my0)
    or a
    sbc hl,de
    ld b,l
    ld de,shape
    ld a,RBW
.next:
    push af
    push bc
    push de
    ld a,c
    call maskat
    call seek
    pop de
    ld a,b
    add a,RBH
    ld c,a                 ; exclusive end in mask space
.run:
    dec hl
    ld a,(hl)
    cp c
    jr c,.inside
    ld a,c
.inside:
    sub b
    push bc
    ld b,a
    inc hl
    ld a,(hl)
.copy:
    ld (de),a
    inc e
    djnz .copy
    pop bc
    dec hl
    ld a,(hl)
    cp c
    jr nc,.done
    ld b,a
    inc hl
    inc hl
    inc hl
    jr .run
.done:
    pop bc
    inc c
    pop af
    dec a
    jr nz,.next
    ret
columns: dw 0
newview:
    ld hl,(VIEWPTR+2)
    ld de,MASKS
    add hl,de
    ld de,mx0
    ld bc,5
    ldir
    ld (columns),hl
    xor a
    ld (live),a
    ld (force),a
    ld (PVIEW+1),a
    ld (RBOX),a
    ld (POKES),a
    ld a,0c3h              ; the tune takes the place of the game's own bleeps: where the
    ld (sound),a           ; program sent a bleep's bytes on it now keeps the tune's time,
    ld hl,PONDEX
    ld (sound+1),hl
    ld a,0c9h
    ld (tone),a            ; and nothing else asks for a note
    ret
; The demonstration's opening: where the pilot walks, and what it does on arriving.
; Returns A = 0 when the script has run out, otherwise 128, plus 1 when the pilot
; should jump now.
script:
    ld (sair),a            ; (A: the player is off the ground)
    ld a,(son)
    or a
    ret z
    ld a,(staged)          ; first of all the droids are told where to step out: in front of the hut's
    or a                   ; windows, so that the camera sees them shot at through the glassless openings
    jr nz,.set
    inc a
    ld (staged),a
    ld hl,spawns
    ld de,unstaged
    ld bc,32
    ldir
    ld de,spawns
    ld b,4
.both:
    push bc
    ld hl,stage
    ld bc,8
    ldir
    pop bc
    djnz .both
.set:
    ld a,(staged)          ; and they wait until the player is inside the hut
    dec a
    jr nz,.out
    ld a,250
    ld (hero+E_SIZE+E_T),a
    ld (hero+2*E_SIZE+E_T),a
.out:
    ld a,255               ; the script turns the camera itself
    ld (tours),a
    ld a,(spause)
    or a
    jr z,.move
    call elapse4
    ld (spause),a
    jr nz,.stand
    ld hl,schunks
    dec (hl)
    jr z,.move
    ld a,31
    ld (spause),a
.stand:
    ld a,255
    ld (walk),a
    ld a,(hero+E_X+1)      ; pause to watch the splash in the eastern pond
    cp 7
    jr c,.ready
    cp 13
    jr nc,.ready
    ld a,72
    ld (hero+12),a
.ready:
    ld a,128
    ret
.move:
    ld hl,(sat)
    ld e,(hl)
    inc hl
    ld d,(hl)
    inc hl
    ld a,d
    cp 80h
    jr nz,.have
    xor a
    ld (son),a
    ld a,3                 ; the camera's own tour takes over
    ld (tours),a
    xor a
    ret
.have:
    push hl
    ld hl,(hero+E_X)
    ex de,hl
    or a
    sbc hl,de
    ex (sp),hl
    ld e,(hl)
    inc hl
    ld d,(hl)
    inc hl
    ld a,(hl)
    ld (sflag),a
    ld hl,(hero+E_Z)
    ex de,hl
    or a
    sbc hl,de
    pop de
    call bearing           ; A = which way, C = how far in 1/6.4 m
    ld b,a
    ld a,(sflag)
    bit 3,a
    jr z,.loose
    ; a place to land on: it counts only with feet on it, and over it the player drops straight down
    ld a,c
    cp 3
    jr nc,.onward
    ld a,(sair)
    or a
    jr z,.arrive
    ld a,c
    cp 2
    jr nc,.onward
    ld a,255
    ld (walk),a
    ld a,128
    ret
.loose:
    ld a,c
    cp 5
    jr c,.arrive
.onward:
    ld d,128
    ld hl,bumped           ; something in the way: try jumping it. Walled in for long: give this place up
    ld a,(hl)
    or a
    jr z,.clear
    ld (hl),0
    inc d
    ld hl,sstuck
    inc (hl)
    ld a,(hl)
    cp 14
    jr c,.clear
    ld a,(sflag)
    bit 3,a
    jr z,.arrive           ; a place on the ground it cannot get to is given up
    xor a                  ; a slab it cannot get to: it has fallen. Back to the foot of the climb
    ld (hl),a
    ld hl,climb0
    ld (sat),hl
    ld a,128
    ret
.clear:
    ld a,1
    ld (guiding),a
    ld a,b
    ld (course),a
    ld hl,heading
    sub (hl)
    add a,16
    rlca
    rlca
    rlca
    and 7
    ld (walk),a
    ld a,d
    ret
.arrive:
    xor a
    ld (sstuck),a
    ld hl,(sat)
    ld de,5
    add hl,de
    ld (sat),hl
    ld a,(sflag)
    ld c,a
    and 6
    cp 4
    jr nz,.keep
    ld hl,staged
    ld a,(hl)
    inc (hl)
    dec a
    jr nz,.roam
    ld a,2                 ; the player is inside: the droids step out, one and then the other
    ld (hero+E_SIZE+E_T),a
    ld a,60
    ld (hero+2*E_SIZE+E_T),a
    jr .keep
.roam:                     ; the player has left: from here the droids step out where they always did
    ld hl,unstaged
    ld de,spawns
    push bc
    ld bc,32
    ldir
    pop bc
.keep:
    ld a,c
    rrca
    rrca
    rrca
    rrca
    and 7
    jr z,.nopause
    ld (schunks),a
    ld a,31
    ld (spause),a
.nopause:
    bit 1,c
    jr z,.noturn
    ld a,6                 ; a quarter of the way round
    bit 2,c
    jr z,$+4
    ld a,23                ; or all the way
    ld (spin),a
    ld a,255
    bit 7,c
    jr z,$+4
    ld a,1                 ; (or back the other way)
    ld (turn),a
.noturn:
    ld a,c
    and 1
    or 128
    ret
son: db 1
spause: db 0
schunks: db 0
sflag: db 0
sair: db 0
sstuck: db 0
staged: db 0
unstaged: ds 32
sat: dw steps
; What happens at a place (route.py writes the places): bit 0 jump on arriving, bit 1 turn
; the camera a quarter (with bit 2: all the way round; with bit 7: the other way), bit 3 a
; place to come down on exactly, bits 4 to 6 stand for that many half seconds.
    macro go x,z,what      ; tenths of a metre
    dw (x*2048/100)&65535,(z*2048/100)&65535
    db what
    endm
steps:
    include "build/route.inc"
; ---------------------------------------------------------------- the tune
; One voice: the keyboard controller sounds one note at a time. A note is three bytes
; to it: 6, which note (33 is the A two octaves below concert pitch, and each one more
; is a semitone higher; 32 is a rest), and how long (31 plus the length in steps of
; 20.48 ms). The controller listens to nothing while a note sounds, so every note ends
; a little before the next is due, and a byte is only sent once the last was taken.
; The tune keeps its time by the machine's own timer and not by the picture, and this
; is called several times an update.
music:
    ld a,80h
    out (83h),a
    in a,(82h)
    in a,(82h)             ; steps of 512 us, counting down
    ld b,a
    ld hl,mpast
    ld a,(hl)
    sub b
    ld (hl),b
    ld c,a                 ; steps since the last call
    ld hl,(rclock)
    ld b,0
    add hl,bc
    ld (rclock),hl         ; (the pond's wave keeps time by this too)
    ld a,(mute)
    or a
    ret nz
    ld hl,(mwait)
    ld b,0
    or a
    sbc hl,bc
    ld (mwait),hl          ; until the next note is due
    jr z,.due
    jr c,.due
    ld a,(armed)
    or a
    jr nz,.early
    ld a,(mleft)           ; bytes of a note already due that the controller has not yet taken
    or a
    jr nz,.send
    ; Shortly before the next is due its first two bytes go out, so that the controller
    ; is already waiting for the third: the note then starts the moment that one is sent.
    ld a,h
    or a
    ret nz
    ld a,l
    cp LEAD
    ret nc
    call .arm
.early:
    ld a,(mleft)
    cp 2
    ret c
    jr .send
.arm:
    ; A keyboard interrupt can stall the shared sound controller.
    ; Never replace the pitch or length of a partially accepted command.
    ld a,(mleft)
    or a
    jr nz,.defer
    inc a
    ld (armed),a
    ld hl,(mat)
    ld a,(hl)
    or a
    ret z                  ; (a rest)
    ld (mq+1),a
    inc hl
    ld a,(hl)
    ld (mq),a
    ld a,3
    ld (mleft),a
    ret
.defer:
    ; Only .due can call .arm while a command is pending.
    ; Leave the score cursor in place and retry after 32.8 ms.
    pop hl
    ld hl,64
    ld (mwait),hl
    jr .send
.due:
    ld a,(armed)
    or a
    call z,.arm
    xor a
    ld (armed),a           ; nothing is held back now
    ld hl,(mat)
    inc hl
    inc hl
    ld b,(hl)              ; sixteenths this note lasts
    inc hl
    push hl
    inc hl
    inc hl
    ld a,(hl)
    pop hl
    or a
    jr nz,$+5
    ld hl,tune             ; the end: round again
    ld (mat),hl
    ld hl,(mwait)
    ld de,T16
.add:
    add hl,de
    djnz .add
    ; If even the next note is due, keep a short positive delay.
    ; Never let an overdue note wrap to a 33-second silence.
    bit 7,h
    jr nz,.late
    ld a,h
    or l
    jr nz,.scheduled
.late:
    ld hl,96
.scheduled:
    ld (mwait),hl
    ld a,(mleft)
    or a
    ret z
.send:
    ld b,5                 ; one look: this is called again in a moment, and waiting here would hold the picture up
.wait:
    in a,(41h)
    and 2
    jr z,.go
    djnz .wait
    ret
.go:
    ld hl,mleft
    dec (hl)
    ld a,(hl)
    ld e,a
    ld d,0
    ld hl,mq
    add hl,de
    ld a,(hl)
    out (41h),a
    ld a,e
    or a
    ret z
    ld a,(armed)           ; the third byte waits for its moment
    or a
    jr z,.send
    ld a,e
    dec a
    ret z
    jr .send
LEAD    equ 80             ; steps of 512 us before a note that its first bytes go out
mq: db 0,0,6               ; how long, which note, and the controller's word for "sound a note"
mleft: db 0                ; bytes of it still to send
armed: db 0                ; the coming note's first bytes are on their way
mpast: db 0
mwait: dw 1
mat: dw tune
    include "build/tune.inc"

retired: ds 13
direction: db 255
prior: db 0
owner: db 0
live: db 0
redo: db 0
force: db 0
front: db 0
rclock: dw 0
nx: dw 0
ny: dw 0
xb: db 0
yb: dw 0
newx: db 0
newy: dw 0
offx: db 0
offy: db 0
old: ds 6
dbox: ds 5
mx0: db 0
my0: dw 0
mw: db 0
mh: db 0
field0 equ 0c800h
field1 equ 0c900h
nodes equ 0ca00h
shape equ 0bc00h          ; temporary, before the first background fill
    include "build/waves.inc"
