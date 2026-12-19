"""Pack the scene art into independently loadable angle records for the base DMV."""
from pathlib import Path
import sys,struct,pickle,json,re
import os
os.environ['OPENBLAS_NUM_THREADS']='1'
import numpy as np
R=Path(__file__).resolve().parent
B=R/'build'
S=R/'data/reference'
sys.path.insert(0,str(R))
import codec,scene,pond,sprites,spray,dmv
dmv.BUILD=B
sys.path.insert(0,str(R))
def word(n): return struct.pack('<H',n)
def getword(a,p):return struct.unpack_from('<H',a,p)[0]
def db(data):
    return ''.join('    db '+','.join(str(int(v)&255) for v in data[i:i+32])+'\n' for i in range(0,len(data),32))
def backgrounds():
    import layers,stars,atlas
    shown=[]; report=[]; water=[]
    for k in range(24):
        lum,T=scene.view(k)
        mat=scene.material(k)
        pic=scene.dither(scene.ink(lum,T))
        pic[scene.shore(mat)]=1
        shown.append(pic)
        water.append(pond.water(k)[-1])
    water=np.array(water); np.save(B/'pondmask.npy',np.packbits(water,axis=2))
    shown=np.array(shown)
    np.save(B/'shown.npy',shown)
    stars.bake()
    starofs=[int(x) for x in re.findall(r'stardata\+(\d+)',(B/'stars.inc').read_text())]
    stars=(B/'stars.bin').read_bytes()
    for k in range(24):
        raw=bytearray()
        rows,masks=layers.layers(k)
        assert len(masks)<=352
        cols=[[] for i in range(40)]
        for c,y,z,l,r in rows:
            assert 112<=z<240,(k,c,y,z)
            cols[c].append((y,z-112,l,r))
        raw+=b''.join(int(m).to_bytes(8,'little') for m in masks).ljust(3072,b'\0')
        protected=atlas.contour(scene.view(k)[1],scene.material(k))
        pic=codec.tiles(shown[k])
        idx=np.zeros((50,80),dtype='u1')
        t=np.zeros_like(pic)
        for x in (0,40):
            v=pic[:,x:x+40].reshape(-1,8)
            lib,ii,_=atlas.library(v,protected[:,x:x+40])
            raw+=lib.tobytes().ljust(2048,b'\0')
            idx[:,x:x+40]=ii.reshape(50,40)
            t[:,x:x+40]=lib[ii].reshape(50,40,8)
        rev=codec.bitsof(t.reshape(-1,8)).reshape(50,80,8,8).transpose(0,2,1,3).reshape(400,640)
        error=int((rev!=shown[k]).sum())
        shown[k]=rev
        base=len(raw)
        assert base==7168
        raw+=bytes(86)
        # Put easy-to-compress columns inside the ZX0 prefix.
        chunks=[]
        for c,col in enumerate(cols):
            use=[int(y) for y in np.nonzero(pic[:,2*c:2*c+2].any((1,2)))[0]]+[v[0] for v in col]
            if not use:continue
            y=min(use);h=max(use)-y+1
            start=len(raw)
            raw+=bytes([y,h])+idx[y:y+h,c*2:c*2+2].tobytes()
            for i,d,l,r in col:
                if l==r==1:raw+=bytes([i*4,d|128])
                else:raw+=bytes([i*4+2*(l>>8)+(r>>8),d,l&255,r&255])
            raw.append(255)
            block=bytes(raw[start:])
            del raw[start:]
            chunks.append((c,block))
        import zlib
        for c,block in sorted(chunks,key=lambda t:(len(zlib.compress(t[1]))-10)/len(t[1])):
            raw[base+6+c*2:base+8+c*2]=word(len(raw))
            raw+=block
        raw[base:base+2]=word(len(raw))
        raw+=stars[starofs[k]:starofs[k]+1+3*stars[starofs[k]]]
        # A list of vertical runs for each byte column, including quiet padding.
        y,x=np.nonzero(water[k])
        x0,x1=x.min()//8-3,x.max()//8+4
        y0,y1=y.min()-16,y.max()+17
        mat=np.packbits(water[k,y0:y1,8*x0:8*x1],axis=1,bitorder='little').T
        assert mat.shape[1]<255
        raw[base+2:base+4]=word(len(raw))
        raw+=bytes([x0])+word(y0)+bytes(mat.shape)
        at=len(raw); raw+=bytes(len(mat)*2)
        for i,col in enumerate(mat):
            raw[at+i*2:at+i*2+2]=word(len(raw))
            j=0
            while j<len(col):
                end=j+1
                while end<len(col) and col[end]==col[j]:end+=1
                raw+=bytes([end,col[j]])
                j=end
        (B/f'plane{k}.bin').write_bytes(raw)
        report.append(dict(k=k,body=len(raw)-base,masks=len(masks),layers=len(rows),error=error))
        print(report[-1],flush=True)
    np.save(B/'shown.npy',shown)
    (B/'angles.json').write_text(json.dumps(report,indent=1))
    print('view ranges',[(n,min(i[n] for i in report),max(i[n] for i in report),sum(i[n] for i in report)) for n in ('body','layers','masks','error')])

def terrain():
    import terrain as full
    # Index 4x4 tiles. All walls, water, ledges, stairs and windows are exact.
    # Approximate ordinary hills by 2x2 samples. Keep special tiles at full res.
    g=full.heights()
    lookup=bytearray()
    # 2x2 indirection with a special record for mixed squares.
    small=g.reshape(64,2,64,2).transpose(0,2,1,3).reshape(-1,4)
    tags=np.where((small>0)&(small<200),1,small)
    # Columns outside the mesa are uniformly blocked. A row stores only its useful span.
    restored=np.full_like(g,254)
    row=bytearray(128)
    for y in range(64):
        cells=small[64*y:64*y+64]; tg=tags[64*y:64*y+64]
        xx=np.where((tg!=254).any(axis=1))[0]
        row[2*y:2*y+2]=word(len(lookup))
        if not len(xx): lookup+=bytes([0,0]);continue
        start,end=int(xx[0]),int(xx[-1])+1
        buf=bytearray([start,end])+bytearray(end-start)
        for x in range(start,end):
            v=cells[x]
            if (v==v[0]).all() and (v[0]<150 or v[0]>=200):
                t=int(v[0])
            elif (tg[x]==1).all() and np.ptp(v)<=12:
                t=int(np.rint(v.mean()))
            else:
                t=150+(len(buf)-2-(end-start))//4
                assert t<200
                buf+=v.tobytes()
            buf[2+x-start]=t
            restored[y*2:y*2+2,x*2:x*2+2]=v.reshape(2,2) if 150<=t<200 else t
        lookup+=buf
    (B/'ground64.bin').write_bytes(row+lookup)
    assert np.array_equal(np.where((restored>0)&(restored<200),1,restored),np.where((g>0)&(g<200),1,g))
    np.save(B/'heights.npy',restored)
    print('heightfield',len(row+lookup),'max error',abs(g.astype(int)-restored).max())
    # Eliminate all 19 pages of product tables. Coefficients are 8-bit plus identity.
    s=(S/'tables.inc').read_text()
    coeff=[int(x) for x in s.split('factors: dw ')[1].splitlines()[0].split(',')]
    v=np.array([int(n) for n in re.findall(r'\d+',s.split('views:\n')[1].split('headings:')[0])]).reshape(-1,2)
    for pair in v:
        value=coeff[(pair[0]-64)//2]
        pair[0]=value&255
        if value==256:pair[1]|=1
    s=s[:s.index('COSPAGE')]+'views:\n'+db(v.ravel())+'headings:\n'+s.split('headings:\n')[1].split('FACTORS')[0]+f'COSPAGE equ {coeff[0]}\nSINPAGE equ {coeff[1]}\n    align 256\nsquares:'+s.split('squares:')[1]
    z=(190+np.arange(256)+.5)*32/204.8
    s=s.split('recip:\n')[0]+'recip:\n'+db(np.rint(scene.FOCAL*10/z))+'vrecip:\n'+db(np.rint(scene.FY*10/z))+'depths:\n'+s.split('depths:\n')[1]
    (B/'tables.inc').write_text(s.replace('DROIDS equ 270','DROIDS equ 30').replace('SHADES equ 588','SHADES equ 108'))
    for name,items in [('waves',list(pond.tables())[:8]),('lastwaves',list(pond.tables())[8:])]:
        (B/(name+'.inc')).write_text('    align 256\n'+''.join(f'{n}:\n'+db(v) for n,v in items))

if __name__=='__main__':
    terrain()
    backgrounds()

