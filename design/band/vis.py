import numpy as np, sys, math
sys.path.insert(0,'/tmp/fit'); from model import *
pr=np.load('/tmp/fit/best.npy'); A,B,th,c,W,H,az,el,roll=pr
m=Band(1.0,B,th,c,W,0.13); TARGET=np.array([0.2,0.15,0])
C=np.load('/tmp/rot/cloud.npz'); P,Nn,w,PT,EG=C['P'],C['N'],C['w'],C['part'],C['edge']
sub=np.random.default_rng(1).random(len(P))<float(sys.argv[1]) if len(sys.argv)>1 else np.ones(len(P),bool)
P,Nn,w,PT,EG=P[sub],Nn[sub],w[sub],PT[sub],EG[sub]
F=int(sys.argv[2]) if len(sys.argv)>2 else 120; R=300; fov=0.45; dist=6.0
def cam(a):
    a_,e_,r_=np.radians([a,el,roll])
    eye=TARGET+dist*np.array([np.cos(e_)*np.sin(a_),np.sin(e_),np.cos(e_)*np.cos(a_)])
    f=norm(TARGET-eye); r=norm(np.cross(f,[0,1,0])); u=np.cross(r,f)
    r,u=r*np.cos(r_)+u*np.sin(r_), u*np.cos(r_)-r*np.sin(r_)
    return eye,f,r,u
vis=np.zeros((F,len(P)),bool); scr=[]
for k in range(F):
    a=az+360*k/F; eye,f,r,u=cam(a)
    O,D=camera(a,el,roll,R,fov=fov,target=TARGET)
    t,hit=trace(m,O,D,iters=160,eps=6e-4,step=0.85); T=np.where(hit,t,np.inf).reshape(R,R)
    v=P-eye; dz=v@f; sx=(v@r)/dz/fov; sy=(v@u)/dz/fov
    px=((sx+1)/2*R).astype(int); py=((1-sy)/2*R).astype(int)
    ok=(px>=1)&(px<R-1)&(py>=1)&(py<R-1)
    d=np.linalg.norm(v,axis=1)
    best=np.full(len(P),np.inf)
    for dy in (-1,0,1):
        for dx in (-1,0,1):
            best=np.minimum(best,np.where(ok,T[np.clip(py+dy,0,R-1),np.clip(px+dx,0,R-1)],np.inf))
    vis[k]=ok&(d<best+0.03)&((Nn*(-v/d[:,None])).sum(1)>-0.05)
    scr.append(np.stack([sx,sy],1))
S=np.array(scr); print('visible avg',vis.sum(1).mean())
np.savez('/tmp/rot/vis.npz',edge=EG,P=P,N=Nn,w=w,part=PT,vis=vis,S=S,az=az,el=el,roll=roll,fov=fov,dist=dist,target=TARGET)
