"""Coefficient, lighting and shoreline tables for the Z80 shallow-water patch.

No wave animations are stored here. The current and previous surface are both
computed at run time. Each 4 x 2 screen cell is shaded from its four corners.
"""
import sys, json
from pathlib import Path
import numpy as np
import dmv, scene
from scene import BUILD


def water(k):
    mat = scene.material(k, 3)
    m = (mat == 4) & ~scene.shore(mat)
    y, x = np.nonzero(m)
    x0, x1 = x.min()//8, x.max()//8+1
    y0, y1 = y.min(), y.max()+1
    a = np.packbits(m[y0:y1, 8*x0:8*x1], axis=1, bitorder='little').T
    a = np.pad(a, ((3,3),(16,16)))
    assert x0>=3 and x1<=77 and y0>=16 and y1<=384
    return int(x0-3), int(y0-16), *a.shape, a.tobytes(), m


def tables():
    a=np.arange(256,dtype='u1').view('i1').astype(float)
    # c^2 dt^2 / dx^2 = 0.4. The signed sum fits because |h| <= 25.
    avg=np.rint(a*.4)
    damp=np.clip(np.sign(a)*np.floor(abs(a)*.945+.15),-25,25)
    # Two-bit slope classes. Neutral pixels retain the original surface.
    tone=np.select([a<=-3, a>=4, a>=2],[1,3,2],0)
    yield 'mean5',avg
    yield 'decay',damp
    yield 'light0',tone
    yield 'light1',tone*16
    # Bilinear interpolation with complementary screening on the two scanlines.
    # Even columns give the low nibble of the address, odd columns the high.
    for side in range(2):
        z=np.array([0.,-1.6,.85,1.90])
        i=np.arange(256)
        p,q=z[i&3],z[(i>>2)&3]
        r,s=z[(i>>4)&3],z[(i>>6)&3]
        if side: p,q,r,s=r,s,p,q
        for y in (1,0):
            ink=np.zeros(256,int)
            hit=np.zeros(256,int)
            for x in range(4):
                u=(x+.5)/4
                v=(y+.5)/2
                lum=(1-v)*((1-u)*p+u*r)+v*((1-u)*q+u*s)
                threshold=(.24,.58,.32,.75)[(x+2*side+3*y)%4]
                bit=1<<(x+4*side)
                ink[lum>=threshold]|=bit
                hit[abs(lum)>=threshold]|=bit
            yield f'ink{side}{y}',ink
            yield f'hit{side}{y}',hit


def bake():
    def db(data):
        return ''.join('    db '+','.join(str(int(v)&255) for v in data[i:i+32])+'\n' for i in range(0,len(data),32))
    t='vtab:\n'+''.join(f'    dw pv{k}\n' for k in range(scene.VIEWS))
    masks=np.zeros((scene.VIEWS,400,640),bool)
    report=[]
    for k in range(scene.VIEWS):
        x,y,w,h,bits,m=water(k)
        z=dmv.zx0(bits)
        assert h<256 and w<=40
        t+=f'pv{k}:\n    db {x}\n    dw {y}\n    db {w},{h}\n'+db(z)
        masks[k]=m
        report.append(dict(view=k,x=x*8,y=y,columns=w,lines=h,packed=len(z)))
    most=max(r['columns']*r['lines'] for r in report)
    t+=f'MASKMAX equ {most}\n    align 256\n'
    for name,table in tables():
        assert len(table)==256
        t+=name+':\n'+db(table)
    (BUILD/'pond.inc').write_text(t)
    np.save(BUILD/'pondmask.npy',np.packbits(masks,axis=2))
    (BUILD/'pond.json').write_text(json.dumps(report,indent=1))
    (BUILD/'pondsize.inc').write_text('RBW equ 7\nRBH equ 28\n')
    print('shorelines',sum(r['packed'] for r in report),'max mask',most)


def masks():
    return np.unpackbits(np.load(BUILD/'pondmask.npy'),axis=2).astype(bool)


if __name__=='__main__': bake()

