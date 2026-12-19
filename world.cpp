// Orbit: the arena, offline. Ray-marches one fixed world from every camera angle.
// None of this runs on the NCR. The DMV only receives tile indices and depths.
// usage: world view V N ss out.bin   -> float lum[400][640], depth[400][640]
//        world ground out.bin        -> float height[128][128] over +-20 m
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <thread>
#include <vector>
#include <atomic>
#include <algorithm>
using namespace std;
struct V{double x,y,z;};
static V operator+(V a,V b){return{a.x+b.x,a.y+b.y,a.z+b.z};}
static V operator-(V a,V b){return{a.x-b.x,a.y-b.y,a.z-b.z};}
static V operator*(V a,double s){return{a.x*s,a.y*s,a.z*s};}
static double dot(V a,V b){return a.x*b.x+a.y*b.y+a.z*b.z;}
static V cross(V a,V b){return{a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x};}
static V norm(V a){return a*(1/sqrt(dot(a,a)));}
static double clampd(double x,double a,double b){return x<a?a:x>b?b:x;}
static double smooth(double a,double b,double x){x=clampd((x-a)/(b-a),0,1);return x*x*(3-2*x);}
#include "world.inc"
static double top(double x,double z){
  double h=0;
  for(auto&k:HILLS){double dx=x-k[0],dz=z-k[1];h+=k[2]*exp(-(dx*dx+dz*dz)/(2*k[3]*k[3]));}
  double r=sqrt(x*x+z*z);
  // Two broad circular steps make a dais at the middle of the mesa.
  double s=smooth(DAIS_R+.35,DAIS_R,r)*.45+smooth(DAIS_R*.62+.35,DAIS_R*.62,r)*.45;
  // A hollow between the hills holds the pond: a few overlapping bowls give it an uneven shore.
  for(auto&k:POND){double dx=x-k[0],dz=z-k[1];s-=k[2]*exp(-(dx*dx/(2*k[3]*k[3])+dz*dz/(2*k[4]*k[4])));}
  double y=h*smooth(DAIS_R*.8,DAIS_R+4,r)+s,bed=WATER-.5;
  // The hut stands on a levelled pad cut into the saddle between two hills.
  double pad=smooth(2.2,.7,max(fabs(x-HUT[0])-HUT[2],fabs(z-HUT[1])-HUT[3]));y=y*(1-pad)+HUT[5]*pad;
  return y<bed?bed+(y-bed)*.12:y;      // the pond has a nearly level bed
}
// A stone hut on the dais: four thick walls without a roof, a doorway in each short
// end and two wide windows in each long wall. Rough-hewn like the towers.
static double hut(V p){
  double dx=fabs(p.x-HUT[0]),dz=fabs(p.z-HUT[1]),y=p.y-HUT[5],W=HUT[2],D=HUT[3],T=HUT[4];
  double lean=.06*max(0.0,HUT[6]-y)/HUT[6];                      // walls are a little thicker at the foot
  double outer=max(dx-W,dz-D)-lean,inner=max(dx-(W-T),dz-(D-T))+lean;
  double d=max(max(outer,-inner),max(y-HUT[6],-y-.4));
  double door=max(dz-HUT[7],y-HUT[12]);
  d=max(d,-door);
  double win=max(max(fabs(dx-HUT[9])-HUT[10],max(HUT[11]-y,y-HUT[8])),(D-T-.3)-dz);
  d=max(d,-win);
  d+=.035*sin(p.x*5.3+1.1)*sin(p.y*4.6+.4)*sin(p.z*5.7)+.02*sin(p.y*11+p.x*3)*sin(p.z*9+p.x*8);
  return d*.75;
}
static double edge(double a){return MESA+.9*sin(a*3+.6)+.55*sin(a*7+2.1)+.28*sin(a*17);}
struct H{double d;int m;};
static thread_local bool dry=false;     // look at the pond's bed instead of its surface
static double tbase[8];
static H field(V p){
  double r=sqrt(p.x*p.x+p.z*p.z);
  double h=top(p.x,p.z);
  bool wet=!dry&&h<WATER;if(wet)h=WATER;
  double g=(p.y-h)*.62;
  double a=atan2(p.z,p.x);
  double down=max(0.0,-p.y);
  double c=(r-(edge(a)+.16*down+.16*sin(p.y*2.2+2*sin(a*5))+.10*sin(p.y*5.1+a*9)))*.7;
  // A rounded lip joins the ground to the cliff.
  double u=g+.35,v=c+.35,d=min(max(u,v),0.0)+sqrt(pow(max(u,0.0),2)+pow(max(v,0.0),2))-.35;
  H o{d,c>g?1:(wet?4:0)};
  int i=0;
  for(auto&t:TOWERS){
    double dx=p.x-t[0],dz=p.z-t[1],q=sqrt(dx*dx+dz*dz),y=p.y-tbase[i++]+.5;
    if(q>t[3]+2&&q-t[3]-.5>o.d)continue;
    double b=atan2(dz,dx),rr=t[2]+(t[3]-t[2])*exp(-max(y,0.0)/1.1);
    rr*=1+.05*cos(10*b);
    // Collars and a capital: actual relief, not painted lines.
    rr+=.16*(smooth(.22,.1,fabs(y-t[4]*.55))+smooth(.5,.3,fabs(y-t[4]+.3))*1.6);
    double s=max(q-rr,y-t[4])*.7;
    if(s<o.d)o={s,2};
  }
  if(fabs(p.x-HUT[0])<HUT[2]+1&&fabs(p.z-HUT[1])<HUT[3]+1){double s=hut(p);if(s<o.d)o={s,2};}
  for(auto&k:SLABS){
    double dx=p.x-k[0],dz=p.z-k[1];if(fabs(dx)>2.2||fabs(dz)>2.2)continue;
    double u=dx*k[3]+dz*k[4],v=-dx*k[4]+dz*k[3],y=p.y-(k[2]-SLAB[2]/2);
    // a slab is a little thicker where it leaves the tower
    double a=fabs(u)-SLAB[0],b=fabs(v)-SLAB[1]+.10*max(0.0,u)/SLAB[0],c=fabs(y+.05*max(0.0,-u))-SLAB[2]/2-.05*max(0.0,-u);
    double s=(min(max(a,max(b,c)),0.0)+sqrt(pow(max(a,0.0),2)+pow(max(b,0.0),2)+pow(max(c,0.0),2))-.03)*.8;
    if(s<o.d)o={s,2};
  }
  for(auto&k:ROCKS){
    V q{p.x-k[0],(p.y-top(k[0],k[1])-.15*k[2])*1.25,p.z-k[1]};
    double l=sqrt(dot(q,q));
    double s=(l-k[2]*(1+.10*sin(q.x*4/k[2]+k[0])*sin(q.y*3.4/k[2])*sin(q.z*4.3/k[2]+k[1])+.05*sin(q.x*9/k[2])*sin(q.z*8/k[2])))*.7;
    if(s<o.d)o={s,3};
  }
  return o;
}
static V normal(V p){double e=.012;return norm(V{field({p.x+e,p.y,p.z}).d-field({p.x-e,p.y,p.z}).d,field({p.x,p.y+e,p.z}).d-field({p.x,p.y-e,p.z}).d,field({p.x,p.y,p.z+e}).d-field({p.x,p.y,p.z-e}).d});}
static double shadow(V p){
  double lit=1,t=.06;
  for(int i=0;i<220&&t<45;i++){double s=field(p+SUN*t).d;if(s<.0004)return 0;lit=min(lit,22*s/t);t+=clampd(s,.015,.7);}
  return smooth(0,1,lit);
}
static double occlusion(V p,V n){double o=0,w=1;for(int i=1;i<=5;i++){double h=.16*i*i*.5;o+=w*max(0.0,h-field(p+n*h).d/.62);w*=.6;}return clampd(1-.5*o,0,1);}
static thread_local int hitm;
static double shade(V eye,V d,double&depth,V fwd){
  hitm=-1;
  depth=1e4;double t=8;bool hit=false;double prev=t;
  for(int i=0;i<600&&t<120;i++){
    V p=eye+d*t;if(p.y<-22)break;
    double s=field(p).d;
    if(s<0){hit=true;break;}
    prev=t;t+=max(s,.004);
  }
  if(!hit)return 0;
  for(int i=0;i<12;i++){double m=(prev+t)/2;(field(eye+d*m).d<0?t:prev)=m;}
  V p=eye+d*t;depth=t*dot(d,fwd);
  H h=field(p);V n=normal(p);hitm=h.m;
  double wet=1;V seen=p;
  if(h.m==4){
    // Water: the ray bends at the surface and goes on to the bed, which is lit as ground
    // and dimmed by the depth it is seen through. The DMV adds the moving glints.
    V r=norm(V{d.x*.75,d.y-.25*fabs(d.y)-.12,d.z*.75});dry=true;double u=0;
    for(int i=0;i<200&&u<6;i++){double s=field(p+r*u).d;if(s<.002)break;u+=max(s,.004);}
    seen=p+r*u;n=normal(seen);double deep=WATER-seen.y;
    wet=.46*exp(-1.4*max(0.0,deep))+.05;if(deep<.035)wet=.2;       // the bed shows through, dimmed by the depth      // a dark wet line where it meets the shore
  }
  double lam=max(0.0,dot(n,SUN)),sh=lam>0?shadow(p+V{0,.03,0}+n*.03):0,ao=h.m==4?1:occlusion(p,n);
  double alb[4]={GROUND_A,CLIFF_A,TOWER_A,ROCK_A};
  double a=alb[h.m==4?0:h.m];
  if(h.m==1)a*=.80+.20*sin(p.y*4.2+.8*sin(atan2(p.z,p.x)*6));
  if(h.m==0||h.m==4){
    // Paving seams every SEAM metres, a constant two pixels wide on screen.
    double fx=fabs(seen.x/SEAM-round(seen.x/SEAM))*SEAM,fz=fabs(seen.z/SEAM-round(seen.z/SEAM))*SEAM;
    if(min(fx,fz)<SEAM_W*t/FOCAL)a*=SEAM_A;
  }
  double fill=max(0.0,dot(n,norm(V{-SUN.x,.35,-SUN.z})));
  double c=a*(KEY*lam*sh+ao*(AMB+AMB_UP*max(0.0,n.y)+AMB_FILL*fill));
  c*=smooth(-13,-1,p.y)*wet;dry=false;
  return c;
}
int main(int n,char**a){
  int i=0;for(auto&t:TOWERS)tbase[i++]=top(t[0],t[1]);
  if(!strcmp(a[1],"ground")){
    FILE*f=fopen(a[2],"wb");
    for(int z=0;z<128;z++)for(int x=0;x<128;x++){float h=top((x-64)*40./128,(z-64)*40./128);fwrite(&h,4,1,f);}
    fclose(f);return 0;
  }
  if(!strcmp(a[1],"vis")){
    // world vis angle in out: for each point (3 doubles), 1 when the camera at that angle sees it.
    double A=atof(a[2]);V eye{sin(A)*ORBIT_R,ORBIT_Y,-cos(A)*ORBIT_R};
    FILE*f=fopen(a[3],"rb"),*g=fopen(a[4],"wb");double q[3];
    while(fread(q,8,3,f)==3){
      V p{q[0],q[1],q[2]},d=p-eye;double L=sqrt(dot(d,d));d=d*(1/L);double t=8;char see=1;
      while(t<L-.3){double s=field(eye+d*t).d;if(s<0){see=0;break;}t+=max(s,.01);}
      fwrite(&see,1,1,g);}
    fclose(f);fclose(g);return 0;
  }
  int view=atoi(a[2]),views=atoi(a[3]),ss=atoi(a[4]);
  double A=2*M_PI*view/views;
  V eye{sin(A)*ORBIT_R,ORBIT_Y,-cos(A)*ORBIT_R},fh{-sin(A),0,cos(A)},up0{0,1,0};
  V fwd=fh*cos(PITCH)+up0*(-sin(PITCH)),right{cos(A),0,sin(A)},up=fh*sin(PITCH)+up0*cos(PITCH);
  vector<float>L(640*400),D(640*400),M(640*400);atomic<int>row{0};vector<thread>T;
  for(int k=0;k<24;k++)T.emplace_back([&]{int y;while((y=row++)<400)for(int x=0;x<640;x++){
    double s=0,z=1e4;int m=-1;
    for(int j=0;j<ss;j++)for(int i=0;i<ss;i++){
      double px=x+(i+.5)/ss-320,py=(CY-(y+(j+.5)/ss))*FOCAL/FY,q;
      s+=min(1.0,shade(eye,norm(fwd*FOCAL+right*px+up*py),q,fwd));if(q<z){z=q;m=hitm;}}
    L[y*640+x]=s/(ss*ss);D[y*640+x]=z;M[y*640+x]=m;}});
  for(auto&t:T)t.join();
  FILE*f=fopen(a[5],"wb");fwrite(L.data(),4,L.size(),f);fwrite(D.data(),4,D.size(),f);fwrite(M.data(),4,M.size(),f);fclose(f);
}
