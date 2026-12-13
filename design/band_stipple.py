# Stipple drawing of the band. Run band_model.py first (PANG=76 DOME=0.20 python3 band_model.py 1100 "2.3,1.85,2.5"),
# then CLEAR=1 python3 band_stipple.py out.png. Paths in these scripts point at /tmp/bd.
import numpy as np, math, cairocffi as cairo
g=np.load('g.npz'); N=int(g['N']); H=g['H']; ys,xs=np.divmod(H,N)
part=g['part']; diff=g['diff']; spec=g['spec']; fres=g['fres']; ang=g['ang']; z=g['z']; ph=g['ph']; depth=g['depth']
rib=0.5+0.5*np.sin(ang*120)*np.sin(z*48)
strapB=(0.03+0.62*diff**1.8+0.12*spec**10)*(0.62+0.38*rib)+0.18*fres**4
podB=0.10+0.72*diff**1.2+0.9*spec**45+0.30*spec**8+0.2*fres**3
claspB=0.08+0.8*diff**1.3+0.7*spec**30
plateB=0.05+0.5*diff**1.5+0.5*spec**25
ao=g['ao']
bright=ao**1.5*np.clip(np.where(part==0,strapB*0.85,np.where(part==1,podB,np.where(part==3,plateB,claspB))),0,1.2)
# edges: depth / part discontinuity
full=np.full(N*N,np.inf); full[H]=depth; fp=np.full(N*N,-1); fp[H]=part
F=full.reshape(N,N); Pp=fp.reshape(N,N)
edge=np.zeros((N,N),bool)
for dy,dx in [(0,1),(1,0),(0,-1),(-1,0)]:
    S=np.roll(np.roll(F,dy,0),dx,1); SP=np.roll(np.roll(Pp,dy,0),dx,1)
    edge|=(np.isfinite(F)&((~np.isfinite(S))|(S-F>0.08)|((SP!=Pp)&(SP>=0)&(F<S+1e-3))))
E=edge.reshape(-1)[H]
def canvas(px=600):
    s=cairo.ImageSurface(cairo.FORMAT_ARGB32,px,px); c=cairo.Context(s); import os
    if not os.environ.get("CLEAR"): c.set_source_rgb(0.055,0.059,0.071); c.paint()
    return s,c
# fit bbox
x0,x1,y0,y1=xs.min(),xs.max(),ys.min(),ys.max(); side=max(x1-x0,y1-y0)*1.08
cx0=(x0+x1)/2-side/2; cy0=(y0+y1)/2-side/2
def P(x,y,px=600): return ((x-cx0)/side*px,(y-cy0)/side*px)
def dot(c,x,y,r,a,px=600,glow=True):
    X,Y=P(x,y,px)
    if glow:
        gr=cairo.RadialGradient(X,Y,0,X,Y,r*3); gr.add_color_stop_rgba(0,1,1,1,0.25*a); gr.add_color_stop_rgba(1,1,1,1,0)
        c.set_source(gr); c.arc(X,Y,r*3,0,2*math.pi); c.fill()
    c.set_source_rgba(1,1,1,min(1,a)); c.arc(X,Y,r,0,2*math.pi); c.fill()
def per_cell(key, score):
    o=np.lexsort((score,key)); k=key[o]; first=np.r_[True,k[1:]!=k[:-1]]; return o[first]
rng=np.random.default_rng(4)

# A: stipple
s,c=canvas(); sp=4
cell=(ys//sp)*N+(xs//sp); pick=per_cell(cell, rng.random(len(H)))
keep=pick[rng.random(len(pick))<np.clip(bright[pick],0,1)**1.15]
for i in keep: dot(c,xs[i],ys[i],1.05,0.55+0.45*min(1,bright[i]),glow=False)
ei=np.where(E)[0]; ce=(ys[ei]//3)*N+(xs[ei]//3); ek=ei[per_cell(ce,rng.random(len(ei)))]
for i in ek: dot(c,xs[i],ys[i],0.85 if part[i]==0 else 1.05,0.55 if part[i]==0 else 0.95,glow=False)
import sys; s.write_to_png(sys.argv[1] if len(sys.argv)>1 else 'A_stipple.png')

