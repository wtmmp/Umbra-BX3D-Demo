; A real drive can be stopped after a long stretch at a fixed angle.
; Wait for ready. A change of ready can leave an earlier interrupt
; pending, which must not be taken as completion of a new seek.
motor:
    xor a
    out (14h),a
    ld hl,0
.wait:
    in a,(13h)
    bit 2,a
    jr nz,.ready
    ; A physical seek or motor start can outlast a sixteenth note.
    ; Account for 256 polls at a time. The bootstrap's sound is a RET.
    ld a,l
    or a
    jr nz,.tickdone
    push hl
    call seektime
    pop hl
.tickdone:
    dec hl
    ld a,h
    or l
    jr nz,.wait
    jp fault
.ready:
    bit 3,a
    ret z
    ld a,8
    call send
    call receive
    cp 80h
    ret z
    call receive
    jr .wait
