; Read-only 8272 + DMA channel 3. Drive A, original boot disk. No BIOS or bank switch.
; A = F3 track with bit 7 selecting the second half for a tail.
; H = destination page, B = sectors, C = first sector.
begin:
    ld l,a
    mark 0b1h
    ld a,h
    ld (page+1),a
    ld a,l
    and 127
    ld e,0
    cp 40
    jr c,.head
    sub 40
    ld e,1
.head:
    ld (seek+2),a
    ld (request+2),a
    ld a,e
    ld (request+3),a
    add a,a
    add a,a
    ld (seek+1),a
    ld (request+1),a
    ld a,c
    ld (request+4),a
    add a,b
    dec a
    ld (request+6),a
    ld a,b
    add a,a
    dec a
    ld (amount+1),a
    ld a,3
    ld (tries),a
retry:
    call mesh.motor
    ld hl,specify
    ld b,6
    call command
    ld hl,0
.poll:
    in a,(13h)
    bit 3,a
    jr nz,.seek
    ; A physical seek or motor start can outlast a sixteenth note.
    ; Sample the PIT during the wait. The bootstrap's sound is a RET.
    ld a,l
    or a
    jr nz,.tickdone
    push hl
    call sound
    pop hl
.tickdone:
    dec hl
    ld a,h
    or l
    jr nz,.poll
    jp fault
.seek:
    ld a,8
    call send
    call receive
    and 0c0h
    jp nz,fault
    call receive
    ld hl,seek+2
    cp (hl)
    jp nz,fault
    ld a,7
    out (2ah),a
    xor a
    out (2ch),a
    out (26h),a
page:
    ld a,0
    out (26h),a
    ld a,255
    out (27h),a
amount:
    ld a,0
    out (27h),a
    ld a,47h
    out (2bh),a
    ld a,3
    out (2ah),a
    ld hl,request
    ld b,9
command:
    ld a,(hl)
    call send
    inc hl
    djnz command
    ret
send:
    ld c,a
    ld d,80h
    call port
    ld a,c
    out (51h),a
    ret
receive:
    ld d,0c0h
    call port
    in a,(51h)
    ret
port:
    ld e,0
.poll:
    in a,(50h)
    and 0c0h
    cp d
    ret z
    dec e
    jr nz,.poll
    jr fault
; The DMA engine finishes even when this call is deferred by animation.
finish:
    ld hl,0
.poll:
    in a,(50h)
    and 0c0h
    cp 0c0h
    jr z,.end
    push hl
    call sound
    pop hl
    ld a,l
    or a
    jr nz,.skip
    push hl
.service:
    call sound
    pop hl
.skip:
    dec hl
    ld a,h
    or l
    jr nz,.poll
    jr fault
.end:
    ld a,7
    out (2ah),a
    call receive
    and 0c0h
    ld l,a
    call receive
    or l
    ld l,a
    call receive
    or l
    ld l,a
    ld b,4
.last:
    call receive
    djnz .last
    ld a,l
    or a
    jr z,.ok
    ld hl,tries
    dec (hl)
    jr z,fault
    call retry
    jr finish
.ok:
    mark 0b2h
    ret
fault:
    ld a,7
    out (2ah),a
    mark 0ech
    halt
    jr fault
specify: db 3,0dfh,2
seek: db 0fh,0,0
request: db 46h,0,0,0,1,2,8,2ah,255
tries: db 0

