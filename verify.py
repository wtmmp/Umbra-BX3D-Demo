"""Re-render saved updates from the bakes in NumPy and compare every pixel with video memory.

The Z80's compositor is never consulted. Inputs are the lossy-coded views, the
sprite bitmaps and the positions the program recorded. The projected positions
are then checked against the floating-point camera that rendered the views.
"""
import sys, json, gzip, pickle, numpy as np
from pathlib import Path
from assets import B, S, scene, sprites, codec, pond
import stars,re
ROOT = Path(__file__).resolve().parent
BUILD=B
shown=np.load(B/'shown.npy')
frames=pickle.load(open(B/'frames.pkl','rb'))
keys=list(frames)
sym={k:int(v,16) for k,v in re.findall(r'^([\w.]+): EQU 0x(\w+)', (B/'ORBIT.sym').read_text(),re.M)}
D=(B/'ORBIT.COM').read_bytes()[sym['cels']-256:]
where={(D[8*i+2],int.from_bytes(D[8*i:8*i+2],'little')):k for i,k in enumerate(keys)}

def snapshot(name,kind):
    p=ROOT/'evidence'/name/(kind+'.bin')
    if p.exists(): return p.read_bytes()
    if kind=='effects': return gzip.decompress(p.with_suffix('.bin.gz').read_bytes())
    raw=gzip.decompress(p.with_suffix('.xor.gz').read_bytes())
    return np.bitwise_xor.accumulate(np.frombuffer(raw,dtype='u1').reshape(-1,33076),axis=0).tobytes()

def occluders(folder=B):
    """Decode all depth layers from the exact bytes installed in RAM."""
    out=[]
    for k in range(24):
        m=(folder/f'live{k}.bin').read_bytes()
        assert len(m)==0x3100
        masks=np.unpackbits(np.frombuffer(m[:3072],'u1').reshape(384,8,1),axis=2,bitorder='little')
        assert not masks[0].any() and masks[1].all()
        Z=np.full((400,640),999)
        for c in range(40):
            p=int.from_bytes(m[3078+c*2:3080+c*2],'little')
            if not p:continue
            r,h=m[p:p+2];p+=2+2*h
            prev=(-1,-1)
            while m[p]!=255:
                t,d=m[p:p+2];p+=2
                row=t//4
                assert r<=row<r+h and prev<(row,d&127)
                prev=(row,d&127)
                if d&128:lr=(1,1)
                else:
                    lr=(m[p]+256*((t>>1)&1),m[p+1]+256*(t&1))
                    p+=2
                for side,a in enumerate(lr):
                    x=16*c+8*side
                    dest=Z[row*8:row*8+8,x:x+8]
                    np.minimum(dest,(d&127)+112,out=dest,where=masks[a].astype(bool))
        out.append(Z)
    return out

def draw(view, objs, Z, base=None):
    img = (shown[view] if base is None else base).copy(); order = sorted([o for o in objs if o[0]], key=lambda o: -o[10])
    for o in order:
        k = where[o[1], o[2] | o[3] << 8]; M, B = frames[k]; ax, ay = sprites.G, 2 * sprites.G - 24
        ys, xs = np.nonzero(M); y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1; x0 -= (x0 - ax) & 3
        w = (x1 - x0 + 7) // 8 * 8; M = np.pad(M, ((0, 0), (0, 16)))[y0:y1, x0:x0 + w]; B = np.pad(B & frames[k][0], ((0, 0), (0, 16)))[y0:y1, x0:x0 + w]
        if o[5]: M, B = M[:, ::-1], B[:, ::-1]
        X, Y = o[6] | o[7] << 8, np.frombuffer(bytes(o[8:10]), '<i2')[0]
        # A foreground stamp restores the baked surface across the
        # sprite's entire tile footprint, even over animated water.
        sl = np.s_[8*o[15]:8*o[16],16*o[13]:16*o[14]]
        np.copyto(img[sl],shown[view][sl],where=Z[sl]<o[10])
        for i in range(M.shape[0]):
            if not 0 <= Y + i < 400: continue
            j = np.arange(w); g = (X + j >= 0) & (X + j < 640); j = j[g]
            see = M[i, j] & (Z[Y + i, X + j] >= o[10])
            img[Y + i, X + j] = np.where(see, B[i, j], img[Y + i, X + j])
    return img


TRUE = {}
def audit(view, objs, Z, tally):
    """Is each sprite pixel hidden when, and only when, the real scene is in front of it?
    The real depths come from the offline render, which the Z80 never sees."""
    if view not in TRUE: TRUE[view] = scene.view(view, codec.SS)[1]
    T = TRUE[view]
    for o in objs:
        if not o[0]: continue
        k = where[o[1], o[2] | o[3] << 8]
        if k[0] not in (0, 1, 'shade'): continue
        M, _ = frames[k]; ax, ay = sprites.G, 2 * sprites.G - 24; ys, xs = np.nonzero(M); y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1; x0 -= (x0 - ax) & 3
        w = (x1 - x0 + 7) // 8 * 8; M = np.pad(M, ((0, 0), (0, 16)))[y0:y1, x0:x0 + w]
        if o[5]: M = M[:, ::-1]
        X, Y = o[6] | o[7] << 8, int(np.frombuffer(bytes(o[8:10]), '<i2')[0]); yy, xx = np.nonzero(M); yy, xx = yy + Y, xx + X
        ok = (yy >= 0) & (yy < 400) & (xx >= 0) & (xx < 640); yy, xx = yy[ok], xx[ok]
        depth = o[10] / 4 + codec.BIAS - (.25 if k[0] == 'shade' else 0)      # where the actor stands, in metres
        hidden = Z[yy, xx] < o[10]; front = T[yy, xx]
        t = tally.setdefault('shadow' if k[0] == 'shade' else 'droid', [0, 0, 0])
        t[0] += len(yy); t[1] += int((hidden & (front > depth - .25)).sum()); t[2] += int((~hidden & (front < depth - 2.0)).sum())


def check(name):
    raw = snapshot(name,'check'); Z = occluders(); i = 0; n = beams = bad = 0; starlit = starall = 0; ponds = pondmax = 0; PM = pond.masks(); tally = {}; worst = 0; views = set(); hidden = 0; err = []
    fx = snapshot(name,'effects')
    assert len(fx)*33076 == len(raw)*1224
    masked=effects=foam=pieces=waterpixels=0
    while i < len(raw):
        off=i//33076*1224
        aux=fx[off:off+1224]
        jump=int.from_bytes(aux[:2],'little')

        vm = np.frombuffer(raw[i:i + 32000], 'u1')
        ob = raw[i + 32768:i + 33024]; NF = 2; e = raw[i + 33024:i + 33024 + 16 * (1 + NF)]; view, beam, head, nf = raw[i + 33024 + 48:i + 33024 + 52]; assert nf == NF
        i += 33024 + 52
        objs = [ob[32 * j:32 * j + 32] for j in range(8)]
        if objs[0][0] and e[0]:
            x, z = (np.frombuffer(e[1:5], '<i2') / 204.8); sx, sy, d = scene.project(view, [[x, (e[11]+jump) * 4 / 204.8, z]])
            k = where[objs[0][1], objs[0][2] | objs[0][3] << 8]; q = D[8 * keys.index(k):][:8]; a = q[7] * 8 - q[4] if objs[0][5] else q[4]
            err.append((float((objs[0][6] | objs[0][7] << 8) + a - sx[0]), float(np.frombuffer(bytes(objs[0][8:10]), '<i2')[0] + q[5] - sy[0])))
        # Recompose the actual ripple under the sprites. Validate every
        # mask bit independently against the offline material, including
        # areas where a sprite would hide an erroneous write.
        base=shown[view].copy()
        if aux[2]:
            x,w,y,h=aux[3]*8,aux[4],int.from_bytes(aux[5:7],'little'),aux[7]
            assert w<=8 and h<=44 and aux[8]==2*h
            q=np.frombuffer(aux[9:9+2*w*h],'u1').reshape(w,h,2).transpose(1,0,2)
            keep,lit=[np.unpackbits(q[:,:,j],axis=1,bitorder='little') for j in (0,1)]
            sl=np.s_[y:y+h,x:x+w*8]
            assert not np.any((~keep.astype(bool) | lit.astype(bool)) & ~PM[view][sl]), (n,view,x,y)
            assert not np.any(keep & lit)
            base[sl]=(base[sl]&keep)|lit
            wet=int((base!=shown[view]).sum());ponds+=1;pondmax=max(pondmax,wet);waterpixels+=wet
        foam+=int(objs[5][0]!=0)
        got=np.unpackbits(vm.reshape(400,80),axis=1,bitorder='little').copy()
        want=draw(view,objs,Z[view],base);audit(view,objs,Z[view],tally)
        # Only the live GDC stroke repair cells are excluded, not the
        # entire image. XOR debris is reproduced from its actual word mask.
        if beam:effects+=1
        for j in range(9):
            part=aux[1003+17*j:1003+17*(j+1)]
            if part[9]:
                yy,xx=divmod(int.from_bytes(part[10:12],'little'),40)
                got[yy:yy+4,16*xx:16*xx+16]^=np.unpackbits(np.frombuffer(part[12:14],'u1'),bitorder='little')
        for flag,rows in [(aux[713],aux[715:971]),(aux[714],aux[971:1003])]:
            if not flag:continue
            for a in range(0,len(rows),3):
                if rows[a]==255:break
                c,r,nh=rows[a:a+3]; assert c<40 and r+nh<=50 and 0<nh<=16,(n,c,r,nh)
                sl=np.s_[8*r:8*(r+nh),16*c:16*(c+1)]
                masked+=128*nh
                got[sl]=want[sl]
            else:raise ValueError("unterminated repair list")
        if aux[713]==2:
            pieces+=aux[1159]
            assert aux[1159]<=7
        # Stars flicker, so their pixels may be lit or dark. They are counted, then left out.
        sp = stars.pixels(view); sx_, sy_ = [q[0] for q in sp], [q[1] for q in sp]
        starlit += int(got[sy_, sx_].sum()); starall += len(sp); got[sy_, sx_] = 0; want[sy_, sx_] = 0
        for im in (got, want): im[:16, :64] = 0; im[:16, 576:] = 0      # the score, wave and armour
        diff = int((got != want).sum())
        n += 1; views.add(view); bad += diff > 0; worst = max(worst, diff)
        if diff and bad<=6:
            from PIL import Image; Image.fromarray(np.stack([got * 255, want * 255, got * 0], 2).astype('u1')).save(BUILD / f'mismatch{bad}.png')
            Y, X = np.nonzero(got != want); print('mismatch: sample', n, 'view', view, 'pixels', diff, 'x', X.min(), X.max(), 'y', Y.min(), Y.max(), 'objects', [(where[o[1], o[2] | o[3] << 8][0], o[6] | o[7] << 8, o[8], o[10]) for o in objs if o[0]])
    E = np.abs(np.array(err))
    rep = dict(run=name, active_effect_frames=effects,spray_frames=foam,laser_pieces=pieces,stroke_excluded_px_upper_bound=masked,water_changes=waterpixels,images_with_pond_glints=ponds, most_pond_pixels_glinting=pondmax, images_compared=n, images_with_any_difference=bad, worst_pixels=worst, skipped_while_laser_lit=beams, camera_angles_seen=len(views), wrongly_hidden={k: f'{t[1]} of {t[0]} pixels' for k, t in tally.items()}, wrongly_shown={k: f'{t[2]} of {t[0]} pixels' for k, t in tally.items()}, star_pixels_lit=round(starlit / max(starall, 1), 3), player_position_error_px=dict(max_x=round(float(E[:, 0].max()), 2), max_y=round(float(E[:, 1].max()), 2)))
    print(rep); return rep


if __name__ == '__main__':
    for name in sys.argv[1:]:
        rep=check(name)
        (ROOT / 'evidence' / name / 'verify.json').write_text(json.dumps(rep, indent=1))
        if rep['images_with_any_difference']: raise SystemExit(1)
