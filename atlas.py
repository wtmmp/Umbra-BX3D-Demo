"""Bounded tile dictionaries with locked depth contours."""
import numpy as np,codec
def library(pic,edge):
    src=pic.reshape(-1,8).copy()
    mask=edge.reshape(-1,8).copy()
    U,rev,count=np.unique(src.view('u8').ravel(),return_counts=True,return_inverse=True)
    assert U[0]==0
    M=np.zeros_like(U)
    np.bitwise_or.at(M,rev,mask.view('u8').ravel())
    V=U.view('u1').reshape(-1,8)
    f=codec.feature(codec.bitsof(V))
    s=(f*f).sum(1)
    cost=np.maximum(0,s[:,None]+s[None,:]-2*(f@f.T))
    np.fill_diagonal(cost,0.)
    # Merging tiles must preserve every protected bit, including
    # black pixels immediately outside the source silhouette.
    conflicts=((U[None,:]^U[:,None])&M[:,None])!=0
    cost[conflicts]=1.e5
    chosen=list(np.argsort(-count,kind='stable')[:52])
    if 0 not in chosen:chosen.append(0)
    best=cost[:,chosen].min(1)
    while (best>1.e4).any():
        miss=best>1.e4
        cover=(~conflicts[miss]).sum(0)
        gain=np.where(conflicts[miss],0,1-cost[miss]/100).sum(0)
        i=np.argmax(cover*1000+gain)
        best=np.minimum(best,cost[:,i])
        chosen.append(i)
    must=len(chosen)
    # Greedy facility location with lazy bounds on the reduction in
    # total tone/texture error. A bound only gets smaller as we add tiles.
    import heapq
    gain=(np.maximum(0,best[:,None]-cost)*count[:,None]).sum(0)
    q=[(-x,i) for i,x in enumerate(gain)]
    heapq.heapify(q)
    while len(chosen)<256:
        score,i=heapq.heappop(q)
        fresh=-float(np.maximum(0,best-cost[:,i])@count)
        if fresh>q[0][0]+1.e-7:
            heapq.heappush(q,(fresh,i))
            continue
        if fresh>=0:break
        chosen.append(i)
        best=np.minimum(best,cost[:,i])
    assert len(chosen)<=256,must
    L=V[chosen]; ii=cost[:,chosen].argmin(1)[rev]
    assert not np.any((src^L[ii])&mask)
    return L,ii,must

def contour(t,mat):
    edge=np.zeros_like(mat,bool)
    for axis in (0,1):
        for n in (-1,1):
            edge|=abs(t-np.roll(t,n,axis))>1.75
    return codec.tiles(edge|(mat<0))

