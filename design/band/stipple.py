import numpy as np, math, os, sys, cairocffi as cairo
g=np.load('/tmp/fit/g.npz'); N=int(g['N']); H=g['H']; ys,xs=np.divmod(H,N)
part=g['part']; diff=g['diff']; spec=g['spec']; fres=g['fres']; ph=g['ph']; ao=g['ao']; depth=g['depth']; n=g['n']
phi=np.arctan2(ph[:,1],ph[:,0]); z=ph[:,2]
knit=np.clip(0.5+0.9*np.sin(phi*190+z*55)*np.sin(phi*190-z*55),0,1)          # diagonal weave
ribs=0.5+0.5*np.sign(np.sin(phi*36))                              # stripes on the folded tail
L2=np.array([-0.8,0.3,0.5]); L2=L2/np.linalg.norm(L2); d2=np.clip((n*L2).sum(-1),0,1)
fabric=(0.07+0.5*diff**1.3+0.08*d2+0.08*spec**8)*(0.15+1.1*knit**1.5)+0.12*fres**4
tailB=(0.08+0.5*diff**1.3+0.1*d2)*(0.12+1.0*ribs)+0.10*fres**4
metal=0.35+0.45*diff+0.6*d2**3+1.0*spec**50+0.35*spec**7+0.3*fres**2
bright=np.clip(ao**1.3*np.where(part==1,metal,np.where(part==2,tailB,fabric)),0,1.3)
full=np.full(N*N,np.inf); full[H]=depth; fp=np.full(N*N,-1); fp[H]=part
F=full.reshape(N,N); Pp=fp.reshape(N,N); edge=np.zeros((N,N),bool)
with np.errstate(invalid='ignore'):
    for dy,dx in [(0,1),(1,0),(0,-1),(-1,0)]:
        S=np.roll(np.roll(F,dy,0),dx,1); SP=np.roll(np.roll(Pp,dy,0),dx,1)
        edge|=np.isfinite(F)&((~np.isfinite(S))|(S-F>0.06)|((SP!=Pp)&(SP>=0)&(F<S+1e-3)))
E=edge.reshape(-1)[H]
px=int(os.environ.get('PX','600'))
s=cairo.ImageSurface(cairo.FORMAT_ARGB32,px,px); c=cairo.Context(s)
if not os.environ.get('CLEAR'): c.set_source_rgb(0.055,0.059,0.071); c.paint()
x0,x1,y0,y1=xs.min(),xs.max(),ys.min(),ys.max(); side=max(x1-x0,y1-y0)*1.06
cx0=(x0+x1)/2-side/2; cy0=(y0+y1)/2-side/2; k=px/600
RS=float(os.environ.get('RS','1'))
def dot(x,y,r,a):
    r=r*RS
    c.set_source_rgba(1,1,1,min(1,a)); c.arc((x-cx0)/side*px,(y-cy0)/side*px,r*k,0,2*math.pi); c.fill()
def per_cell(key,score):
    o=np.lexsort((score,key)); kk=key[o]; return o[np.r_[True,kk[1:]!=kk[:-1]]]
rng=np.random.default_rng(5); sp=int(os.environ.get('SP','4'))
pick=per_cell((ys//sp)*N+(xs//sp),rng.random(len(H)))
keep=pick[rng.random(len(pick))<np.clip(bright[pick],0,1)**1.35]
for i in keep: dot(xs[i],ys[i],1.0 if part[i]!=1 else 1.1,0.5+0.5*min(1,bright[i]))
ei=np.where(E)[0]; ek=ei[per_cell((ys[ei]//3)*N+(xs[ei]//3),rng.random(len(ei)))]
for i in ek: dot(xs[i],ys[i],0.85 if part[i]!=1 else 1.05,0.5 if part[i]!=1 else 0.95)
hi=np.where((part==1)&(spec>0.93))[0]
hk=hi[per_cell((ys[hi]//2)*N+(xs[hi]//2),rng.random(len(hi)))]
for i in hk: dot(xs[i],ys[i],1.0,1.0)
s.write_to_png(sys.argv[1])
