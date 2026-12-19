; Wave progression, combat, jump control and pilot logic.
;   The count at the top left is droids destroyed since the player last fell.
;   Every sixth one starts the next wave, up to wave 6: droids walk faster and fire sooner,
;   and the player gets one point of armour back. The top right shows the wave
;   and the armour that is left. Falling starts again from wave 1.
;   K jumps.
E_ON    equ 0
E_X     equ 1
E_Z     equ 3
E_HP    equ 7
E_MOVE  equ 5
E_FACE  equ 6
    jp pilot
    jp tick
    jp stale
    jp lead
    jp rimfill             ; the flat-shaded turn's filled outline
    jp rimreset
    jp fold
    jp before
    jp pondtick
    jp pondfill
    jp climb
    jp vert
jump: dw 0                 ; JUMP, JUMPREQ, LIFT and SHL in defs.inc: how far the player's feet are above E_HIGH,
jumpreq: db 0
lift: dw 0                 ; the lift the next sprite is placed with,
shlift: dw 0                  ; and how far the ground under the player is above E_HIGH: where the shadow lies
fxon: db 0                 ; GAME+43: debris is on the screen (the test harness reads this)
jumpt: db 0                ; time into the jump, 4 ms steps
stale:                     ; the screen was repainted: everything must be drawn again
    ; A full orbit lands on the same view number, but the mesh erased
    ; its water. Invalidate it before painting any of the new columns.
    ld a,255
    ld (pview),a
    ld hl,drawn
    ld b,5
.all:
    ld (hl),255
    inc hl
    djnz .all
    ret
score: db 0
wave:  db 1
lastk: db 0
alive: db 1
now:   ds 5                ; hundreds, tens, units, wave, armour
drawn: db 255,255,255,255,255
tick:
    ifdef BEEPTEST
    call probe
    endif
    push ix
.ground:
    ld a,(kills)
    ld hl,lastk
    cp (hl)
    jr z,.nokill
    ld (hl),a
    ld hl,(ringat)         ; debris from the droid that just blew up
    ld de,(ringat+2)
    ld a,(ringat+4)
    call STARS+6
    ld hl,score
    inc (hl)
    jr nz,$+3
    dec (hl)
    ld a,(hl)
.five:
    sub 6
    jr z,.next
    jr nc,.five
    jr .nokill
.next:
    ld hl,wave
    ld a,(hl)
    cp 6
    jr nc,.nokill
    inc (hl)
    call level
    ld a,(hero+E_HP)
    cp 6
    jr nc,$+6
    inc a
    ld (hero+E_HP),a
    ld a,24
    call tone
.nokill:
    ld a,(hero+E_ON)
    or a
    jr nz,.living
    ld hl,alive
    ld a,(hl)
    or a
    jr z,.hud
    ld (hl),0
    ld hl,(hero+E_X)
    ld de,(hero+E_Z)
    ld a,(hero+11)
    call STARS+6
    xor a
    ld (score),a
    inc a
    ld (wave),a
    call level
    jr .hud
.living:
    ld a,1
    ld (alive),a
.hud:
    ; what should be on screen
    ld hl,now
    ld a,(score)
    ld b,100
    call .digit
    ld b,10
    call .digit
    ld (hl),a
    inc hl
    ld a,(wave)
    ld (hl),a
    inc hl
    ld a,(hero+E_ON)
    or a
    jr z,$+5
    ld a,(hero+E_HP)
    ld (hl),a
    ; and what differs from what is
    xor a
.each:
    ld (.which+1),a
    ld e,a
    ld d,0
    ld hl,now
    add hl,de
    ld c,(hl)
    ld hl,drawn
    add hl,de
    ld a,(hl)
    cp c
    jr z,.same
    ld (hl),c
    ld a,e
    cp 4
    jr z,.armour
    ld hl,places
    add hl,de
    add hl,de
    ld e,(hl)
    inc hl
    ld d,(hl)
    ld a,c
    call figure7
    jr .same
.armour:
    ld a,c
    call pips
.same:
.which:
    ld a,0
    inc a
    cp 5
    jr nz,.each
    call STARS+9
    ld (fxon),a
    or a                   ; drops and shards are written four lines at a time: the controller's figure settings
    call nz,done           ; go back to a single word, which the next rectangle sent to the screen counts on


    pop ix
    ret
.digit:                    ; A / B -> (HL), remainder in A
    ld c,0
.sub:
    cp b
    jr c,.got
    sub b
    inc c
    jr .sub
.got:
    ld (hl),c
    inc hl
    ret
places: dw 4,20,36,582
level:
    ld a,(wave)
    ld b,a
    add a,a
    add a,b
    add a,a
    add a,86
    ld (fspeed),a          ; 92 at first, 122 in wave 6
    ld a,b
    add a,a
    add a,a
    add a,a
    neg
    add a,128
    ld (fcool),a           ; the wait before a droid fires again
    ret
; A = digit, DE = left edge. Seven strokes, each lit or put out.
figure7:
    ld (fbase+1),de
    ld e,a
    ld d,0
    ld hl,shapes
    add hl,de
    ld a,(hl)
    ld hl,strokes
    ld b,7
.stroke:
    push bc
    rlca
    push af
    ld a,22h
    jr nc,$+4
    ld a,23h
    ld (.mode+1),a
    ld de,ax0
    call fx
    call fy
    call fx
    call fy
    push hl
    ld c,0
    ld e,255
.mode:
    ld a,0
    call line
    pop hl
    pop af
    pop bc
    djnz .stroke
done:
    fifo
    cmd 4ah
    par 255
    par 255
    cmd 4ch
    par 0
    par 0
    par 0
    ret
fx:
    push hl
    ld l,(hl)
    ld h,0
fbase:
    ld bc,0
    add hl,bc
    jr fput
fy:
    push hl
    ld l,(hl)
    ld h,0
    inc hl
    inc hl
fput:
    ex de,hl
    ld (hl),e
    inc hl
    ld (hl),d
    inc hl
    ex de,hl
    pop hl
    inc hl
    ret
shapes: db 0fch,60h,0dah,0f2h,66h,0b6h,0beh,0e0h,0feh,0f6h
strokes:
    db 0,0,9,0, 8,0,8,6, 8,6,8,13, 0,12,9,12, 0,6,0,13, 0,0,0,6, 0,6,9,6
; A = armour left, of six: upright bars at the top right.
pips:
    ld (.left+1),a
    ld hl,598
    ld b,0
.pip:
    push bc
    push hl
    ld a,b
.left:
    cp 0
    ld a,23h
    jr c,$+4
    ld a,22h
    ld (.m1+1),a
    ld (.m2+1),a
    call .bar
.m1:
    ld a,0
    call line
    pop hl
    push hl
    inc hl
    call .bar
.m2:
    ld a,0
    call line
    pop hl
    ld de,7
    add hl,de
    pop bc
    inc b
    ld a,b
    cp 6
    jr nz,.pip
    jp done
.bar:
    ld (ax0),hl
    ld (ax0+4),hl
    ld hl,3
    ld (ax0+2),hl
    ld hl,13
    ld (ax0+6),hl
    ld c,0
    ld e,255
    ret
; The pilot walks round the middle of the mesa, between the inner and the outer
; towers, so the fight keeps passing behind them. A wall turns it round.
pilot:
    ld a,(air)
    call PONDSC            ; the opening is scripted: pond.asm
    or a
    jr z,.free
    rra
    jp nc,.gun
    ld a,1
    ld (jumpreq),a
    jp .gun
.free:
    ; jump most bolts that come close
    push iy
    ld iy,orbs
    ld a,(iy+E_ON)
    or a
    jr z,.calm
    ld a,(iy+E_MOVE)
    and 3
    jr z,.calm
    call toward
    ld a,c
    cp 24
    jr nc,.calm
    ld a,1
    ld (jumpreq),a
.calm:
    pop iy
    ld a,(wander)
    call elapse4
    ld (wander),a
    ld hl,bumped
    or a
    jr z,.choose
    ld a,(hl)
    or a
    jp z,.gun
.choose:
    ld a,(hl)
    ld (hl),0
    or a
    jr nz,.turn
    ld (stuck),a           ; a clear stretch
    call random
    and 31
    jr nz,.keep
    jr .about
.turn:
    ld hl,stuck            ; walled in twice running: any way out will do
    inc (hl)
.about:
    ld a,(sense)
    neg
    ld (sense),a
.keep:
    ld a,30
    ld (wander),a
    ld hl,hops             ; and hop for the look of it: after 1, 1, 3, 2, 1 and 3 seconds, and round again
    dec (hl)
    jr nz,.walk
    ld a,(hopat)
    inc a
    cp 6
    jr c,$+3
    xor a
    ld (hopat),a
    ld e,a
    ld d,0
    ld hl,hopgaps
    add hl,de
    ld a,(hl)
    ld (hops),a
    ld a,1
    ld (jumpreq),a
.walk:
    ld hl,0
    ld de,(hero+E_X)
    or a
    sbc hl,de
    push hl
    ld hl,0
    ld de,(hero+E_Z)
    or a
    sbc hl,de
    pop de
    call bearing           ; A = bearing of the middle, C = how far
    ld b,a
    ld a,(sense)
    ld d,a
    ld a,c
    cp 72
    jr c,.near
    sra d                  ; far out: lean inward
    jr .go
.near:
    cp 52
    jr nc,.go
    ld a,d                 ; close in: lean outward
    sra a
    add a,d
    ld d,a
.go:
    ld a,b
    add a,d
    ld hl,heading
    sub (hl)
    add a,16
    rlca
    rlca
    rlca
    and 7
    ld (walk),a
    ld a,(stuck)
    cp 2
    jr c,.gun
    call random
    and 7
    ld (walk),a
.gun:
    ld a,(best)
    cp 250
    ret nc
    ld (trigger),a
    ret
sense: db 64
stuck: db 0
hops: db 2
hopat: db 0
hopgaps: db 2,6,4,2,6,2      ; half seconds
; IX = a droid about to fire. A = the bearing that meets a walking player where
; it will be when the plasma gets there: about half the distance further on.
lead:
    ld a,(hero+E_ON)
    or a
    jr z,.plain
    ld a,(walk)
    inc a
    jr z,.plain
    push iy
    ld iy,hero
    call toward            ; C = distance in 1/6.4 m
    ld a,c
    cp 110
    jr c,$+4
    ld a,110
    add a,a                ; a lead of distance/2, in eighths of a world unit... 32 units per step, /2, /8
    ld (.far+1),a
    ld c,a
    ld a,(hero+E_MOVE)
    call sine
    ex de,hl
    add hl,hl
    add hl,hl
    add hl,hl
    ld de,(hero+E_X)
    add hl,de
    ld e,(ix+E_X)
    ld d,(ix+E_X+1)
    or a
    sbc hl,de
    push hl                ; dx
.far:
    ld c,0
    ld a,(hero+E_MOVE)
    add a,64
    call sine
    ex de,hl
    add hl,hl
    add hl,hl
    add hl,hl
    ld de,(hero+E_Z)
    add hl,de
    ld e,(ix+E_Z)
    ld d,(ix+E_Z+1)
    or a
    sbc hl,de
    pop de
    push ix
    call bearing
    pop ix
    pop iy
    ret
.plain:
    ld a,(ix+E_FACE)
    ret
; IY = the shadow's drawing record, just filled in. While the shadow touches the
; player, the player's rectangle grows to take it in and one redraw serves both;
; the shadow then never asks to be drawn for itself. When a jump parts them, each
; is redrawn in its own small rectangle.
fold:
    ld a,(OBJ+O_R1)
    cp (iy+O_R0)
    ret c                  ; apart: the shadow looks after itself
    ld a,(iy+O_WAS)        ; a shadow that was far below (on the ground, and now on a slab under the player)
    or a                   ; would make one redraw taller than a redraw can be: then, too, each is redrawn on its own
    jr z,.near
    ld a,(iy+O_P0+3)
    ld hl,OBJ+O_R0
    sub (hl)
    jr c,.near
    cp 15
    ret nc
.near:
    ld a,(iy+O_WAS)
    or a
    jr z,.fold
    ld a,(OBJ+O_C1)
    sub (iy+O_P0)
    cp 7
    ret nc
    ld a,(OBJ+O_C0)
    ld b,a
    ld a,(iy+O_P0+1)
    sub b
    cp 7
    ret nc
.fold:
    push iy
    pop de
    ld a,e
    add a,O_C0
    ld e,a
    push de
    call .grow             ; where the shadow is now
    pop de
    push de
    ld a,e
    add a,O_P0-O_C0
    ld e,a
    ld a,(iy+O_WAS)        ; and where it was last drawn, if it has been
    or a
    call nz,.grow
    pop hl
    ld d,h
    ld a,l
    add a,O_P0-O_C0
    ld e,a
    ld bc,4
    ldir
    push iy
    pop hl
    inc hl
    ld d,h
    ld a,l
    add a,O_KEY-1
    ld e,a
    ld b,10
.same:                     ; when only the shadow moved, the player is redrawn all the same
    ld a,(de)
    cp (hl)
    jr z,.equal
    ld a,(hl)
    ld (de),a
    ld a,255
    ld (OBJ+O_KEY),a
.equal:
    inc l
    inc e
    djnz .same
    ld a,(iy+O_ON)
    ld (iy+O_WAS),a
    ret
.grow:
    ld hl,OBJ+O_C0
    ld b,2
.side:
    ld a,(de)              ; first column or row: the smaller
    cp (hl)
    jr nc,$+3
    ld (hl),a
    inc hl
    inc de
    ld a,(de)              ; last: the larger
    cp (hl)
    jr c,$+3
    ld (hl),a
    inc hl
    inc de
    djnz .side
    ret
; ---------------------------------------------------------------- things in motion
; All of this is drawn by the graphics controller in "complement" mode, on top of
; the finished picture: it goes on at the end of an update and comes off again at
; the start of the next, before anything is redrawn, so nothing has to be repaired.
before:
    call PONDEX            ; (the tune's time is kept here too)
    ld a,(swung)
    call STARS+12
    ld a,(fxon)
    or a
    ret z
    jp done
    include "build/plat.inc"
E_HIGH  equ 11
E_SIZE  equ 16
E_COOL  equ 12
GRAV    equ 2              ; lost from the upward speed every 4 ms, in 64ths of a height unit
LEAP    equ 160            ; the speed a jump starts with: 0.64 s in the air on the level, nearly 2 m up
STEP    equ 18*64          ; a third of a metre: what feet take without a jump
alt: dw 0                  ; the player's feet above the mesa's zero, in 64ths of a height unit
vy: dw 0                   ; and how fast they are rising
air: db 0
landed: db 0               ; set for one update when a fall or a jump ends
under: dw 0                ; the ground under the player
slab: db 0                 ; the ground height last asked for was a slab's
uslab: db 0                ; the player has a slab under it
; A = a byte of the map. HL = that ground's height in the units of alt. Carry: no ground (a wall).
height:
    cp 254
    ccf
    ret c
    ld h,a
    xor a
    ld (slab),a
    ld a,h
    cp 200
    jr nc,.slab
    ld l,a                 ; hills and paving: the byte is the height
    ld h,0
    dup 6
    add hl,hl
    edup
    ret
.slab:                     ; a slab on the pillar, or its top: too high for a byte, so the map holds its number
    sub 200
    ld (.k+1),a
    ld a,1
    ld (slab),a
.k: ld a,0
    cp STACKED
    jr nc,.get
    add a,PERTURN          ; one turn up another slab lies straight above this one:
    call .get              ; it is the ground here once the player's feet are that high
    ld b,h
    ld c,l
    push hl
    ld hl,(alt)
    ld de,STEP
    add hl,de
    or a
    sbc hl,bc              ; carry: the feet are still below it
    pop hl
    ret nc                 ; (HL = the upper one's height)
    ld a,(.k+1)
.get:
    add a,a
    ld l,a
    ld h,0
    ld bc,plat
    add hl,bc
    ld a,(hl)
    inc hl
    ld h,(hl)
    ld l,a
    or a
    ret
; A = the map under the place IX wants to step to. Carry when it cannot go there: a
; wall, or ground more than a third of a metre above its feet. The player in a
; jump may pass over whatever the jump will clear.
climb:
    push hl
    push bc
    push de
    call height
    jr c,.done
    ex de,hl               ; DE = that ground
    ld a,ixl
    cp low hero
    jr z,.player
    ld l,(ix+E_HIGH)
    ld h,0
    dup 6
    add hl,hl
    edup
    jr .feet
.player:
    ld hl,(vy)
    bit 7,h
    ld hl,(alt)
    jr nz,.feet
    ; still rising: the top of the jump is vy * vy / (2 * GRAV) higher
    push de
    push hl
    ld a,(vy)
    ld d,a
    ld e,a
    call mul8
    srl d
    rr e
    srl d
    rr e
    pop hl
    add hl,de
    pop de
.feet:
    ld bc,STEP
    add hl,bc
    or a
    sbc hl,de              ; carry when the ground is higher than that
.done:
    pop de
    pop bc
    pop hl
    ret
; Once an update, after everyone has moved: the player's feet. On the ground they
; follow it; off a ledge or in a jump they rise and fall under gravity until there
; is ground under them again.
vert:
    xor a
    ld (landed),a
    ld a,(hero+E_ON)
    or a
    jr nz,.alive
    ld (air),a
    ld hl,0
    jp .publish0
.alive:
    ld hl,(hero+E_X)
    ld de,(hero+E_Z)
    call ground
    call height
    jr c,.same             ; (never inside a wall: keep the last ground)
    ld (under),hl
    ld a,(slab)
    ld (uslab),a
    or a
    jr z,.same
    xor a                   ; the full 16-bit base now comes from the slab table
    ld (hero+E_HIGH),a
.same:
    ld a,(air)
    or a
    jr nz,.flying
    ; on the ground
    ld a,(hero+E_HIGH)     ; hills are followed smoothly, as the droids follow them
    ld l,a
    ld h,0
    dup 6
    add hl,hl
    edup
    ex de,hl
    ld hl,(under)
    ld a,(uslab)           ; (a slab's height is exact)
    or a
    jr nz,.exact
    ex de,hl
.exact:
    ; a ledge: the ground has dropped away
    ex de,hl
    ld hl,(alt)
    or a
    sbc hl,de
    jr c,.stand
    ld bc,-(STEP+128)
    add hl,bc
    jr nc,.stand
    ld hl,0
    ld (vy),hl
    ld a,1
    ld (air),a
    jr .flying
.stand:
    ld (alt),de
    ld a,(jumpreq)
    or a
    jr z,.publish
    xor a
    ld (jumpreq),a
    ld hl,LEAP
    ld (vy),hl
    ld a,1
    ld (air),a
    ld a,70
    call tone
.flying:
    ld a,(dt8)             ; one small step for every 4 ms gone by
    or a
    jr z,.publish
    ld b,a
    ld hl,(alt)
    ld de,(vy)
.fall:
    add hl,de
    bit 7,d                ; falling, and the height has gone through nothing? Then it is down, on the pond's
    jr z,.rise             ; bed. (Heights here go to 20 m, the pillar's top being above what a signed
    jr nc,.down            ; number could hold, so the sign cannot be asked.)
.rise:
    dec de
    dec de
    djnz .fall
    ld (vy),de
    ld (alt),hl
    bit 7,d
    jr z,.publish          ; still rising
    ex de,hl
    ld hl,(under)
    or a
    sbc hl,de
    jr c,.publish          ; the ground is still below
.down:
    ld hl,(under)
    ld (alt),hl
    xor a
    ld (air),a
    inc a
    ld (landed),a
    ld a,(uslab)           ; feet on the ground at once, not eased onto it
    or a
    jr nz,.publish
    add hl,hl
    add hl,hl
    ld a,h
    ld (hero+E_HIGH),a
.publish:
    ld hl,(alt)
.publish0:
    ld a,(hero+E_HIGH)
    ld e,a
    ld d,0
    push de
    call .over
    ld (jump),hl
    ld hl,(under)
    pop de
    call .over
    ld (shlift),hl
    ; Preserve the pilot's quiet climb. Manual shots support full 16-bit height.
    ld a,(demo)
    or a
    ret z
    ld a,(alt+1)
    cp 60
    ret c
    ld a,40
    ld (hero+E_COOL),a
    ret
.over:                     ; HL (64ths) less DE (units), in units, never below nothing
    dup 6
    srl h
    rr l
    edup
    or a
    sbc hl,de
    ret nc
    ld hl,0
    ret
; The two time slices in pond.asm follow the player. Ask for a ripple where a
; foot comes down in the water, lays the picture over the water whenever a piece
; of the screen is put together, and has that piece put together again when the
; picture changes.
feet: ds 2*3            ; previous world x and z in units of 8, low bytes
pview: db 255
; Called while a rectangle is being put together from the bake, before its sprites
; go in. RX0, RW: word column and words; RY0, RH: row of 8 lines and rows.
pondfill:

    call PONDEX            ; (the tune's time is kept here: this is reached many times an update)
    ld a,(RBOX)
    or a
    jp z,.out
    ld a,(view)            ; (a picture made for another view is not this one's)
    ld hl,pview
    cp (hl)
    jp nz,.out
    ld a,(RX0)
    add a,a
    ld b,a                 ; the rectangle's first byte column
    ld a,(RW)
    add a,a
    add a,b
    ld c,a                 ; and the one after its last
    ld a,(RBOX+1)
    ld d,a
    ld a,(RBOX+2)
    add a,d
    ld e,a                 ; the picture's
    ld a,b
    cp d
    jr nc,$+3
    ld a,d
    ld (.c0+1),a
    ld h,a
    ld a,c
    cp e
    jr c,$+3
    ld a,e
    ld (.c1+1),a
    cp h
    jp c,.out
    jp z,.out
    ; lines
    ld a,(RY0)
    ld l,a
    ld h,0
    add hl,hl
    add hl,hl
    add hl,hl
    ex de,hl               ; DE = the rectangle's first line
    ld hl,(RBOX+3)
    or a
    sbc hl,de              ; lines the picture starts below it
    ld a,(RH)
    add a,a
    add a,a
    add a,a
    ld c,a                 ; lines in the rectangle (0 = 256)
    ld a,(RBOX+5)
    ld b,a                 ; lines in the picture
    bit 7,h
    jr nz,.above
    ld a,h
    or a
    jp nz,.out
    ld a,c
    dec a
    cp l
    jp c,.out
    ld a,l
    ld (.bl+1),a           ; first line in the buffer
    xor a
    ld (.rl+1),a
    ld a,c
    sub l
    jr .count
.above:
    ; A gap of 256 or more lines would wrap to the bottom of the screen.
    ld a,h
    inc a
    jp nz,.out
    xor a
    sub l
    jp z,.out
    ld l,a                 ; lines of the picture above the rectangle
    cp b
    jp nc,.out
    ld (.rl+1),a
    xor a
    ld (.bl+1),a
    ld a,b
    sub l
    ld b,a
    ld a,c
.count:
    or a
    jr z,.all
    cp b
    jr c,$+3
.all:
    ld a,b
    ld (.n+1),a
.c0: ld c,0
.col:
    ; the picture's column: RB + (c - first) * bytes a column + 2 * line
    ld a,(RBOX+1)
    ld b,a
    ld a,c
    sub b
    ld hl,RB
    jr z,.at
    ld b,a
    assert RBH == 28 && RBW == 7
    ld de,RBH*2
.mul:
    add hl,de
    djnz .mul
.at:
.rl: ld a,0
    add a,a
    ld e,a
    ld d,0
    add hl,de
    ld (.back+1),sp
    ld sp,hl
    ld de,RBH*2
    add hl,de
    ld (.next+1),hl
    jr .go
.next: ld hl,0
    ld sp,hl
    ld de,RBH*2
    add hl,de
    ld (.next+1),hl
.go:
    ; the buffer: a page a word column, two bytes a line
    ld a,(RX0)
    add a,a
    ld b,a
    ld a,c
    sub b
    ld l,a
    srl a
    add a,BUFP
    ld h,a
    ld a,l
    and 1
    ld l,a
.bl: ld a,0
    add a,a
    add a,l
    ld l,a
.n: ld a,0
    inc a
    srl a
    ld b,a
    jr nc,.one
.line:
    pop de
    ld a,(hl)
    and e
    or d
    ld (hl),a
    inc l
    inc l
.one:
    pop de
    ld a,(hl)
    and e
    or d
    ld (hl),a
    inc l
    inc l
    djnz .line
    inc c
    ld a,c
.c1: cp 0
    jr c,.next
.back:
    ld sp,0
.out:

    ret
; Before composing the sprites, a foot that has come down on the screen asks for a
; ripple there (pond.asm knows whether it is water); then the ripple's own turn.
pondtick:
    ld a,(view)
    ld hl,pview
    cp (hl)
    jr z,.known
    ld (hl),a
    call PONDNV
.known:
    ld iy,OBJ
    ld ix,feet
    ld hl,hero
    ld b,3                 ; the player, then the droids: the first one moving in the water has the rings
.obj:
    push hl
    ld a,(iy+O_ON)
    or a
    jp z,.next
    ld a,b
    cp 3
    jr nz,.walks
    ld a,(air)
    or a
    jp nz,.next
.walks:
    push bc
    inc hl
    ld e,(hl)
    inc hl
    ld d,(hl)
    inc hl
    ld a,(hl)
    inc hl
    ld h,(hl)
    ld l,a
    ex de,hl               ; HL = x, DE = z: where it stands in the world
    push hl
    push de
    call ground            ; the map under it: a height of nothing is the pond
    pop de
    pop hl
    pop bc
    ld c,a
    ld a,l                 ; how far it has gone since the last update, in steps of 4 cm: the
    dup 3                  ; picture of a figure shifts about as it aims and fires, but that moves no water
    srl h
    rra
    edup
    ld l,a
    sub (ix+0)
    ld (ix+0),l
    jp p,$+5
    neg
    ld h,a
    ld a,e
    dup 3
    srl d
    rra
    edup
    ld e,a
    sub (ix+1)
    ld (ix+1),e
    jp p,$+5
    neg
    add a,h
    ld h,a
    ld a,c
    or a
    jr nz,.next            ; not in the water
    ld a,b
    cp 3
    jr nz,.moving
    ld a,(landed)          ; record both feet before injecting the landing
    or a
    jr z,.moving
    ld a,110
    jr .strength
.moving:
    ld a,h
    or a
    jr z,.next             ; it stands still
    cp 24
    jr c,.speed
    ld a,b
    cp 3
    jr nz,.next
    ld a,23
.speed:
    ld c,a
    add a,a
    add a,c
    add a,14               ; the faster, the higher the push
.strength:
    ld (POKES+5),a
    pop hl
    inc hl
    jr .push
.next:
    pop hl
    ld de,E_SIZE
    add hl,de
    ld de,O_SIZE
    add iy,de
    inc ix
    inc ix
    dec b
    jp nz,.obj
    jr .turn
.push:
    ; Use the projected world contact. A change in the pose's bounding
    ; box must never change a pressure source.
    ld a,b
    ld (PVIEW),a
    ld de,px
    ld bc,4
    ldir
    ld hl,0
    ld (ph),hl
    call project
    ld hl,(sx)
    ld de,(sy)
    ld (POKES+1),hl
    ld (POKES+3),de
    ld a,1
    ld (POKES),a
.turn:
    call PONDGO            ; A <> 0: strips of the screen changed
    push af
    ld a,(RBOX)
    ld (VARS+239),a
    ld a,(POKES)
    cp 2                   ; a landing in the water
    jr nz,.dry
    xor a
    ld (POKES),a           ; (heard once)
    ld hl,(hero+E_X)
    ld de,(hero+E_Z)
    ld a,(hero+E_HIGH)
    call splash            ; depth-sorted spray from the actual impact
.dry:
    pop af
    or a
    ret z

    ld hl,LSTRIPS
    ld de,WETDIRTY
    ld bc,3*9+1
    ldir
    ld a,1
    ld (WETPEND),a
    ret
rimfill:
rimreset:
    ret
