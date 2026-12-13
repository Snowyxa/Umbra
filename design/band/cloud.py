import numpy as np, sys
sys.path.insert(0,'/tmp/fit'); from model import *
p=np.load('/tmp/fit/best.npy'); A,B,th,c,W,H,az,el,roll=p
m=Band(1.0,B,th,c,W,0.13)
TARGET=np.array([0.2,0.15,0])
# 1) gather surface points from many views
pts=[];nrm=[];part=[]
for a in range(0,360,30):
    for e in (-35,10,55):
        O,D=camera(a,e,0,360,target=TARGET)
        t,hit=trace(m,O,D,iters=200,eps=5e-4,step=0.8)
        H_=np.where(hit)[0]; ph=O[H_]+D[H_]*t[H_,None]
        E=np.eye(3)*1e-3; n=norm(np.stack([m.scene(ph+E[k])[0]-m.scene(ph-E[k])[0] for k in range(3)],-1))
        _,pt=m.scene(ph); pts.append(ph); nrm.append(n); part.append(pt)
P=np.concatenate(pts); Nn=np.concatenate(nrm); PT=np.concatenate(part)
vox=np.round(P/0.011).astype(np.int64); key=(vox[:,0]+5000)*10**8+(vox[:,1]+5000)*10**4+(vox[:,2]+5000)
_,idx=np.unique(key,return_index=True); P,Nn,PT=P[idx],Nn[idx],PT[idx]
print('surface points',len(P))
# 2) material weight -> keep probability
phi=np.arctan2(P[:,1],P[:,0]); z=P[:,2]
knit=np.clip(0.5+0.9*np.sin(phi*150+z*45)*np.sin(phi*150-z*45),0,1)
ribs=0.5+0.5*np.sign(np.sin(phi*36))
w=np.where(PT==1,1.0,np.where(PT==2,0.15+0.55*ribs,0.12+0.45*knit))
# crease and rim points: where two parts meet, or along the strap's edges
a_=m.strap(P); b_=m.pod(P); c_=m.tail(P)
crease=(np.sort(np.stack([np.abs(a_),np.abs(b_),np.abs(c_)],1),1)[:,1]<0.012)
rim=(np.abs(np.abs(z)-m.W)<0.02)&(PT!=1)
edge=crease|rim
w=np.where(edge,1.6,w)
rng=np.random.default_rng(2); keep=rng.random(len(P))<w*0.6
P,Nn,PT,w,edge=P[keep],Nn[keep],PT[keep],w[keep],edge[keep]
print('kept',len(P))
np.savez('/tmp/rot/cloud.npz',P=P,N=Nn,part=PT,w=w,edge=edge)
