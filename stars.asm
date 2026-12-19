; Each angle carries a list of preselected star positions. The GDC lights
; one record with a masked write: one, two or three pixels of one screen word.
    jp starshow
    jp twinkle
    jp burst               ; debris: the game rules call these
    jp sparks
    jp sparksoff
    jp rnd
nstar: db 0
list:  dw 0
dark:  db 255,255,255      ; three records are dark at any moment
slot:  db 0
beat:  db 0
; A = view, just painted: light its stars.
starshow:
    ld hl,(VIEWPTR)
    ld de,MASKS
    add hl,de
    ld a,(hl)
    ld (nstar),a
    inc hl
    ld (list),hl
    ld a,255
    ld (dark),a
    ld (dark+1),a
    ld (dark+2),a
    ld a,(nstar)
    or a
    ret z
    ld b,a
.star:
    push bc
    push hl
    ld a,23h
    call plot
    pop hl
    inc hl
    inc hl
    inc hl
    pop bc
    djnz .star
    jr whole
; Every fourth update the star that has been dark longest returns and another goes out.
twinkle:
    ld a,(nstar)
    or a
    ret z
    ld hl,beat
    inc (hl)
    ld a,(hl)
    and 3
    ret nz
    ld hl,slot
    ld a,(hl)
    inc a
    cp 3
    jr c,$+3
    xor a
    ld (hl),a
    ld e,a
    ld d,0
    ld hl,dark
    add hl,de
    push hl
    ld a,(hl)
    cp 255
    jr z,.new
    call record
    ld a,23h
    call plot
.new:
    call rnd
    ld hl,nstar
.fold:
    cp (hl)
    jr c,.pick
    sub (hl)
    jr .fold
.pick:
    pop hl
    ld (hl),a
    call record
    ld a,22h
    call plot
whole:                     ; leave the mask register open for everything else
    fifo
    cmd 4ah
    par 255
    par 255
    ret
record:                    ; A = number -> HL = record
    ld l,a
    ld h,0
    ld d,h
    ld e,l
    add hl,hl
    add hl,de
    ld de,(list)
    add hl,de
    ret
plot:                      ; HL = record, A = 23h to light it, 22h to put it out
    ld (.mode+1),a
    ld e,(hl)
    inc hl
    ld d,(hl)
    inc hl
    ld a,(hl)
    add a,a
    ld c,a
    ld b,0
    ld a,d
    rlca
    rlca
    and 3
    ld hl,one
    jr z,.shape
    dec a
    ld hl,two
    jr z,.shape
    ld hl,three
.shape:
    add hl,bc
    fifo
    cmd 49h
    ld a,e
    out (0a0h),a
    ld a,d
    and 3fh
    out (0a0h),a
    cmd 4ah
    ld a,(hl)
    out (0a0h),a
    inc hl
    ld a,(hl)
    out (0a0h),a
.mode:
    ld a,0
    out (0a1h),a
    ld a,255
    out (0a0h),a
    out (0a0h),a
    ret
one:
    dup 16,n
    dw (1<<n)&65535
    edup
two:
    dup 16,n
    dw (3<<n)&65535
    edup
three:
    dup 16,n
    dw (7<<n)&65535
    edup
; A = 0: take every drawn shard off the screen. Otherwise only forget them.
; Called before the sprites are redrawn. A shard stays on the screen from one
; update to the next unless something is about to be drawn over it: then it comes
; off first and goes back on afterwards. A <> 0: the whole screen is being
; repainted, so every shard is simply forgotten.
sparksoff:
    ld c,a
    ld a,(live)
    or a
    ret z
    ld a,c
    or a
    jr z,.keep
    xor a
    ld (live),a
    ld hl,parts
    ld b,PART*NPART
.wipe:
    ld (hl),a
    inc hl
    djnz .wipe
    ret
.keep:
    call allbits
    ld a,(fxwater)
    ld c,a
    ld a,(beam)            ; beams and shock waves draw anywhere
    or c
    ld hl,ring
    or (hl)
    inc hl
    inc hl
    inc hl
    inc hl
    inc hl
    inc hl
    or (hl)                ; ringbox
    ld (.any+1),a
    ld ix,parts
    ld b,NPART
.part:
    push bc
    ld a,(ix+9)
    or a
    jr z,.next
.any:
    ld a,0
    or a
    jr nz,.off
    ld iy,OBJ
    ld b,NOBJ
.object:
    ld a,(iy+O_ON)
    or a
    jr z,.was
    push iy
    pop hl
    ld de,O_C0
    add hl,de
    call .inside
    jr c,.off
.was:
    ld a,(iy+O_WAS)
    or a
    jr z,.other
    push iy
    pop hl
    ld de,O_P0
    add hl,de
    call .inside
    jr c,.off
.other:
    ld de,O_SIZE
    add iy,de
    djnz .object
    jr .next
.off:
    ld (ix+9),0
    call dot
.next:
    ld de,PART
    add ix,de
    pop bc
    djnz .part
    ret
; (HL) = first column, end column, first row, end row. Carry when the shard at IX
; is within a cell of that box (two boxes drawn as one cover the cells between).
.inside:
    ld a,(ix+14)
    inc a
    cp (hl)
    ccf
    ret nc                 ; left of it
    inc hl
    ld a,(hl)
    cp (ix+14)
    ccf
    ret nc                 ; right of it
    inc hl
    ld a,(ix+16)
    inc a
    cp (hl)
    ccf
    ret nc                 ; above it
    inc hl
    ld a,(hl)
    cp (ix+15)
    ccf
    ret
; Debris: eight shards from every explosion. Each has a place and a speed on the
; screen, falls under gravity, and bounces on the ground it started from.
NPART   equ 9
PART    equ 17             ; life, x*4 (2), vx, y*4 (2), vy, floor*4 (2), drawn, address (2), mask (2), column, rows (2)
GRAV    equ 8
parts: ds PART*NPART
; HL = x, DE = z, A = height of what blew up.
fxwater equ VARS+239
partdepth: db 0
live: db 0                 ; updates until the last shard is gone
burst:
    push af
    ld a,41
    ld (live),a
    pop af
    ld (px),hl
    ld (px+2),de
    ld l,a
    ld h,0
    add hl,hl
    add hl,hl
    ld (px+4),hl
    call project
    ld a,(zi)
    ld e,a
    ld d,0
    ld hl,depths
    add hl,de
    ld a,(hl)
    ld (partdepth),a
    ld hl,recip
    add hl,de
    ld a,(hl)
    rrca
    rrca
    rrca
    rrca
    and 15
    ld (.size+1),a         ; pixels per ten metres / 16: speeds scale with distance
    ld ix,parts
    ld b,NPART
.shard:
    push bc
    call rnd
    and 7
    add a,12
    ld (ix+0),a
    ld hl,(sx)
    add hl,hl
    add hl,hl
    ld (ix+1),l
    ld (ix+2),h
    ld hl,(sy)
    add hl,hl
    add hl,hl
    ld (ix+7),l
    ld (ix+8),h
    ld de,-24
    add hl,de
    ld (ix+4),l
    ld (ix+5),h
.size:
    ld c,0
    call rnd            ; sideways: -size .. +size
    ld b,a
    and 15
.fit:
    cp c
    jr c,.side
    sub c
    jr .fit
.side:
    add a,a
    add a,a
    bit 7,b
    jr z,$+4
    neg
    ld (ix+3),a
    call rnd            ; upward, the same on the screen at any distance
    and 15
    add a,20
    add a,a
    neg
    ld (ix+6),a
    ld (ix+9),0
    ld de,PART
    add ix,de
    pop bc
    djnz .shard
    ret
sparks:                    ; returns A = how many shards are on the screen
    xor a
    ld (.count+1),a
    ld a,(live)
    or a
    ret z
    dec a
    ld (live),a
    call allbits
    ld ix,parts
    ld hl,.phase+1
    inc (hl)
    ld b,NPART
.part:
    push bc
.phase:
    ld a,0                 ; half the shards move on each update: half the drawing
    xor b
    rra
    jr nc,.mine
    ld a,(ix+9)
    or a
    jp z,.next
    ld hl,.count+1
    inc (hl)
    jp .next
.mine:
    ld a,(ix+9)
    or a
    call nz,dot
    ld (ix+9),0
    ld a,(ix+0)
    or a
    jp z,.next
    dec (ix+0)
    jp z,.next
    ld a,(ix+3)            ; x += vx
    ld e,a
    rla
    sbc a,a
    ld d,a
    ld l,(ix+1)
    ld h,(ix+2)
    add hl,de
    ld (ix+1),l
    ld (ix+2),h
    ld a,(ix+6)            ; vy += g, y += vy
    add a,GRAV
    jp pe,.fast
    ld (ix+6),a
.fast:
    ld a,(ix+6)
    ld e,a
    rla
    sbc a,a
    ld d,a
    ld l,(ix+4)
    ld h,(ix+5)
    add hl,de
    bit 7,h
    jp nz,.lost            ; off the top of the screen
    ld e,(ix+7)
    ld d,(ix+8)
    or a
    sbc hl,de
    add hl,de
    jr c,.air
    ex de,hl               ; on the ground: half the speed comes back up
    ld a,(ix+6)
    neg
    sra a
    ld (ix+6),a
    sra (ix+3)
.air:
    ld (ix+4),l
    ld (ix+5),h
    ; where that is on the screen
    srl h
    rr l
    srl h
    rr l                   ; y
    ld bc,-397
    push hl
    add hl,bc
    pop hl
    jp c,.lost
    ex de,hl
    ld l,(ix+1)
    ld h,(ix+2)
    srl h
    rr l
    srl h
    rr l                   ; x
    ld bc,-636
    push hl
    add hl,bc
    pop hl
    jp c,.lost
    ld a,d
    or a
    jr nz,.tall
    ld a,e
    cp 2
    jp c,.lost
.tall:
    push hl
    push de
    inc hl
    inc de
    ld a,(partdepth)
    ld b,a
    call covered
    pop de
    pop hl
    jp nz,.next
    push hl
    ld h,d
    ld l,e
    push hl
    srl h
    rr l
    srl l
    srl l
    ld (ix+15),l           ; first row of eight lines
    pop hl
    push hl
    inc hl
    inc hl
    inc hl
    srl h
    rr l
    srl l
    srl l
    ld (ix+16),l           ; and last
    pop hl
    add hl,hl
    add hl,hl
    add hl,hl
    ld b,h
    ld c,l
    add hl,hl
    add hl,hl
    add hl,bc              ; y*40
    pop de                 ; x
    ld a,e
    and 15
    ld c,a
    srl d
    rr e
    srl d
    rr e
    srl d
    rr e
    srl d
    rr e
    ld (ix+14),e           ; word column
    add hl,de
    ld (ix+10),l
    ld (ix+11),h
    ld hl,15               ; four pixels wide
    ld a,c
    or a
    jr z,.put
    ld b,a
.shift:
    add hl,hl
    djnz .shift
.put:
    ld (ix+12),l
    ld (ix+13),h
    ld a,(beam)            ; under a beam or a shock wave they would only flicker
    ld hl,ring
    or (hl)
    ld hl,ringbox
    or (hl)
    jr nz,.next
    ld (ix+9),1
    ld hl,.count+1
    inc (hl)
    call dot
    jr .next
.lost:
    ld (ix+0),0
.next:
    ld de,PART
    add ix,de
    pop bc
    dec b
    jp nz,.part
.count:
    ld a,0
    ret
; The effects draw their own random numbers, so the fight itself runs exactly as
; it would without them. Keeps HL.
rnd:
    push hl
    ld hl,(rseed)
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
    ld (rseed),hl
    pop hl
    ret
rseed: dw 0beefh
allbits:                   ; line drawing leaves the controller writing one bit of each word
    fifo
    ld a,4ah
    out (0a1h),a
    ld a,255
    out (0a0h),a
    out (0a0h),a
    ret
dot:                       ; flip the shard at IX: two pixels on two lines
    fifo
    ld a,49h
    out (0a1h),a
    ld a,(ix+10)
    out (0a0h),a
    ld a,(ix+11)
    out (0a0h),a
    ld a,4ch
    out (0a1h),a
    xor a
    out (0a0h),a
    ld a,3                 ; four lines
    out (0a0h),a
    ld a,40h
    out (0a0h),a
    ld a,21h
    out (0a1h),a
    ld a,(ix+12)
    out (0a0h),a
    ld a,(ix+13)
    out (0a0h),a
    ret
