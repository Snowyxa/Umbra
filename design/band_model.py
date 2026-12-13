import numpy as np, sys
N=int(sys.argv[1]) if len(sys.argv)>1 else 700
def norm(v): return v/np.linalg.norm(v,axis=-1,keepdims=True)
eye=np.array([float(x) for x in (sys.argv[2] if len(sys.argv)>2 else "2.2,1.5,3.0").split(',')])
target=np.array([0.05,0.05,0]); up=np.array([0,1,0])
f=norm(target-eye); r=norm(np.cross(f,up)); u=np.cross(r,f)
ys,xs=np.mgrid[0:N,0:N]; sx=(xs+0.5)/N*2-1; sy=1-(ys+0.5)/N*2
fov=0.40
D=norm(f[None,None]+(sx[...,None]*r+sy[...,None]*u)*fov).reshape(-1,3); O=np.broadcast_to(eye,D.shape).copy()
A,B=1.0,0.80; T=0.05; W=0.40   # loop radii, half thickness, half width
def loop_q(p):
    # approx distance to ellipse via scaled radius
    rr=np.sqrt(p[:,0]**2+(p[:,1]*A/B)**2)
    return rr-A
def box(c,b,rad):
    d=np.abs(c)-b
    return np.linalg.norm(np.maximum(d,0),axis=-1)+np.minimum(np.max(d,axis=-1),0)-rad
def strap(p):
    q=np.stack([loop_q(p),p[:,2]],-1); d=np.abs(q)-np.array([T-0.02,W-0.02])
    return np.linalg.norm(np.maximum(d,0),axis=-1)+np.minimum(np.maximum(d[:,0],d[:,1]),0)-0.02
def local(p,ang,lift):
    # frame on loop at angle ang (radians): tangent t, normal n
    c=np.array([A*np.cos(ang),B*np.sin(ang),0]); n=np.array([np.cos(ang)/A,np.sin(ang)/B,0]); n/=np.linalg.norm(n)
    t=np.array([-n[1],n[0],0]); q=p-(c+n*lift)
    return np.stack([q@t,q@n,q[:,2]],-1)
import os
POD_ANG=np.radians(float(os.environ.get("PANG","74"))); RAVG=0.9; DOME=float(os.environ.get("DOME","0.13"))
def loopspace(p, ang0):
    th=np.arctan2(p[:,1]/B,p[:,0]/A); d=(th-ang0+np.pi)%(2*np.pi)-np.pi
    return d*RAVG, loop_q(p), p[:,2]
def smin(a,b,k):
    h=np.clip(0.5+0.5*(b-a)/k,0,1); return b*(1-h)+a*h-k*h*(1-h)
def pod(p):
    s_,r_,z_=loopspace(p,POD_ANG)
    # pill footprint in (s,z), domed top
    fs=np.abs(s_)-0.25; fz=np.abs(z_)-0.17
    foot=np.linalg.norm(np.maximum(np.stack([fs,fz],-1),0),axis=-1)+np.minimum(np.maximum(fs,fz),0)-0.11
    dome=DOME-0.06*(np.clip(s_/0.36,-1,1)**2)-0.04*(np.clip(z_/0.28,-1,1)**2)
    h=r_-T-0.03-dome/2
    q=np.stack([np.maximum(foot+0.04,0)*0+foot, np.abs(h)-dome/2],-1)
    d=np.linalg.norm(np.maximum(q+0.04,0),axis=-1)+np.minimum(np.maximum(q[:,0]+0.04,q[:,1]+0.04),0)-0.04
    return d*0.8
def plate(p):
    s_,r_,z_=loopspace(p,POD_ANG)
    fs=np.abs(s_)-0.25; fz=np.abs(z_)-0.17
    foot=np.linalg.norm(np.maximum(np.stack([fs,fz],-1),0),axis=-1)+np.minimum(np.maximum(fs,fz),0)-0.145
    h=r_-T-0.022
    q=np.stack([foot,np.abs(h)-0.022],-1)
    return (np.linalg.norm(np.maximum(q+0.015,0),axis=-1)+np.minimum(np.maximum(q[:,0]+0.015,q[:,1]+0.015),0)-0.015)*0.8
def clasp(p):
    s_,r_,z_=loopspace(p,np.radians(30))
    outer=np.stack([np.abs(s_)-0.055,np.abs(r_)-(T+0.032),np.abs(z_)-(W+0.03)],-1)
    o=np.linalg.norm(np.maximum(outer,0),axis=-1)+np.minimum(outer.max(-1),0)-0.015
    inner=np.stack([np.abs(s_)-1,np.abs(r_)-(T+0.006),np.abs(z_)-(W+0.006)],-1)
    i=np.linalg.norm(np.maximum(inner,0),axis=-1)+np.minimum(inner.max(-1),0)
    return np.maximum(o,-i)*0.8
def scene(p):
    a=strap(p); b=pod(p); c=clasp(p); e=plate(p)
    d=np.minimum(np.minimum(np.minimum(a,b),c),e)
    part=np.where(d==b,1,np.where(d==c,2,np.where(d==e,3,0)))
    return d,part
t=np.zeros(len(D)); hit=np.zeros(len(D),bool); alive=np.ones(len(D),bool)
for i in range(320):
    idx=np.where(alive)[0]
    if len(idx)==0: break
    p=O[idx]+D[idx]*t[idx,None]; d,_=scene(p); t[idx]+=d*0.8
    h=d<0.0006; hit[idx[h]]=True; alive[idx[h|(t[idx]>10)]]=False
P=O+D*t[:,None]; H=np.where(hit)[0]; ph=P[H]
e=0.0015; E=np.eye(3)*e
n=norm(np.stack([scene(ph+E[k])[0]-scene(ph-E[k])[0] for k in range(3)],-1))
_,part=scene(ph)
L=norm(np.array([0.55,0.9,1.0])); V=-D[H]
diff=np.clip((n*L).sum(-1),0,1); spec=np.clip((n*norm(L+V)).sum(-1),0,1)
fres=1-np.clip((n*V).sum(-1),0,1)
ang=np.arctan2(ph[:,1]/B,ph[:,0]/A)  # loop parameter
ao=np.ones(len(ph))
for k in range(1,6):
    hk=0.02*k; ao-= (hk-scene(ph+n*hk)[0])*(1.6/ k)
ao=np.clip(ao,0,1)
out=dict(ao=ao,N=N,H=H,ph=ph,depth=t[H],n=n,part=part,diff=diff,spec=spec,fres=fres,ang=ang,z=ph[:,2],
         radial=loop_q(ph))
np.savez('/tmp/bd/g.npz',**out); print(len(H))
