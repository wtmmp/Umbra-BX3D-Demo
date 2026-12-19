"""A resident mesh and 24 directly addressable camera views."""
from assets import *

# Keep each pair's whole tracks near their shared half-track.
def geometry():
    order=sorted(range(14,74),key=lambda t:t%40)
    pairs=[]
    for i in [4,6,8,10,11,9,7,5,3,1,0,2]:
        y,x,t,u,v=order[5*i:5*i+5]
        pairs.extend([(x,y,t),(u,v,t|128)])
    return pairs

def setup():
    w=json.loads((B/'wire.json').read_text())
    (B/'edges.bin').write_bytes(bytes(sum(w['lines_list'],[])))
    (B/'packets.inc').write_text('packets:\n'+db(sum((list(x) for x in geometry()),[])))
    (B/'links.inc').write_text('steps:\n    dw '+','.join(str(0xda10+345*i) for i in range(24))+'\n')

def convert(k):
    r=(B/f'plane{k}.bin').read_bytes()
    head=r[:3072]
    tiles=np.frombuffer(r[3072:7168],dtype='u1').reshape(2,256,8).transpose(0,2,1).tobytes()
    body=bytearray(r[7168:])
    gap=5376-len(body)
    assert gap>=0,(k,gap)
    body[86:86]=bytes(gap)
    water=getword(r,7170)
    for addr in [0,2,*range(6,86,2),*(water-7168+gap+5+2*i for i in range(r[water+3]))]:
        a=getword(body,addr)
        if a:
            assert a>=7168+86
            body[addr:addr+2]=word(a-7168+3072+gap)
    z=dmv.zx0(head+body[:1280])
    (B/f'prefix{k}.zx0').write_bytes(z)
    assert len(z)<=2048,(k,len(z))
    live=bytearray(head+body+tiles)
    assert not any(live[2816:3072])
    for c in range(40):
        p=getword(live,3078+c*2)
        if not p:continue
        base=p=p+2+2*live[p+1]
        for i in range(6):
            while live[p]<32*(1+i):
                p+=2 if live[p+1]&128 else 4
            live[2816+40*i+c]=p-base
    return tiles,bytes(body[1280:]),z.ljust(2048,b'\0'),live

def encode_mesh(renderer):
    w=np.frombuffer((B/'wire.bin').read_bytes(),dtype='u1').reshape(48,393)
    triples=w[:,:378].reshape(48,126,3).astype(int)
    xy=triples[:,:,:2].copy()
    xy[:,:,0]+=(triples[:,:,2]&3)*256
    xy[:,:,1]+=(triples[:,:,2]>>7)*256
    # The second difference is small even at the clipped tower caps.
    # Retain the prior rounded midpoint exactly, including the sign.
    from collections import Counter
    d=np.roll(xy,-2,axis=0)[::2]-xy[::2]
    mid=xy[1::2]-xy[::2]-d//2
    codes=(mid[:,:,0]+8)|((mid[:,:,1]+8)<<4)
    palette=[int(v) for v,n in Counter(codes.ravel()).most_common()]
    assert len(palette)<=48
    blobs=[]
    for i in range(0,48,2):
        a,b,c=xy[i],xy[i+1],xy[(i+2)%48]
        d=c-a
        e=b-(a+c)//2
        assert d.min()>=-127 and d.max()<=127 and e.min()>=-8 and e.max()<=7
        correction=(e[:,0]+8)|((e[:,1]+8)<<4)
        # Y spans just 75 values, so one byte can also select one
        # of three 16-entry palettes. No change to the midpoints.
        ids=np.array([palette.index(v) for v in correction])
        assert (d[:,1]>=-40).all() and (d[:,1]<40).all()
        d[:,1]+=40+80*(ids//16)
        nib=(ids[::2]&15)*16+(ids[1::2]&15)
        record=w[i,378:].tobytes()+w[i+1,378:].tobytes()+(d&255).astype('u1').tobytes()+nib.astype('u1').tobytes()
        assert len(record)==345
        blobs.append(record)
    initial=xy[0].astype('<u2').tobytes()+w[0,378:].tobytes()
    data=renderer[:-1280].ljust(0x800,b'\0')
    data+=initial.ljust(528,b'\0')+b''.join(blobs)
    for j in (0,4):
        plane=bytes((((i>>j)&15)-8)&255 for i in palette)
        data=data.ljust(0x2a80+j*16,b'\0')+plane
    data=data.ljust(0x2b00,b'\0')+renderer[-1280:]
    assert len(data)==12288
    (B/'resident.bin').write_bytes(data)
    return data

def pack(renderer,program):
    assert len(program)<=24576
    boot=program.ljust(24576,b'\0')+encode_mesh(renderer)
    views=geometry()
    tracks={5+i:boot[i*4096:(i+1)*4096] for i in range(9)}
    phase=dict.fromkeys(tracks,0)
    for k,(x,y,t) in enumerate(views):
        a,b,c,raw=convert(k)
        (B/f'live{k}.bin').write_bytes(raw)
        tracks[x]=a; tracks[y]=b
        if t&128:
            tracks[t&127]+=c
        else:tracks[t]=c
        phase[x]=0 if k&1 else 5
        phase[y]=0 if k&1 else 6
        phase[t&127]=0
    assert sorted(tracks)==list(range(5,74)) and all(len(s)==4096 for s in tracks.values())
    return b''.join(tracks[i] for i in range(5,74)),phase

def serialize(imd,phase):
    # Only the data area uses consecutive IDs. Preserve every boot and
    # COM track, the CP/M directory and each individual sector's contents.
    start=imd.index(26)+1
    out=bytearray(imd[:start])
    for i in range(80):
        t=i//2+40*(i&1)
        h=imd[start:start+13]
        s=imd[start+13:start+13+8*513]
        start+=13+len(s)
        if t==3:
            # Return the launcher's alignment blocks to CP/M free space.
            # Its one directory entry is the second 32-byte slot.
            j=h[5:].index(1)*513+1+32
            assert s[j+1:j+12]==b'RESERVE BIN'
            s=s[:j]+bytes([229])*32+s[j+32:]
        if t not in phase:
            out+=h+s
            continue
        data={x:s[513*j:513*j+513] for j,x in enumerate(h[5:])}
        ids=bytes(1+((j-phase[t])%8) for j in range(8))
        out+=h[:5]+ids+b''.join(data[x] for x in ids)
    assert len(out)==len(imd)
    return bytes(out)

