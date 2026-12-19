GAME equ 0
    include "defs.inc"
    org 100h
    di
    ld sp,0cff0h
    ld hl,(6)
    ld de,0d000h
    or a
    sbc hl,de
    jp c,0
    call screen
    ; The boot program has made its last CP/M call. It now owns
    ; the Z80 and all 64 KiB until reset. The disk is read only.
    mark 0d6h
    ld b,6
    ld hl,6005h
    call tracks
    ld b,3
    ld hl,0d00bh
    call tracks
    mark 0d5h
    ld hl,copy
    ld de,0c800h
    ld bc,last-copy
    ldir
    jp 0c800h
tracks:
    push bc
    push hl
    ld a,l
    ld bc,0801h
    call begin
    call finish
    pop hl
    pop bc
    inc l
    ld a,h
    add a,16
    ld h,a
    djnz tracks
    ret
sound: ret
seektime equ sound
xfertime equ sound
    include "drive.inc"
    module mesh
    include "motor.inc"
    endmodule
screen:
    fifo
    cmd 0ch
    cmd 47h
    par 80
    cmd 4bh
    par 0
    par 0
    par 0
    cmd 46h
    par 0
    fifo
    cmd 70h
    par 0
    par 0
    par 0
    par 59h
    par 0
    par 0
    par 0
    par 0
    fifo
    cmd 49h
    par 0
    par 0
    par 0
    cmd 4ah
    par 255
    par 255
    fifo
    cmd 4ch                ; one command clears all 16K words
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
    fifo
    cmd 6bh
    ret
copy:
    disp 0c800h
    ld hl,06000h
    ld de,100h
    call dzx0
    jp 100h
dzx0:
    ld bc,0ffffh
    push bc
    inc bc
    ld a,80h
.literals:
    call .elias
    ldir
    add a,a
    jr c,.new
    call .elias
.copy:
    ex (sp),hl
    push hl
    add hl,de
    ldir
    pop hl
    ex (sp),hl
    add a,a
    jr nc,.literals
.new:
    pop bc
    ld c,0feh
    call .loop
    inc c
    ret z
    ld b,c
    ld c,(hl)
    inc hl
    rr b
    rr c
    push bc
    ld bc,1
    call nc,.back
    inc bc
    jr .copy
.elias:
    inc c
.loop:
    add a,a
    jr nz,.skip
    ld a,(hl)
    inc hl
    rla
.skip:
    ret c
.back:
    add a,a
    rl c
    rl b
    jr .loop

    ent
last:
    assert last<=0900h
