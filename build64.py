"""Build the unexpanded 64K edition of Orbit on a single bootable NCR F3 floppy."""
from pathlib import Path
import sys
# Windows spawn inherits the search path modified by other DMV tools.
sys.path.insert(0,str(Path(__file__).resolve().parent))
from assets import *
import hashlib,subprocess,shutil,os
import native_disk
def actors():
    # Bake from the master SDF for this camera. Each index
    # expands to both a keep mask and its ink. No per-pixel approximation.
    import poses
    if '--art' in sys.argv or not (B/'frames.pkl').exists():
        src=poses.raster(poses.bake())
    else:
        src=pickle.load(open(B/'frames.pkl','rb'))
    keys=sprites.order()
    anim=[[0,1,2,3,4,5],[0,1,1,0,4,4]]
    def frame(k):
        if type(k[0])==int:return (k[0],4,k[2],anim[k[0]][k[3]])
        if k[0]=='boom':return ('boom',4,k[2])
        if k[0]=='orb':return ('orb',4,k[2])
        return ('shade',(k[1]//3)*3)
    chosen=[frame(k) for k in keys if type(k[0])!=int or k[1]==4]
    unique=list(dict.fromkeys(chosen))
    t=db([unique.index(k) for k in chosen])+'cels:\n'
    data=bytearray()
    frames={}
    rawsize=0
    from collections import Counter
    source={}
    totals=Counter()
    usage={}
    for k in unique+[('spray',i) for i in range(6)]:
        frames[k]=spray.frame(k[1]) if k[0]=='spray' else src[k]
        head,raw=sprites.cut(*frames[k]);rawsize+=len(raw)
        assert head[2]<=127 and head[3]<=12, "relative clipping bounds"
        j=0; spans=[]; count=Counter()
        while j<len(raw):
            top=raw[j];j+=1
            if top==255:spans.append(None);continue
            h=raw[j];j+=1
            pairs=[raw[q:q+2] for q in range(j,j+2*h,2)]
            count.update(pairs);spans.append((top,pairs));j+=2*h
        source[k]=head,spans
        usage[k]=count
        totals.update(count.keys())
    # Hold as many pairs in the permanent part of each table as possible.
    # Reserve a shared suffix big enough for the busiest effect.
    for n in range(255,160,-1):
        common=[p for p,v in totals.most_common(n)]
        if all(len(set(v)-set(common))<=256-n for v in usage.values()):break
    print('common',n,'suffix',sum(len(set(v)-set(common)) for v in usage.values()))
    for k,(head,spans) in source.items():
        if k==('spray',0):t+='spraydir:\n'
        custom=[p for p in usage[k] if p not in common]
        table=common+custom
        assert len(table)<=256
        t+=f'    dw pixeldata+{len(data)}\n'+db([0,len(custom),*head])
        data+=bytes(p[0] for p in custom)+bytes(p[1] for p in custom)
        # Last span in a column carries its terminator in the high bit.
        last=True
        for j,span in enumerate(spans):
            if span is None:
                if last:data.append(255)
                last=True
                continue
            last=False
            top,pairs=span
            assert top<127 and 0<len(pairs)<128
            data+=bytes([top,len(pairs)|(128 if spans[j+1] is None else 0)])+bytes(table.index(p) for p in pairs)
    (B/'book.inc').write_text(f'FIXED equ {n}\n')
    (B/'book.bin').write_bytes(b''.join(bytes(p[j] for p in common).ljust(256,b'\0') for j in range(2)))
    (B/'revbits.bin').write_bytes(bytes(int(f'{v:08b}'[::-1],2) for v in range(256)))
    (B/'reverse.bin').write_bytes(bytes(int(f'{v:08b}'[::-1],2) for v in (B/'book.bin').read_bytes()))
    t+='pixeldata:\n    incbin "build/cels.bin"\n'
    (B/'sprites.inc').write_text(t)
    (B/'cels.bin').write_bytes(data)
    pickle.dump(frames,open(B/'frames.pkl','wb'))
    print('frames',len(frames),'stored',len(data),'raw',rawsize)

import tracks
def shrink(com):
    dmv.run(dmv.ZX0,"-f","-q",B/"ORBIT.COM",B/"program.zx0",cwd=R,stdout=subprocess.DEVNULL)
    dmv.run(dmv.ASM,"--nologo","--msg=war","--raw=build/loader.bin","unpack.asm",cwd=R)
    return (B/"loader.bin").read_bytes()

def seed_bakes():
    data = R / 'data/baked'
    for path in data.iterdir():
        if path.name in ('frames.npz', 'frame_keys.json'):
            continue
        if not (B / path.name).exists():
            shutil.copyfile(path, B / path.name)
    if not (B / 'frames.pkl').exists():
        keys = json.loads((data / 'frame_keys.json').read_text())
        with np.load(data / 'frames.npz', allow_pickle=False) as archive:
            frames = {tuple(k): tuple(archive[f'f{i}_{j}'] for j in range(2)) for i, k in enumerate(keys)}
        with (B / 'frames.pkl').open('wb') as handle:
            pickle.dump(frames, handle)

def main():
    B.mkdir(exist_ok=True)
    for name in ['dist','evidence']: (R/name).mkdir(exist_ok=True)
    seed_bakes()
    for name in ('plat.inc','pondsize.inc','tune.inc'):
        (B/name).write_bytes((S/name).read_bytes())
    if '--art' in sys.argv or not (B/'wire.bin').exists():
        import wire
        wire.bake()
    if '--art' in sys.argv or not (B/'plane23.bin').exists() or not (B/'tables.inc').exists(): terrain(); backgrounds()
    route = (S/'route.inc').read_text().replace('go -87,-1,96','go -87,-1,64').replace('go 62,18,56','go 62,18,24').replace('go 109,-16,56','go 109,-16,8').replace('go 40,29,26','go 40,29,10')
    route=route.replace('go 126,-2,0','go 118,-10,0').replace('go 106,-34,0','go 106,-24,0').replace('go 94,-24,130','go 97,-24,130')
    (B/'route.inc').write_text(route)
    t=(B/'tables.inc').read_text()
    if 'previous:' not in t:
        (B/'tables.inc').write_text(t.replace('    align 256','previous: ds 124,255\n    align 256'))
    # Coalesce identical four-byte height records inside a row. The
    # native lookup and all heights remain identical.
    src=(B/'ground64.bin').read_bytes()
    body=bytearray()
    rows=bytearray()
    for i in range(64):
        rows+=word(len(body))
        s=128+getword(src,2*i)
        end=(128+getword(src,2*i+2)) if i<63 else len(src)
        n=src[s+1]-src[s]
        body+=src[s:s+2]
        cells=[src[j:j+4] for j in range(s+2+n,end,4)]
        uniq=list(dict.fromkeys(cells))
        for v in src[s+2:s+2+n]:
            body.append(150+uniq.index(cells[v-150]) if 150<=v<200 else v)
        body+=b''.join(uniq)
    (B/'map.bin').write_bytes(rows+body)
    actors()
    tracks.setup()
    (B/'layout.inc').write_text('MASKS equ 08700h\n')
    r=subprocess.run([str(dmv.ASM),'--nologo','--msg=war','--raw=build/ORBIT.COM','--sym=build/ORBIT.sym','umbra.asm'],cwd=R,capture_output=True,text=True,creationflags=dmv.NOWIN)
    sy={k:int(v,16) for k,v in re.findall(r'^([\w.]+): EQU 0x(\w+)',(B/'ORBIT.sym').read_text(),re.M)}
    print({n:hex(sy.get(n,0)) for n in 'GAME STARS SIGHT COMMON VIEWRES SPRRES WIRE PONDGO BOOK MAP DIR endcore'.split()})
    if r.returncode: raise SystemExit((r.stderr+r.stdout)[:3000])
    if r.stderr:print(r.stderr[:450])
    (B/'pondlow.inc').write_text(''.join(f'{k} equ {sy[k]}\n' for k in 'PONDGO PVIEW POKES RBOX RB LSTRIPS'.split()))
    com=(B/'ORBIT.COM').read_bytes()
    mesh=com[sy['endcore']-256:]
    assert len(mesh)-1280==sy['wireend']-sy['WIRE']<=2048
    (B/'mesh.bin').write_bytes(mesh)
    com=com[:sy['endcore']-256]
    (B/'ORBIT.COM').write_bytes(com)
    assert len(com)+256==sy['endcore']<=sy['MASKS']
    assert sy['previous']+7*16+12<=sy['squares']
    assert sy['BOOK']+512==sy['MAP']
    assert sy['headings']+24<=sy['squares']
    assert sy['lake.mh']+1<=sy['lake.mean5']
    assert sy['TILES']+4096==sy['VARS']
    packed=shrink(com)
    blob,phase=tracks.pack(mesh,(B/'program.zx0').read_bytes())
    assert len(packed)<=2048
    files={'ORBIT.COM':packed,'RESERVE.BIN':bytes(2048),'ANGLES.BIN':blob}
    raw,imd,used=dmv.boot_disk(files,'ORBIT','ORBIT64')
    imd=tracks.serialize(imd,phase)
    raw=bytearray(raw)
    assert raw[6*4096+33:6*4096+44]==b'RESERVE BIN'
    raw[6*4096+32:6*4096+64]=b'\xe5'*32
    used-=len(files.pop('RESERVE.BIN'))
    back=native_disk.extract(raw)
    assert set(back)==set(files) and all(back[n][:len(f)]==f for n,f in files.items())
    (B/'angles.bin').write_bytes(back['ANGLES.BIN'])
    assert len(raw)==327680 and used<=311296
    filename = 'ORBIT64C.IMD' if os.environ.get('DMV_SYSTEM_IMAGE') else 'ORBIT64C-DATA.IMD'
    (R/'dist'/filename).write_bytes(imd)
    report=dict(program=len(com),loader=len(packed),angles=len(blob),disk_used=used,disk_free=311296-used,logical=len(raw),sha256=hashlib.sha256(imd).hexdigest())
    print(report)
    (R/'evidence/disk.json').write_text(json.dumps(report,indent=2))
if __name__=='__main__': main()
