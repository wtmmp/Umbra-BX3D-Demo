; ---------------------------------------------------------------- the fight
E_ON    equ 0
E_X     equ 1
E_Z     equ 3
E_MOVE  equ 5
E_FACE  equ 6
E_HP    equ 7
E_T     equ 8
E_FRAC  equ 9
E_STEP  equ 10
E_HIGH  equ 11
E_COOL  equ 12
E_SIDE  equ 13
E_STUN  equ 14
E_SIZE  equ 16
FOES    equ 2              ; on the mesa at once. Fallen droids are replaced.
PLAYER_SPEED equ 150
DROID_SPEED  equ 92
ORB_SPEED    equ 250
STRIDE  equ 78             ; world units per baked stride
MUZZLE  equ 82             ; heights in 1/51.2 m
CHEST   equ 62
hero:  ds E_SIZE
foes:  ds E_SIZE*FOES
orbs:  ds E_SIZE*3
booms: ds E_SIZE*2

newgame:
    ld hl,hero
    ld de,hero+1
    ld bc,E_SIZE*(FOES+6)-1
    ld (hl),0
    ldir
    ld ix,hero
    ld (ix+E_ON),1
    ld (ix+E_HP),6
    ld hl,-300
    ld (hero+E_Z),hl
    ex de,hl
    ld hl,0
    call ground
    ld (hero+E_HIGH),a
    call GAME+33           ; initialise the dais altitude before the first collision test
    ld a,20
    ld (foes+E_T),a
    ld a,60
    ld (foes+E_SIZE+E_T),a
    ld a,255
    ld (walk),a
    xor a
    ld (beam),a
    ld (view),a
    call setview
    ret

setview:
    ld a,(view)
    ld c,a
    xor a
    ld (VSLOT),a
    ld l,c
    ld h,0
    add hl,hl
    add hl,hl
    ld d,h
    ld e,l
    add hl,hl
    add hl,de
    ld de,views
    add hl,de
    ld de,coef
    ld bc,12
    ldir
    ld a,(view)
    ld e,a
    ld d,0
    ld hl,headings
    add hl,de
    ld a,(hl)
    ld (heading),a
    ret
view: db 0
heading: db 0              ; where the camera looks, as a bearing
swung: db 1

; Move IX along bearing A at speed C. Walls slide. Carry = something is there.
step:
    ld (.a+1),a
    ld a,(dt)
    ld d,a
    ld e,c
    call mul8
    ld a,d
    ld (gone),a
    ld c,a
.a: ld a,0
    push af
    call sine
    ld l,(ix+E_X)
    ld h,(ix+E_X+1)
    add hl,de
    ld (.x+1),hl
    ld a,(gone)
    ld c,a
    pop af
    add a,64
    call sine
    ld l,(ix+E_Z)
    ld h,(ix+E_Z+1)
    add hl,de
    ld (.z+1),hl
.x: ld hl,0
.z: ld de,0
    call .free
    jr nc,.both
    ld hl,(.x+1)
    ld e,(ix+E_Z)
    ld d,(ix+E_Z+1)
    call .free
    jr nc,.alongx
    ld l,(ix+E_X)
    ld h,(ix+E_X+1)
    ld de,(.z+1)
    call .free
    jr nc,.alongz
    scf
    ret
.alongx:
    call .setx
    scf
    ret
.alongz:
    call .setz
    scf
    ret
.both:
    call .setx
    call .setz
    or a
    ret
.setx:
    ld hl,(.x+1)
    ld (ix+E_X),l
    ld (ix+E_X+1),h
    ret
.setz:
    ld hl,(.z+1)
    ld (ix+E_Z),l
    ld (ix+E_Z+1),h
    ret
.free:
    call ground
.limit:
    jp GAME+30             ; walls, and steps too high to take without a jump: game.asm
gone: db 0
; Feet follow the ground, strides follow the distance covered.
stride:
    ld a,(gone)
    add a,(ix+E_FRAC)
    jr c,.over
    cp STRIDE
    jr c,.keep
.over:
    sub STRIDE
    ld c,a
    ld a,(ix+E_MOVE)
    sub (ix+E_FACE)
    add a,64
    ld a,(ix+E_STEP)
    jp m,.back
    inc a
    cp 6
    jr c,.set
    xor a
    jr .set
.back:
    dec a
    jp p,.set
    ld a,5
.set:
    ld (ix+E_STEP),a
    ld a,c
.keep:
    ld (ix+E_FRAC),a
settle:
    ld l,(ix+E_X)
    ld h,(ix+E_X+1)
    ld e,(ix+E_Z)
    ld d,(ix+E_Z+1)
    call ground
    cp 200                 ; the upper codes are slab IDs, not terrain heights
    ret nc
    add a,(ix+E_HIGH)
    rra
    ld (ix+E_HIGH),a
    ret
; Bearing and distance from IX to IY.
toward:
    ld l,(iy+E_X)
    ld h,(iy+E_X+1)
    ld e,(ix+E_X)
    ld d,(ix+E_X+1)
    or a
    sbc hl,de
    push hl
    ld l,(iy+E_Z)
    ld h,(iy+E_Z+1)
    ld e,(ix+E_Z)
    ld d,(ix+E_Z+1)
    or a
    sbc hl,de
    pop de
    jp bearing
; A -= elapsed time, floor 0.
elapse:
    ld hl,dt8
    sub (hl)
    ret nc
    xor a
    ret
elapse4:                   ; the same at quarter speed, for long waits
    ld hl,dt32
    sub (hl)
    ret nc
    xor a
    ret

world:
    call basebeat
    call playerturn
    ld ix,foes
    ld b,FOES
.foe:
    push bc
    call foe
    ld de,E_SIZE
    add ix,de
    pop bc
    djnz .foe
    ld b,3
.orb:
    push bc
    ld a,(ix+E_ON)
    or a
    call nz,orb
    ld de,E_SIZE
    add ix,de
    pop bc
    djnz .orb
    ld b,2
.boom:
    push bc
    ld a,(ix+E_ON)
    or a
    call nz,boom
    ld de,E_SIZE
    add ix,de
    pop bc
    djnz .boom
    ret

playerturn:
    ld ix,hero
    ld a,(ix+E_ON)
    or a
    jr nz,.alive
    ld a,(ix+E_T)
    call elapse
    ld (ix+E_T),a
    ret nz
    ld (ix+E_ON),1
    ld (ix+E_HP),6
    ld hl,0
    ld (hero+E_X),hl
    ld hl,-300
    ld (hero+E_Z),hl
    ret
.alive:
    call target
    xor a
    ld (guiding),a
    ld a,(demo)
    or a
    call nz,autopilot
    ld a,(walk)
    cp 255
    jr z,.aim
    ld b,a
    ld a,(guiding)
    or a
    jr z,.keys
    ; Steer with the full bearing to the waypoint. Keep eight-way
    ; keyboard motion and firing direction independent of this.
    ld a,(course)
    ld (ix+E_MOVE),a
    ld b,a
    ld a,(aiming)
    or a
    jr nz,.go
    ld a,b
    sub (ix+E_FACE)
    add a,22
    cp 45
    jr c,.go
    ld a,(heading)
    ld c,a
    ld a,b
    sub c
    add a,16
    and 0e0h
    add a,c
    ld (ix+E_FACE),a
    jr .go
.keys:
    ld a,b
    rrca
    rrca
    rrca
    ld hl,heading
    add a,(hl)
    ld (ix+E_MOVE),a
    ld b,a
    ld a,(aiming)
    or a
    jr nz,.go
    ld (ix+E_FACE),b
.go:
    ld a,b
    ld c,PLAYER_SPEED
    call step
    jr nc,.free
    ld a,1
    ld (bumped),a
.free:
    call stride
.aim:
    ld a,(aiming)
    call elapse
    ld (aiming),a
    ld a,(ix+E_COOL)
    call elapse
    ld (ix+E_COOL),a
    ret nz
    ld a,(trigger)
    or a
    ret z
    xor a
    ld (trigger),a
    jp shoot
aiming: db 0
course: db 0
guiding: db 0
bumped: db 0
wander: db 0
; Nearest living droid, preferring one already in front.
target:
    ld hl,255
    ld (best),hl
    ld iy,foes
    ld b,FOES
.next:
    push bc
    ld a,(iy+E_ON)
    or a
    jr z,.skip
    call toward
    ld b,a
    sub (ix+E_FACE)
    jp p,$+5
    neg
    srl a
    add a,c
    jr nc,$+4
    ld a,254
    ld hl,best
    cp (hl)
    jr nc,.skip
    ld (hl),a
    ld a,b
    ld (aim),a
    ld a,c
    ld (range),a
    ld (mark_),iy
.skip:
    ld de,E_SIZE
    add iy,de
    pop bc
    djnz .next
    ret
best: dw 0
aim: db 0
range: db 0
mark_: dw 0
autopilot:
    jp PILOT               ; game.asm

; One shot: turn, light the beam, resolve the hit at once.
shoot:
    ld a,48
    call charge
    ld a,(beam)
    cp 2
    call nc,quench
    ld (ix+E_COOL),140
    ld a,62
    call tone
    ld a,(best)
    cp 255
    ld a,(ix+E_FACE)
    ld c,90
    jr z,.fixed
    ld a,(range)
    ld c,a
    ld a,(aim)
.fixed:
    ld (ix+E_FACE),a
    ld (bearingof),a
    ld a,110
    ld (aiming),a
    ; muzzle = position + 1.45 m along the rifle
    push bc
    ld a,(bearingof)
    ld c,255
    call sine
    ld hl,(hero+E_X)
    add hl,de
    ld (gun),hl
    ld a,(bearingof)
    add a,64
    ld c,255
    call sine
    ld hl,(hero+E_Z)
    add hl,de
    ld (gun+2),hl
    ld l,(ix+E_HIGH)
    ld h,0
    ld de,MUZZLE
    add hl,de
    ld (end+4),hl
    ld de,(JUMP)
    add hl,de
    ld (gun+4),hl
    pop bc
    ; walk the line of fire in steps of 0.6 m
    ld a,(bearingof)
    push bc
    ld c,128
    call sine
    ld (.dx+1),de
    ld a,(bearingof)
    add a,64
    ld c,128
    call sine
    ld (.dz+1),de
    pop bc
    ld hl,(gun)
    ld (end),hl
    ld hl,(gun+2)
    ld (end+2),hl
    srl c
    srl c                  ; range/4 = steps of 0.625 m
    ld b,c
    inc b
    dec b
    jr z,.arrive
    dec b
    jr z,.arrive
.walk:
    push bc
    ld hl,(end)
.dx:
    ld de,0
    add hl,de
    push hl
    ld hl,(end+2)
.dz:
    ld de,0
    add hl,de
    push hl
    ld a,h
    add a,16
    cp 32
    jr nc,.lost
    pop de
    pop hl
    push hl
    push de
    ld a,h
    add a,16
    cp 32
    jr nc,.lost
    call ground
    inc a
    jr z,.wall
    pop hl
    ld (end+2),hl
    pop hl
    ld (end),hl
    pop bc
    djnz .walk
.arrive:
    ld a,(best)
    cp 255
    jr z,.miss
    ld iy,(mark_)
    ld l,(iy+E_X)
    ld h,(iy+E_X+1)
    ld (end),hl
    ld l,(iy+E_Z)
    ld h,(iy+E_Z+1)
    ld (end+2),hl
    ld a,(iy+E_HIGH)
    add a,CHEST
    ld (end+4),a
    ld (iy+E_STUN),90
    dec (iy+E_HP)
    jr nz,.lit
    ld (iy+E_ON),0
    call random
    and 63
    add a,110
    ld (iy+E_T),a
    ld hl,kills
    inc (hl)
    call destroy
    ld a,36
    call tone
    jr .lit
.lost:
.wall:
    pop hl
    pop hl
    pop bc
.miss:
    ; end+4 already holds the standing muzzle height.
.lit:
    ld a,1
    ld (beam),a
    ret
gun: ds 6
end: ds 6
bearingof: db 0
kills: db 0
fspeed: db 92              ; droid walking speed and firing delay: game.asm raises them wave by wave
fcool: db 120
beam: db 0                 ; 0 off, 1..4 how far the beam has burned down
; A fireball where IY stood.
; A droid at IY is destroyed: fireball and a shock wave over the ground.
destroy:
    ld a,1
    ld (ring),a
    push iy
    pop hl
    inc hl
    ld de,ringat
    ld bc,4
    ldir
    ld a,(iy+E_HIGH)
    ld (de),a
explode:
    push ix
    ld ix,booms
    ld a,(ix+E_ON)
    or a
    jr z,.slot
    ld ix,booms+E_SIZE
.slot:
    ld (ix+E_ON),1
    ld (ix+E_T),0
    push iy
    pop hl
    inc hl
    push ix
    pop de
    inc de
    ld bc,4
    ldir
    ld a,(iy+E_HIGH)
    ld (ix+E_HIGH),a
    pop ix
    ret
boom:
    ld a,(dt8)
    add a,(ix+E_T)
    ld (ix+E_T),a
    cp 99
    ret c
    ld (ix+E_ON),0
    ret

foe:
    ld iy,hero
    ld a,(ix+E_ON)
    or a
    jr nz,.alive
    ld a,(ix+E_T)
    call elapse
    ld (ix+E_T),a
    ret nz
    ; step out of a flash at one of eight free places
    call random
    and 7
    add a,a
    add a,a
    ld e,a
    ld d,0
    ld hl,spawns
    add hl,de
    push ix
    pop de
    inc de
    ld bc,4
    ldir
    ld (ix+E_HP),3
    ld (ix+E_COOL),70
    ld (ix+E_STUN),20
    call random
    and 128
    add a,64
    ld (ix+E_SIDE),a
    call settle
    call settle
    call settle
    call toward
    ld a,c
    cp 40
    ret c                  ; too close to the player, try again next frame
    ld (ix+E_ON),1
    push iy
    push ix
    pop iy
    call explode
    pop iy
    ret
.alive:
    ld a,2
    call charge
    call toward
    ld (ix+E_FACE),a
    ld b,a
    ld a,(hero+E_ON)
    or a
    jr z,.idle
    ld a,(ix+E_STUN)
    call elapse
    ld (ix+E_STUN),a
    ret nz
    ld a,(ix+E_COOL)
    push bc
    call elapse4
    pop bc
    ld (ix+E_COOL),a
    jr nz,.move
    push bc
    call launch
    call random
    and 127
    ld hl,fcool
    add a,(hl)
    ld (ix+E_COOL),a
    ld (ix+E_STUN),24
    pop bc
    ret
.move:
    cp 30                  ; plant the feet before a shot
    ret c
    ; close in when far, circle when near
    ld a,c
    cp 72
    ld a,0
    jr nc,.go
    ld a,c
    cp 40
    ld a,(ix+E_SIDE)
    jr nc,.go
    add a,a
    ld a,b
    add a,128
    ld b,a
    xor a
.go:
    add a,b
    ld (ix+E_MOVE),a
    ld a,(fspeed)
    ld c,a
    call step
    jr nc,.clear
    ld a,(ix+E_SIDE)
    neg
    ld (ix+E_SIDE),a
.clear:
    jp stride
.idle:
    ret
; Throw plasma from IX at the player.
launch:
    ld iy,orbs
    ld b,1                 ; one bolt in the air at a time: aimed, not sprayed
.slot:
    ld a,(iy+E_ON)
    or a
    jr z,.free
    ld de,E_SIZE
    add iy,de
    djnz .slot
    ret
.free:
    call GAME+9            ; the bearing that leads the player: game.asm
    ld (iy+E_MOVE),a
    push af
    ld c,255
    call sine
    ld l,(ix+E_X)
    ld h,(ix+E_X+1)
    add hl,de
    ld (iy+E_X),l
    ld (iy+E_X+1),h
    pop af
    add a,64
    ld c,255
    call sine
    ld l,(ix+E_Z)
    ld h,(ix+E_Z+1)
    add hl,de
    ld (iy+E_Z),l
    ld (iy+E_Z+1),h
    ld a,(ix+E_HIGH)
    ld (iy+E_HIGH),a
    ld (iy+E_T),0
    ld (iy+E_ON),1
    ld a,48
    jp tone
orb:
    ld a,2
    call charge
    ld a,(dt8)
    srl a
    add a,(ix+E_T)
    ld (ix+E_T),a
    cp 250
    jr nc,.off
    ld a,(dt)
    ld d,a
    ld e,ORB_SPEED
    call mul8
    ld a,d
    ld (gone),a
    ld c,a
    ld a,(ix+E_MOVE)
    call sine
    ld l,(ix+E_X)
    ld h,(ix+E_X+1)
    add hl,de
    ld (ix+E_X),l
    ld (ix+E_X+1),h
    ld a,h
    add a,15
    cp 30
    jr nc,.off
    ld a,(gone)
    ld c,a
    ld a,(ix+E_MOVE)
    add a,64
    call sine
    ld l,(ix+E_Z)
    ld h,(ix+E_Z+1)
    add hl,de
    ld (ix+E_Z),l
    ld (ix+E_Z+1),h
    ld a,h
    add a,15
    cp 30
    jr nc,.off
    call settle
    inc a
    jr z,.off              ; a tower takes the shot
    ld iy,hero
    ld a,(iy+E_ON)
    or a
    ret z
    call toward
    ld a,c
    cp 9
    ret nc
    ld a,(JUMP)            ; a bolt passes under a player in the air
    cp 30
    ret nc
    ld a,3
    ld (shake),a
    ld a,40
    call tone
    dec (iy+E_HP)
    jr nz,.off
    ld (iy+E_ON),0
    ld (iy+E_T),255
    call destroy
.off:
    ld (ix+E_ON),0
    ret
shake: db 0

; The camera turns when asked. Left alone, the pilot turns it now and then.
camera:
    ld a,(demo)
    or a
    jr z,.manual
    ; Now and then the pilot flies once around the whole mesa.
    ld a,(tour)
    call elapse4
    ld (tour),a
    jr nz,.watch
    ld a,125
    ld (tour),a
    ld hl,tours
    dec (hl)
    jr nz,.watch
    ld (hl),3              ; a quarter turn after 4 and about 12 seconds, all the way round at about 19,
    ld a,(laps)            ; then the same every 24 seconds
    cp 2
    jr c,$+4
    ld (hl),12
    ld hl,laps
    inc (hl)
    ld a,(hl)
    and 3
    cp 3
    ld a,5
    jr nz,$+4
    ld a,23
    ld (spin),a
    ld a,255
    ld (turn),a
    jr .manual
.watch:                    ; (a turn the pilot's script asked for still happens)
.manual:
    ld a,(turn)
    or a
    ret z
    xor a
    ld (ring),a
    ld (ringbox),a
    ld a,1
    ld (swung),a
    xor a
    ld (sprayage),a
    ld (OBJ+5*O_SIZE),a
    call quench
    mark 0b3h
    call loadwire
    call WIRE
    call getview
    mark 0b4h
    call clock
    ret
tour: db 125
tours: db 2                ; the first turn after 4 seconds
laps: db 0

; ---------------------------------------------------------------- world to screen
tick: db 0
scene:
    ld hl,tick
    inc (hl)
    ld hl,0
    ld (body),hl
    ld ix,hero
    ld iy,OBJ
    ld hl,(JUMP)
    ld (LIFT),hl
    call figure
    ld hl,(SHLIFT)            ; the shadow lies on whatever is under the player
    ld (LIFT),hl
    ; The player's shadow stays on the ground whatever the player does. With the
    ; player on the ground too, the place just worked out serves for both.
    ld iy,OBJ+4*O_SIZE
    ld a,(ix+E_ON)
    ld (iy+O_ON),a
    or a
    jr z,.noshade
    ld hl,(JUMP)
    ld a,h
    or l
    jr nz,.apart
    call size
    jr .placed
.apart:
    ; A contact shadow belongs to its receiver. Drop it in the open
    ; gaps between the upper slabs instead of flashing on the floor.
    ld de,(SHLIFT)
    or a
    sbc hl,de
    jr c,.off
    ld a,h
    or a
    jr nz,.off
    ld a,l
    cp 128
    jr nc,.off
    srl a
    dup 4
    srl a
    edup
    ld (.small+1),a
    call where3
    call locate
.small:
    sub 0
    jr nc,.placed
    xor a
    jr .placed
.off:
    xor a
    ld (iy+O_ON),a
    jr .noshade
.placed:
    ld e,a
    ld d,0
    ld hl,SHADES
    add hl,de
    xor a
    call dress
    inc (iy+O_Z)           ; just behind the player, so it is laid down first
    call GAME+18           ; one redraw for both when they are together: game.asm
.noshade:
    ld hl,0
    ld (LIFT),hl
    ld iy,OBJ
    ld ix,foes
    ld b,FOES
.foe:
    push bc
    ld de,O_SIZE
    add iy,de
    ; A droid that has just been hit shows its bright finish for a moment.
    ld hl,DROIDS
    ld c,0
    ld a,(ix+E_STUN)
    cp 66
    jr c,$+6
    ld hl,0
    inc c
    ld (body),hl
    ; Each droid is redrawn on alternate updates, sooner if something happened:
    ; here, when the flash starts or ends.
    ld a,c
    xor (ix+15)
    ld (ix+15),c
    ld c,a
    ld a,(swung)
    or c
    ld c,a
    ld a,(ix+E_ON)
    xor (iy+O_ON)
    or c
    ld c,a
    ld a,(tick)
    xor b
    and 1
    or c
    call nz,figure
    ld de,E_SIZE
    add ix,de
    pop bc
    djnz .foe
    ld de,O_SIZE           ; the one plasma bolt
    add iy,de
    call plasma
    ld de,O_SIZE*2         ; (the shadow's record, and a spare one)
    add iy,de
    ld de,E_SIZE*3
    add ix,de
    ld b,2
.boom:
    push bc
    ld de,O_SIZE
    add iy,de
    call blast
    ld de,E_SIZE
    add ix,de
    pop bc
    djnz .boom
    ret
body: dw 0
where3:
    ld l,(ix+E_X)
    ld h,(ix+E_X+1)
    ld (px),hl
    ld l,(ix+E_Z)
    ld h,(ix+E_Z+1)
    ld (pz),hl
    ld hl,(LIFT)           ; (the top of the pillar is higher than a byte can say)
    ld e,(ix+E_HIGH)
    ld d,0
    add hl,de
    ret
; HL = height units. Projects and returns the size in A.
locate:
    call projectbody
    jr size
projectbody:
    add hl,hl
    add hl,hl
    ld (ph),hl
    ; One entry per drawing record. Facing, pose and lighting do not
    ; affect the projection. Compare all 7 input bytes including view
    ; and altitude. Keep the original z index for the scale and mask.
    ld a,(view)
    ld (camkey),a
    ld a,iyl
    rrca                    ; 32-byte drawing record -> 16-byte cache slot
    ld e,a
    ld d,0
    ld hl,previous
    add hl,de
    ex de,hl
    push de
    ld hl,camkey
    ld b,7
.same:
    ld a,(de)
    cp (hl)
    jr nz,.miss
    inc de
    inc hl
    djnz .same
    pop bc
    ex de,hl
    ld bc,5
    ldir
    ret
.miss:
    push ix
    call project
    pop ix
    pop de
    ld hl,camkey
    ld bc,12
    ldir
    ret
size:
    ; Exact boundaries of the nine projection bands.
    ld a,(zi)
    cp 91
    jr nc,.far
    cp 53
    jr nc,.mid
    cp 19
    ld b,8
    jr c,.done
    cp 35
    ld b,7
    jr .dec
.mid:
    cp 71
    ld b,5
    jr .dec
.far:
    cp 136
    jr nc,.last
    cp 113
    ld b,3
    jr .dec
.last:
    cp 162
    ld b,1
.dec:
    jr c,.done
    dec b
.done:
    ld a,b
    ret
figure:
    ld a,(ix+E_ON)
    ld (iy+O_ON),a
    or a
    ret z
    call where3
    call projectbody
    ; Cels share a single scale. The anchors still use the full projection.
    ld hl,(body)
    ld a,(heading)
    ld c,a
    ld a,(ix+E_FACE)
    sub c
    add a,16
    rlca
    rlca
    rlca
    and 7
    ld c,0
    ld b,(ix+E_STEP)
    cp 5
    jr c,.right
    neg
    add a,8
    inc c
    ld d,a
    ld a,b
    add a,3
    cp 6
    jr c,$+4
    sub 6
    ld b,a
    ld a,d
.right:
    ld d,a
    add a,a
    add a,d
    add a,a
    add a,b
    ld e,a
    ld d,0
    add hl,de
    ld a,c
    jp dress
plasma:
    ld a,(ix+E_ON)
    ld (iy+O_ON),a
    or a
    ret z
    call where3
    ld de,CHEST+6
    add hl,de
    call locate
    add a,a
    ld b,a
    ld a,(ix+E_T)
    rrca
    rrca
    and 1
    add a,b
    ld e,a
    ld d,0
    ld hl,DROIDS*2
    add hl,de
    xor a
    jp dress
blast:
    ld a,(ix+E_ON)
    ld (iy+O_ON),a
    or a
    ret z
    call where3
    call locate
    srl a
    ld b,a
    add a,a
    add a,b
    add a,a
    ld b,a
    ld a,(ix+E_T)
    rrca
    rrca
    and 63
    ld c,255               ; T/4/5 = frame 0..5
.five:
    inc c
    sub 5
    jr nc,.five
    ld a,c
    cp 5
    jr c,$+4
    ld a,4
    add a,b
    ld e,a
    ld d,0
    ld hl,DROIDS*2+SIZES*2
    add hl,de
    xor a
    jp dress
; HL = frame number, A = mirror. Fill the drawing record at IY.
dress:
    ld (iy+O_MIR),a
    ld de,DIR
    add hl,de
    ld l,(hl)
    ld h,0
    add hl,hl
    add hl,hl
    add hl,hl
    ld de,cels
    add hl,de
.frame:
    ld a,(hl)
    inc hl
    ld (iy+O_PTR),a
    ld a,(hl)
    inc hl
    ld (iy+O_PTR+1),a
    ld a,(hl)
    inc hl
    ld (iy+O_BANK),a
    ld a,(hl)
    inc hl
    ld (iy+O_LEN),a
    ld c,(hl)              ; anchor x
    inc hl
    ld b,(hl)              ; anchor y
    inc hl
    ld a,(hl)
    ld (iy+O_H),a
    inc hl
    ld a,(hl)
    ld (iy+O_W),a
    add a,a
    add a,a
    add a,a
    ld e,a                 ; width in pixels
    ld a,(iy+O_MIR)
    or a
    jr z,.plain
    ld a,e
    sub c
    ld c,a
.plain:
    push bc
    ld hl,(sx)
    inc hl
    inc hl
    ld a,l
    and 0fch               ; sprites sit on multiples of four
    ld l,a
    ld b,0
    bit 7,c
    jr z,$+3
    dec b
    or a
    sbc hl,bc
    pop bc
    ld (iy+O_X),l
    ld (iy+O_X+1),h
    bit 7,h
    jr nz,.off
    push hl
    ld d,0
    add hl,de
    dec hl
    call .sixteenth
    inc a
    cp 41
    jr c,$+4
    ld a,40
    ld (iy+O_C1),a
    pop hl
    call .sixteenth
    ld (iy+O_C0),a
    cp 40
    jr nc,.off
    ld hl,(sy)
    ld c,b
    ld b,0
    bit 7,c
    jr z,$+3
    dec b
    or a
    sbc hl,bc
    ld (iy+O_Y),l
    ld (iy+O_Y+1),h
    push hl
    ld e,(iy+O_H)
    ld d,0
    add hl,de
    ld de,7
    add hl,de
    call .eighth
    cp 51
    jr c,$+4
    ld a,50
    ld (iy+O_R1),a
    pop hl
    call .eighth
    ld (iy+O_R0),a
    cp (iy+O_R1)
    jr nc,.off
    ld a,(zi)
    ld e,a
    ld d,0
    ld hl,depths
    add hl,de
    ld a,(hl)
    ld (iy+O_Z),a
    ret
.off:
    ld (iy+O_ON),0
    ret
.sixteenth:
    ld a,l
    srl h
    rra
    srl h
    rra
    rrca
    rrca
    and 63
    ret
.eighth:
    bit 7,h
    ld a,0
    ret nz
    ld a,l
    srl h
    rra
    rrca
    rrca
    and 63
    ret

; ---------------------------------------------------------------- screen
present:
    call GAME+21           ; debris and bolts that are in the way come off the screen first: game.asm
    ld a,(swung)
    or a
    jr z,.still
    xor a
    ld (swung),a
    xor a
    ld (ringbox),a
    call GAME+6           ; the HUD and previous pond are about to be erased
    mark 0dah
    call SWING
    mark 0deh
    ; The long repaint must not turn into a leap on the next frame.
    ld hl,(mtime)
    ld (past),hl
    ld a,(view)
    call STARS
    call GAME+24           ; discard the previous view's water mask
    jr .wet
.still:
    ; Advance water before any dirty rectangle is composed. Fold the
    ; pond into an overlapping update, once, under all live effects.
    call GAME+24
    call spraystep
    call DRAWALL
.wet:
    ld a,(WETPEND)
    or a
    jr z,.drawn
    xor a
    ld (WETPEND),a
    ld hl,WETDIRTY
    ld a,40
    call UNBEAM
.drawn:
    call wave
    ld a,(beam)
    or a
    jr z,.quake
    cp 4
    jr nc,.fade
    cp 1
    call z,trace
    call burn
    ld hl,beam
    inc (hl)
    ld hl,STRIPS
    ld (repair),hl
    jr .quake
.fade:                     ; the burnt-out beam is wiped from the muzzle on
    ld a,9
    call mend
.quake:
    xor a
    ld (collecting),a
    ld a,(shake)
    or a
    ret z
    dec a
    ld (shake),a
    add a,a
    ld e,a
    ld d,0
    ld hl,.kick
    add hl,de
    ld e,(hl)
    inc hl
    ld d,(hl)
    fifo
    cmd 70h
    ld a,e
    out (0a0h),a
    ld a,d
    out (0a0h),a
    ret
.kick: dw 0,160,320
quench:
    ld a,(beam)
    cp 2
    jr c,.none
    push bc
    ld a,127
    call mend
    pop bc
.none:
    xor a
    ld (beam),a
    ret
mend:
    ld hl,(repair)
    call UNBEAM
    ld (repair),hl
    ret nz
    xor a
    ld (beam),a
    ret
repair: dw 0
; Project both ends once, then list the cells the beam will cross.
trace:
    ; A point-blank blocked shot has no two-pixel steps. Never
    ; reissue the previous shot's pieces with this shot's repair list.
    xor a
    ld (npiece),a
    ld (seen),a
    ld hl,gun
    call .point
    call .deep
    ld (dfrom),a
    ld hl,(sx)
    ld (ax0),hl
    ld (from),hl
    ld hl,(sy)
    ld (ay0),hl
    ld (from+2),hl
    ld hl,end
    call .point
    call .deep
    ld (dto),a
    ld hl,(sx)
    ld (ax1),hl
    ld (to),hl
    ld hl,(sy)
    ld (ay1),hl
    ld (to+2),hl
    ld a,(from+3)          ; an end above the screen: no beam at all
    or h
    rla
    jr nc,.inside
    ld a,255
    ld (STRIPS),a
    xor a
    ld (npiece),a
    ld (seen),a
    ret
.inside:
    call SIGHT
    ld a,(npiece)
    or a
    jr nz,.visible
    ld a,255
    ld (STRIPS),a
    xor a
    ld (seen),a
    ret
.visible:
    ; Clip the flashes independently. A blocked tip leaves a compact
    ; core instead of drawing a long ray across the edge of a wall.
    ld a,(seen)
    rra
    ld hl,from
    ld a,(dfrom)
    call c,.flare
    ld (muzzleSize),a
    ld a,(seen)
    and 2
    ld hl,to
    ld a,(dto)
    call nz,.flare
    ld (hitSize),a
    ; left to right
    ld de,(ax0)
    or a
    ld hl,(ax1)
    sbc hl,de
    jp p,.ordered
    ld hl,(ax1)
    ld (ax0),hl
    ld (ax1),de
    ld hl,(ay0)
    ld de,(ay1)
    ld (ay1),hl
    ld (ay0),de
.ordered:
    ; the sheath reaches two pixels past both ends
    ld hl,(ax0)
    dec hl
    dec hl
    bit 7,h
    jr z,$+5
    ld hl,0
    ld (ax0),hl
    ld hl,(ax1)
    inc hl
    inc hl
    ld (ax1),hl
    ; rows the whole beam can touch
    ld hl,(ay0)
    ld de,(ay1)
    or a
    sbc hl,de
    add hl,de
    jr c,$+3
    ex de,hl               ; HL upper, DE lower end
    push de
    ld de,-4
    add hl,de
    call times16
    call .row
    ld (.top+1),a
    pop hl
    ld de,4
    add hl,de
    call times16
    call .row
    cp 50
    jr c,$+4
    ld a,49
    ld (.end+1),a
    ; slope: |dy|*256/dx sixteenths of a line per 16 pixels
    ld hl,(ay1)
    ld de,(ay0)
    or a
    sbc hl,de
    ld a,h
    ld (.down+1),a
    bit 7,h
    call nz,negate
    push hl
    ld hl,(ax1)
    ld de,(ax0)
    or a
    sbc hl,de
    ld b,h
    ld c,l
    pop de
    ld hl,0
    ld (.slope+1),hl
    ld a,b
    or a
    jr nz,.divide
    ld a,c
    cp 16
    ld a,1
    jr c,.steep            ; under two columns wide: take every row
.divide:
    ld a,d                 ; remainder starts as the bits above |dy|<<8
    ld d,e
    ld e,0
    ld l,a
    ld h,0
    ld a,16
.bit:
    sla e
    rl d
    adc hl,hl
    or a
    sbc hl,bc
    jr nc,.one
    add hl,bc
    jr .bits
.one:
    inc e
.bits:
    dec a
    jr nz,.bit
    ex de,hl
.down:
    ld a,0
    rla
    call c,negate
    ld (.slope+1),hl
    xor a
.steep:
    ld (.all+1),a
    ; height where the first column starts
    ld de,(.slope+1)
    dup 4
    sra d
    rr e
    edup
    ; a steep beam covers several lines inside one pixel column
    ld h,d
    ld l,e
    bit 7,h
    call nz,negate
    ld a,h
    or a
    jr nz,.steeper
    ld a,l
    cp 16
    jr c,.gentle
.steeper:                  ; and there the sheath lies to the sides, up to a column over
    add hl,hl
    add hl,hl
.gentle:
    ld bc,72
    add hl,bc
    ld (.wide1+1),hl
    call negate
    ld (.wide2+1),hl
    ld hl,(ay0)
    call times16
    ld a,(ax0)
    and 15
    jr z,.begin
    ld b,a
.back:
    or a
    sbc hl,de
    djnz .back
.begin:
    ld (.y+1),hl
    ld hl,(ax0)
    call column16
    ld c,a
    ld hl,(ax1)
    call column16
    sub c
    inc a
    ld b,a
    ld ix,STRIPS
.col:
    push bc
    ld a,c
    cp 40
    jp nc,.next
.y: ld hl,0
    ld d,h
    ld e,l
.slope:
    ld bc,0
    add hl,bc
    ld (.y+1),hl
    ld a,b
    rla
    jr nc,$+3
    ex de,hl               ; DE upper, HL lower
.wide1:
    ld bc,64
    add hl,bc
    call .row
.end:
    ld b,0
    cp b
    jr c,$+3
    ld a,b
    ld (.low+1),a
    ex de,hl
.wide2:
    ld bc,-64
    add hl,bc
    call .row
.top:
    ld b,0
    cp b
    jr nc,$+3
    ld a,b
    ld b,a
.all:
    ld a,0
    or a
    jr z,.low
    ld a,(.top+1)
    ld b,a
    ld a,(.end+1)
    jr .count
.low:
    ld a,0
.count:
    sub b
    jr c,.next
    inc a
    ld d,a
    pop hl
    push hl
    ld c,l                 ; column number, from the stack
.split:
    ld (ix+0),c
    ld (ix+1),b
    ld a,d
    cp 17
    jr c,.short
    ld (ix+2),16
    ld a,b
    add a,16
    ld b,a
    ld a,d
    sub 16
    ld d,a
    inc ix
    inc ix
    inc ix
    jr .split
.short:
    ld (ix+2),a
    inc ix
    inc ix
    inc ix
.next:
    pop bc
    inc c
    dec b
    jp nz,.col
    ld a,(seen)
    rra
    ld hl,from
    call c,.patch
    ld a,(seen)
    and 2
    ld hl,to
    call nz,.patch
    ld (ix+0),255
    ret
.flare:
    ld (.depth+1),a
    ld e,(hl)
    inc hl
    ld d,(hl)
    inc hl
    ld a,(hl)
    inc hl
    ld h,(hl)
    ld l,a
    ex de,hl
    ld ix,.edges
    ld c,4
.probe:
    push bc
    push hl
    push de
    ld b,(ix+0)
    ld c,(ix+1)
    add hl,bc
    ex de,hl
    ld b,(ix+2)
    ld c,(ix+3)
    add hl,bc
    ex de,hl
.depth: ld b,0
    call covered
    pop de
    pop hl
    pop bc
    ld a,3
    ret nz
    inc ix
    inc ix
    inc ix
    inc ix
    dec c
    jr nz,.probe
    ld a,13
    ret
.edges: db 0,0,255,245, 0,0,0,11, 255,244,0,0, 0,12,0,0
.deep:
    ld a,(zi)
    ld e,a
    ld d,0
    ld hl,depths
    add hl,de
    ld a,(hl)
    ret
; Cells under a burst of +-15 pixels around the point at HL.
.patch:
    ld e,(hl)
    inc hl
    ld d,(hl)
    inc hl
    ld a,(hl)
    inc hl
    ld h,(hl)
    ld l,a
    push de
    ld de,-15
    add hl,de
    push hl
    call times16
    call .row
    ld b,a
    pop hl
    ld de,30
    add hl,de
    call times16
    call .row
    cp 50
    jr c,$+4
    ld a,49
    sub b
    inc a
    ld c,a                 ; B first row, C rows
    pop hl
    push bc
    ld de,-15
    add hl,de
    jr c,$+5
    ld hl,0
    push hl
    call column16
    ld d,a
    pop hl
    ld bc,30
    add hl,bc
    call column16
    ld e,a
    pop bc
.cells:
    ld a,d
    cp 40
    ret nc
    ld iy,STRIPS
.seek:
    ld a,iyl
    cp ixl
    jr z,.append
    ld a,(iy+0)
    cp d
    jr nz,.again
    ld a,(iy+1)
    add a,(iy+2)
    ld l,a
    ld a,b
    add a,c
    cp l
    jr nc,$+3
    ld a,l
    ld l,a
    ld a,b
    cp (iy+1)
    jr c,$+5
    ld a,(iy+1)
    ld h,a
    ld a,l
    sub h
    cp 17
    jr nc,.again
    ld (iy+1),h
    ld (iy+2),a
    jr .advance
.again:
    inc iy
    inc iy
    inc iy
    jr .seek
.append:
    ld (ix+0),d
    ld (ix+1),b
    ld (ix+2),c
    inc ix
    inc ix
    inc ix
.advance:
    inc d
    ld a,e
    cp d
    jr nc,.cells
    ret
.row:                      ; sixteenths of a line -> tile row
    bit 7,h
    ld a,0
    ret nz
    add hl,hl
    ld a,h
    ret
.point:
    ld e,(hl)
    inc hl
    ld d,(hl)
    inc hl
    ld (px),de
    ld e,(hl)
    inc hl
    ld d,(hl)
    inc hl
    ld (pz),de
    ld a,(hl)
    inc hl
    ld h,(hl)
    ld l,a
    add hl,hl
    add hl,hl
    ld (ph),hl
    jp project
times16:
    add hl,hl
    add hl,hl
    add hl,hl
    add hl,hl
    ret
column16:
    ld a,l
    srl h
    rra
    srl h
    rra
    rrca
    rrca
    and 63
    ret
ax0: dw 0
ay0: dw 0
ax1: dw 0
ay1: dw 0
; The controller draws the laser itself: a white core in a black sheath that
; thins and breaks up over three frames.
burn:
    ld a,13
    call charge
    ld a,(beam)
    dec a
    add a,a
    add a,a
    add a,a
    add a,a
    ld e,a
    ld d,0
    ld hl,beams
    add hl,de
    ld b,5
.line:
    push bc
    ld c,(hl)              ; offset
    inc hl
    ld e,(hl)              ; pattern
    inc hl
    ld d,e
    ld a,(hl)
    inc hl
    push hl
    or a
    call nz,lines
    pop hl
    pop bc
    djnz .line
    ; star bursts at the muzzle and where it lands
    ld hl,ax0
    ld de,keep
    ld bc,8
    ldir
    ld a,(beam)
    cp 3
    jr nc,.calm
    ld b,a
    ld a,16
.size:
    sub 3
    djnz .size
    ld hl,from
    push af
    ld c,a
    ld a,(muzzleSize)
    cp c
    jr c,$+3
    ld a,c
    ld c,a
    ld a,(seen)
    rra
    ld a,c
    call c,burst
    pop af
    ld c,a
    ld a,(hitSize)
    cp c
    jr c,$+3
    ld a,c
    add a,2
    ld c,a
    ld hl,to
    ld a,(seen)
    and 2
    ld a,c
    call nz,burst
.calm:
    ld hl,keep
    ld de,ax0
    ld bc,8
    ldir
    fifo
    cmd 4ah
    par 255
    par 255
    cmd 4ch
    par 0
    par 0
    par 0
    ret
muzzleSize: db 0
hitSize: db 0
keep: ds 8
from: ds 4
to: ds 4
; A = radius, HL = point. Four strokes through it.
burst:
    ld c,a
    ld b,0
    ld e,(hl)
    inc hl
    ld d,(hl)
    inc hl
    ld a,(hl)
    inc hl
    ld h,(hl)
    ld l,a
    ld (.y+1),hl
    ld (.x+1),de
    ; A flash extends farther than the beam. Omit only a flash
    ; whose radius crosses the display edge, keeping the visible ray.
    or a
    sbc hl,bc
    ret c
    add hl,bc
    add hl,bc
    ld a,h
    or a
    jr z,.yok
    ld a,l
    cp 144
    ret nc
.yok:
    ld hl,-640
    add hl,de
    add hl,bc
    ret c
    ld h,d
    ld l,e
    or a
    sbc hl,bc
    ret c
    ld h,b
    ld l,b
    call .stroke           ; dx = r, dy = 0
    ld h,b
    ld l,c
    srl l
    push bc
    ld b,0
    call .stroke           ; dx = r, dy = r/2
    call negate
    call .stroke
    pop bc
    push bc
    ld h,0
    ld l,c
    ld a,c
    srl a
    srl a
    ld c,a
    call .stroke           ; steep
    pop bc
    ret
; BC = half width, HL = half height (signed)
.stroke:
    push bc
    push hl
    ex de,hl
.y: ld hl,0
    push hl
    or a
    sbc hl,de
    ld (ay0),hl
    pop hl
    add hl,de
    ld (ay1),hl
.x: ld hl,0
    push hl
    or a
    sbc hl,bc
    ld (ax0),hl
    pop hl
    add hl,bc
    ld (ax1),hl
    ld c,0
    ld e,255
    ld a,23h
    call line
    pop hl
    pop bc
    ret
; offset, dash pattern, GDC write command
beams:
    db -2,255,22h, 2,255,22h, -1,255,23h, 1,255,23h, 0,255,23h, 0
    db -2,255,22h, 2,255,22h, -1,0eeh,20h, 1,0bbh,20h, 0,255,23h, 0
    db -1,255,22h, 1,255,22h, 0,0cch,20h, 0,0,0, 0,0,0, 0
; A = write command, C = offset, E = pattern.
line:
    ld b,a
    fifo
    ld a,b
    out (0a1h),a
    cmd 78h
    ld a,e
    out (0a0h),a
    out (0a0h),a
    ld a,c
    ld (.off+1),a
    ld hl,(ax1)
    ld de,(ax0)
    or a
    sbc hl,de
    ld b,h
    ld c,l                 ; BC = dx >= 0
    ld hl,(ay1)
    ld de,(ay0)
    or a
    sbc hl,de              ; HL = dy
    ld a,h
    ld (.sign+1),a
    bit 7,h
    call nz,negate
    ; octants: 0 steep down, 1 flat down, 2 flat up, 3 steep up
    push hl
    or a
    sbc hl,bc
    pop hl
    jr c,.flat
    jr z,.flat
    ld a,(.sign+1)
    rla
    ld a,8
    jr nc,$+4
    ld a,11
    ld d,b
    ld e,c                 ; minor = dx, major = dy
    ex af,af'
    xor a
    jr .known
.flat:
    ld a,(.sign+1)
    rla
    ld a,9
    jr nc,$+4
    ld a,10
    ex de,hl               ; minor = dy
    ld h,b
    ld l,c                 ; major = dx
    ex af,af'
    ld a,1
.known:
    ld (.axis+1),a
    ld a,h
    or l
    ret z
    ld (major),hl
    ld (minor),de
    ; start, offset across the beam
    ld a,(.off+1)
    ld e,a
    rla
    sbc a,a
    ld d,a
    ld hl,(ay0)
    ld bc,(ax0)
.axis:
    ld a,0
    or a
    jr nz,.sideways
    ld h,b
    ld l,c
    add hl,de
    ld b,h
    ld c,l
    ld hl,(ay0)
    jr .placed
.sideways:
    add hl,de
.placed:
    bit 7,h
    ret nz
    ; y*40 + x/16
    add hl,hl
    add hl,hl
    add hl,hl
    ld d,h
    ld e,l
    add hl,hl
    add hl,hl
    add hl,de
    push bc
    ld h,h
    ld a,c
    srl b
    rra
    srl b
    rra
    rrca
    rrca
    and 63
    ld e,a
    ld d,0
    add hl,de
    pop bc
    ex de,hl
    fifo
    seekde
    ld a,c
    and 15
    add a,a
    add a,a
    add a,a
    add a,a
    out (0a0h),a
    cmd 4ch
    ex af,af'
    out (0a0h),a
    ld hl,(major)
    dec hl
    ld a,l
    out (0a0h),a
    ld a,h
    or 40h
    out (0a0h),a
    ld hl,(minor)
    add hl,hl
    push hl
    ld de,(major)
    or a
    sbc hl,de
    ld a,l
    out (0a0h),a
    ld a,h
    and 3fh
    out (0a0h),a
    or a
    sbc hl,de
    ld a,l
    out (0a0h),a
    ld a,h
    and 3fh
    out (0a0h),a
    pop hl
    ld a,l
    out (0a0h),a
    ld a,h
    out (0a0h),a
    cmd 6ch
    ret
.off: db 0,0
.sign: db 0,0
major: dw 0
minor: dw 0

; ---------------------------------------------------------------- shock wave
; An eight-sided ring that grows along the ground from every explosion. The
; GDC draws it. Each update first puts back the cells the last ring crossed.

ring:    db 0              ; age in 4 ms steps, 0 = none
ringat:  ds 5              ; x, z, height
ringbox: db 0              ; cells are waiting to be put back
rx: db 0
ry: db 0
xs: ds 10
ys: ds 10
wave:
    ld a,(ringbox)
    or a
    jr z,.clean
    xor a
    ld (ringbox),a
    ld hl,RSTRIP
    ld a,127
    call UNBEAM
.clean:
    ld a,(ring)
    or a
    ret z
    ld hl,collecting
    ld (hl),0
    ld hl,dt8
    add a,(hl)
    ld (ring),a
    cp 62
    jr c,.grow
    xor a
    ld (ring),a
    ret
.grow:
    ld hl,(ringat)
    ld (px),hl
    ld hl,(ringat+2)
    ld (pz),hl
    ld a,(ringat+4)
    ld l,a
    ld h,0
    add hl,hl
    add hl,hl
    ld (ph),hl
    call project
    ld a,(zi)
    ld e,a
    ld d,0
    ld hl,recip
    add hl,de
    ld d,(hl)
    ld a,(ring)
    ld e,a
    call mul8
    ld a,d
    cp 45
    jr c,$+4
    ld a,44
    ld (rx),a
    ld d,a
    ld e,154               ; the ground is seen from 37 degrees
    call mul8
    ld a,d
    ld (ry),a
    ; five columns and five rows of corner coordinates
    ld a,(rx)
    ld hl,(sx)
    ld ix,xs
    call .five
    ld a,(ry)
    ld hl,(sy)
    ld ix,ys
    call .five
    ; all of it must be on the screen
    ld hl,(xs)
    ld de,-4
    add hl,de
    bit 7,h
    ret nz
    ld hl,(xs+8)
    ld de,-635
    add hl,de
    ret c
    ld hl,(ys)
    ld de,-4
    add hl,de
    bit 7,h
    ret nz
    ld hl,(ys+8)
    ld de,-395
    add hl,de
    ret c
    ld a,(zi)
    ld e,a
    ld d,0
    ld hl,depths
    add hl,de
    ld a,(hl)
    ld (rdepth),a
    ld hl,ax0              ; the laser keeps its own line in these
    ld de,keep
    ld bc,8
    ldir
    ld hl,.sides
    ld b,8
.side:
    push bc
    ld de,ax0
    call .corner
    call .corner
    push hl
    ; Test the midpoint and both tips against the visible scene.
    ld hl,(ay0)
    ld de,(ay1)
    add hl,de
    sra h
    rr l
    ex de,hl
    ld hl,(ax0)
    ld bc,(ax1)
    add hl,bc
    srl h
    rr l
    ld a,(rdepth)
    ld b,a
    call covered
    jp nz,.hidden
    ld hl,(ax0)
    ld de,(ay0)
    ld a,(rdepth)
    ld b,a
    call covered
    jr nz,.hidden
    ld hl,(ax1)
    ld de,(ay1)
    ld a,(rdepth)
    ld b,a
    call covered
    jr nz,.hidden
    ld a,(ring)
    cp 40
    ld e,255
    jr c,$+4
    ld e,0cch              ; the fading ring breaks into dashes
    push de
    ld c,0
    ld a,21h               ; inverted pixels show on paving and in shadow alike
    call line
    pop de
    ld c,2                 ; a double line reads from across the mesa
    ld a,21h
    call line
.hidden:
    pop hl
    pop bc
    dec b
    jp nz,.side
    ld hl,keep
    ld de,ax0
    ld bc,8
    ldir
    fifo
    cmd 4ah
    par 255
    par 255
    cmd 4ch
    par 0
    par 0
    par 0
    ; remember the cells under it
    ld hl,(xs)
    dec hl
    dec hl
    call column16
    ld c,a
    ld hl,(xs+8)
    inc hl
    inc hl
    inc hl
    call column16
    sub c
    inc a
    ld b,a                 ; C first column, B columns
    ld hl,(ys)
    dec hl
    dec hl
    call .row
    ld d,a
    ld hl,(ys+8)
    inc hl
    inc hl
    inc hl
    call .row
    sub d
    inc a
    ld e,a                 ; D first row, E rows
    ld hl,RSTRIP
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
    ld a,1
    ld (ringbox),a
    ret
.row:
    ld a,l
    srl h
    rra
    rrca
    rrca
    and 63
    ret
; A = radius, HL = centre: centre-r, centre-0.7r, centre, centre+0.7r, centre+r
.five:
    ld (.r+1),a
    push hl
    ld d,a
    ld e,181
    call mul8
    ld a,d
    ld (.d+1),a
    pop hl
.r: ld a,0
    call .minus
    call .put
.d: ld a,0
    call .minus
    call .put
    ld (ix+0),l
    ld (ix+1),h
    ld a,(.d+1)
    call .plus
    ld (ix+2),e
    ld (ix+3),d
    ld a,(.r+1)
    call .plus
    ld (ix+4),e
    ld (ix+5),d
    ret
.put:
    ld (ix+0),e
    ld (ix+1),d
    inc ix
    inc ix
    ret
.minus:                    ; DE = HL - A
    ld e,a
    ld a,l
    sub e
    ld e,a
    ld a,h
    sbc a,0
    ld d,a
    ret
.plus:                     ; DE = HL + A
    add a,l
    ld e,a
    ld a,h
    adc a,0
    ld d,a
    ret
; (HL) = which x, which y. Copy that corner to (DE).
.corner:
    push hl
    ld a,(hl)
    add a,a
    ld c,a
    ld b,0
    ld hl,xs
    add hl,bc
    ldi
    ldi
    pop hl
    inc hl
    push hl
    ld a,(hl)
    add a,a
    ld c,a
    ld b,0
    ld hl,ys
    add hl,bc
    ldi
    ldi
    pop hl
    inc hl
    ret
.sides:
    db 0,2,1,1, 1,1,2,0, 2,0,3,1, 3,1,4,2
    db 0,2,1,3, 1,3,2,4, 2,4,3,3, 3,3,4,2


 ; All projected effects share the active view's depth masks.
rdepth: db 0
dfrom: db 0
dto: db 0
seen: db 3                 ; bit 0: the muzzle shows, bit 1: so does the far end
npiece: db 0
piece: ds 8*7
; Draw one beam line (A = write command, C = offset, E = pattern) piece by piece.
lines:
    ld (.a+1),a
    ld a,c
    ld (.c+1),a
    ld a,e
    ld (.e+1),a
    ld a,(npiece)
    or a
    ret z
    ld b,a
    ld hl,piece
.piece:
    push bc
    ld de,ax0
    ld bc,8
    ldir
    push hl
.c: ld c,0
.e: ld e,0
.a: ld a,0
    call line
    pop hl
    pop bc
    djnz .piece
    ret

; HL=x, DE=y, B=depth. Return NZ if the baked view masks this point.
covered:
    ld (VARS+130),hl
    ld (VARS+132),de
    ld a,b
    ld (VARS+138),a
    ld a,255
    ld (VARS+158),a
    jp HIDDEN

; Combine overlapping water and sprite repairs within a 6 by 16 cell box.

mergewet:
    ; A far actor switch has two non-adjacent runs.
    ld a,(WETSPLIT)
    or a
    ret nz
    ld a,(OBJ+5*O_SIZE)
    or a
    jr z,.try
    ld a,ixl               ; merge with the spray if it is active
    cp 5*O_SIZE
    ret nz
.try:
    ld hl,WETDIRTY
    ld c,(hl)
    ld a,(RX0)
    ld b,a
    ld a,(RW)
    add a,b
    cp c
    ret c
    ld d,a
    ld e,c
.more:
    inc e
    inc hl
    inc hl
    inc hl
    ld a,(hl)
    cp 255
    jr nz,.more
    ld a,e
    cp b
    ret c
    cp d
    jr nc,$+3
    ld a,d
    ld d,a
    ld a,b
    cp c
    jr c,$+3
    ld a,c
    ld b,a
    ld a,d
    sub b
    cp 7
    ret nc
    ld c,a
    ld a,(WETDIRTY+1)
    ld d,a
    ld a,(WETDIRTY+2)
    add a,d
    ld e,a
    ld a,(RY0)
    cp e
    ret nc
    ld h,a
    ld a,(RH)
    add a,h
    cp d
    ret c
    cp e
    jr nc,$+3
    ld a,e
    ld e,a
    ld a,h
    cp d
    jr c,$+3
    ld a,d
    ld l,a
    ld a,e
    sub l
    cp 17
    ret nc
    ld (RH),a
    ld a,l
    ld (RY0),a
    ld a,b
    ld (RX0),a
    ld a,c
    ld (RW),a
    xor a
    ld (WETPEND),a
    ret

; The spray uses spare object 5. Its position is held at the world
; contact instead of following the player as they wade away.
sprayage: db 0
spraypos: dw 0,0
spraydepth: db 0
splash:
    ld (px),hl
    ld (pz),de
    ld hl,0
    ld (ph),hl
    call project
    ld hl,(sx)
    ld (spraypos),hl
    ld hl,(sy)
    ld (spraypos+2),hl
    ld a,(zi)
    ld (spraydepth),a
    ld a,1
    ld (sprayage),a
    ret
spraystep:
    ld a,(sprayage)
    or a
    ret z
    ld iy,OBJ+5*O_SIZE
    ld (iy+O_ON),0
    cp 7
    jr c,.frame
    xor a
    ld (sprayage),a
    ret
.frame:
    ld hl,sprayage
    inc (hl)
    dec a
    add a,a
    add a,a
    add a,a
    ld e,a
    ld d,0
    ld hl,(spraypos)
    ld (sx),hl
    ld hl,(spraypos+2)
    ld (sy),hl
    ld a,(spraydepth)
    ld (zi),a
    ld hl,spraydir
    add hl,de
    xor a
    ld (iy+O_MIR),a
    ld (iy+O_ON),1
    call dress.frame
    inc (iy+O_Z)
    ret
