"""Sample the articulated droid in the same non-square pixels as the landscape."""
from assets import sprites,scene,np
import droid
from concurrent.futures import ProcessPoolExecutor

def bake_master(pair):
    f,t=pair
    r,L=droid.master(f,t)
    a=r['alpha'].reshape(r['hpx'],r['wpx'])
    return pair,(a,L,r['ax'],r['ay'])

def bake():
    with ProcessPoolExecutor(max_workers=6) as workers:
        masters=dict(workers.map(bake_master,[(f,t) for f in range(5) for t in range(6)]))
    return masters

def raster(masters):
    G=sprites.G; W=H=2*G
    out=sprites.effects()
    yy,xx=np.mgrid[:H,:W]
    x0,y0=G,2*G-24
    # One fixed actor scale, at the depth of the center of the arena.
    depth=scene.project(0,[[0,0,0]])[2][0]
    px=scene.FOCAL*droid.HEIGHT/depth
    py=px*scene.FY/scene.FOCAL
    sx=droid.MASTER/px
    sy=droid.MASTER/py
    def average(img):
        I=np.pad(img.astype('f8'),1).cumsum(0).cumsum(1)
        xs=np.clip((np.arange(W+1)-x0)*sx+ax+.5,0,I.shape[1]-1.001)
        ys=np.clip((np.arange(H+1)-y0)*sy+ay+.5,0,I.shape[0]-1.001)
        x=xs.astype(int); y=ys.astype(int)
        dx=xs-x; dy=(ys-y)[:,None]
        def row(j):return (1-dx)*I[j][:,x]+dx*I[j][:,x+1]
        return np.diff(np.diff((1-dy)*row(y)+dy*row(y+1),axis=0),axis=1)/(sx*sy)
    def grow(body):
        return body|np.roll(body,1,0)|np.roll(body,-1,0)|np.roll(body,1,1)|np.roll(body,-1,1)
    for (f,t),(alpha,L,ax,ay) in masters.items():
        al=average(alpha);body=al>.42
        rim=grow(body)
        sh=((xx-x0)/(.24*px))**2+((yy-y0)/(.24*py*.58))**2<1
        for dark in (0,1):
            mask=rim|(sh&((xx+yy)%2==0)) if dark else grow(rim)
            lum=average(L[dark])/np.maximum(al,1e-6)
            out[dark,4,f,t]=mask,(scene.dither(np.clip(lum,0,1))>0)&body
    for i,ppu in enumerate(sprites.PPU):
        r=.195*ppu
        dist=((xx-x0)/r)**2+((yy-y0)/(.41*r*scene.FY/scene.FOCAL))**2
        grain=((xx*17+yy*43+xx*yy*7+xx*xx*13+yy*yy*3)%101+.5)/101
        out['shade',i]=np.clip((1.08-dist)*1.28,0,1)>grain,np.zeros((H,W),bool)
    return out
if __name__=='__main__':print(len(raster(bake())))

