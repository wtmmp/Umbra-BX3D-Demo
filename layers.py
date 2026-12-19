"""Build multi-surface stencils for sprites, shadows and beam samples.

Each cell is 16 by 8. Pixel depths give intervals of valid quarter-metre
cutoffs under the original visibility test. Select the earliest upper
endpoint, then repeat for pixels beyond that layer. Neighbouring masks may
share a slot only if their required and forbidden bits never conflict.
"""
import numpy as np,scene
B=scene.BUILD

def envelope(k):
    g=np.load(B/'heights.npy')
    z,x=np.nonzero(g<254)
    h=g[z,x].astype(float); h[h>=200]=0
    u,v,d=scene.project(k,np.column_stack(((x-64)/3.2,h/51.2,(z-64)/3.2)))
    reach=np.zeros((400,640),float)
    np.maximum.at(reach,(np.rint(v).astype(int),np.rint(u).astype(int)),d)
    # Backproject a 49-by-60 pixel actor footprint at each possible
    # ground contact. All hard surfaces bypass this terrain heuristic.
    windows=np.lib.stride_tricks.sliding_window_view
    vertical=windows(np.pad(reach,((12,47),(0,0))),60,axis=0).max(-1)
    return windows(np.pad(vertical,((0,0),(24,24))),49,axis=1).max(-1)+.2

def layers(k):
    _,T=scene.view(k); mat=scene.material(k)
    far=envelope(k)
    want=(T<far-2) | (mat==2) | (mat==3)
    def shape(m): return m.reshape(50,8,40,16).transpose(0,2,1,3).reshape(-1,128)
    lo=shape(np.floor(4*T-1.59));hi=shape(np.floor(4*T+4.39))
    todo=shape(want); rec=[]; shapes=[]
    while todo.any():
        z=np.where(todo,hi,1000).min(1)
        # Guarantee coverage until the next layer. All shares must
        # include the required pixels and exclude the forbidden ones.
        eligible=(lo<=z[:,None])
        left=todo & ~eligible
        nextz=np.where(left,hi,1000).min(1)
        must=(hi<nextz[:,None]) & todo
        def pack(x):
            return np.packbits(x[z<255].reshape(-1,8,2,8),axis=-1,bitorder='little').squeeze(-1).transpose(0,2,1).copy().view('u8').ravel().tolist()
        shapes+=list(zip(pack(must),pack(~eligible)))
        rec+=list(zip(np.where(z<255)[0].tolist(),z[z<255].astype(int).tolist()))
        todo &= ~must
    ii=sorted(set(shapes),key=lambda t:-(t[0]|t[1]).bit_count())
    full=2**64-1
    bank=[(0,full),(full,0)]; idx={}
    for p,n in ii:
        for j,(a,b) in enumerate(bank):
            if not ((a&n)|(b&p)):
                bank[j]=(a|p,b|n);idx[p,n]=j;break
        else:idx[p,n]=len(bank);bank.append((p,n))
    rows=sorted([(i%40,i//40,d,idx[a],idx[b]) for (i,d),a,b in zip(rec,shapes[::2],shapes[1::2])])
    # Adjacent slopes in numeric order tend to share byte prefixes.
    order=[0,1]+sorted(range(2,len(bank)),key=lambda i:-bank[i][0])
    ids={v:i for i,v in enumerate(order)}
    return [(x,y,d,ids[l],ids[r]) for x,y,d,l,r in rows],[bank[i][0] for i in order]
