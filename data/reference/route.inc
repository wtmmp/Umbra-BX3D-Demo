    go -54,12,0          ; to the hut's east doorway
    go -87,12,4          ; inside: now the droids step out, in front of the windows
    go -87,-1,96          ; at the near wall's window: stand and shoot out through it
    go -87,12,0
    go -54,12,4          ; out again
    go -44,-16,0          ; round the dais
    go -26,-40,0
    go 4,-46,0
    go 30,-40,0
climb0:
    go 50,-25,9          ; CLIMB: a jump's length out from the first slab, on its own side
    go 56,-6,9          ; slab 1
    go 40,8,9          ; slab 2
    go 40,29,26          ; the third slab: the camera comes round
    go 40,29,9          ; slab 3
    go 57,42,9          ; slab 4
    go 78,37,9          ; slab 5
    go 86,17,9          ; slab 6
    go 77,-2,9          ; slab 7
    go 56,-6,9          ; slab 8
    go 40,8,9          ; slab 9
    go 62,18,56          ; the very top of the pillar: a look round
    go 69,13,1          ; and off
    go 109,-16,56          ; into the pond
    go 126,-2,0          ; wading; then still, and the rings die away
    go 106,-34,0
    go 94,-24,130          ; the camera comes back
    go 124,-16,1          ; a hop in the water
    go 102,-4,0
    go 92,-38,0          ; leave the water
    go 51,-56,0          ; clear the stair
    go 12,-39,0          ; back into cover
    dw 8000h
stage:
    dw 63754,64389
    dw 63099,64430
