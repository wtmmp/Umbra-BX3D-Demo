; CP/M has already handed over to this program. The native disk
; controller is shared with the small first-stage loader.
    include "drive.inc"
    include "build/packets.inc"
resident: db 255
requested: db 255
phase: db 0

; Predict the final camera. A full revolution leaves the active view
; intact. No I/O is needed even though the wire renderer is running.
loadwire:
    ld hl,PONDEX
    ld (finish.service+1),hl
    ld (dzx0.music+1),hl
    ld a,(spin)
    inc a
    cp 24
    ret z
    ld b,a
    ld a,(turn)
    inc a
    ld a,b
    jr z,.add
    neg
.add:
    ld hl,view
    add a,(hl)
    jp p,.pos
    add a,24
.pos:
    cp 24
    jr c,requestview
    sub 24
requestview:
    ld (requested),a
    ld a,255
    ld (resident),a
    ld a,1
    ld (phase),a
    call address
    inc hl
    inc hl
    ld a,(hl)
    ld bc,0401h
    bit 7,a
    jr z,$+4
    ld c,5
    ld h,090h
    jp begin

address:
    ld a,(requested)
    ld e,a
    add a,a
    add a,e
    ld e,a
    ld d,0
    ld hl,packets
    add hl,de
    ret
; Service completed disk commands between groups of wire edges.
; No wait on an unfinished track in the line drawing loop.
pump:
    ld a,(phase)
    dec a
    cp 2
    ret nc
    in a,(50h)
    and 0c0h
    cp 0c0h
    ret nz
advance:
    call finish
    call address
    ld a,(phase)
    inc a
    ld (phase),a
    cp 2
    jr z,.tiles
    inc hl
    ld a,(hl)
    ld h,098h
    jr .start
.tiles:
    ld a,(hl)
    ld h,high TILES
.start:
    ld bc,0801h
    jp begin
getview:
    ld a,(view)
    ld hl,resident
    cp (hl)
    jr z,.reset
    ld hl,requested
    cp (hl)
    jr z,.valid
    ; The operator stopped or redirected an orbit. Retire the one
    ; outstanding command, then fetch the actual destination.
    ld a,(phase)
    or a
    call nz,finish
    ld a,(view)
    call requestview
.valid:
    ld a,(phase)
    cp 1
    call z,advance
    ; The prefix is verified. Expand into the final 4352 bytes while
    ; either the tile library or the column data travels by DMA.
    ld hl,09000h
    ld de,LBUF
    ld bc,2048
    ldir
    ld hl,LBUF
    ld de,MASKS
    call dzx0
    ld a,(phase)
    cp 2
    call z,advance
    call finish
    call stage.index
    ld a,(view)
    ld (resident),a
    xor a
    ld (phase),a
.reset:
    xor a
    ld (RBOX),a
    ld (POKES),a
    ld (WETSPLIT),a
    ld (WETPEND),a
    jp cel.prepare

