import numpy as np, sys, os
sys.path.insert(0,'/tmp/fit'); from model import *
from PIL import Image
p=np.load('/tmp/fit/best.npy'); A,B,th,c,W,H,az,el,roll=p
N=int(sys.argv[1]) if len(sys.argv)>1 else 500
m=Band(1.0,B,th,c,W,float(os.environ.get('PH',H))); O,D=camera(az,el,roll,N)
t,hit=trace(m,O,D,iters=220,eps=4e-4,step=0.8)
Hh=np.where(hit)[0]; ph=O[Hh]+D[Hh]*t[Hh,None]
E=np.eye(3)*1e-3; n=norm(np.stack([m.scene(ph+E[k])[0]-m.scene(ph-E[k])[0] for k in range(3)],-1))
_,part=m.scene(ph); V=-D[Hh]
L=norm(np.array([0.3,0.8,0.6])); diff=np.clip((n*L).sum(-1),0,1); spec=np.clip((n*norm(L+V)).sum(-1),0,1)
ao=np.ones(len(ph))
for k in range(1,6): hk=0.025*k; ao-=(hk-m.scene(ph+n*hk)[0])*(1.4/k)
ao=np.clip(ao,0,1)
col=np.where(part==1,0.15+0.5*diff+0.9*spec**40+0.3*spec**6,np.where(part==2,0.1+0.45*diff,0.05+0.35*diff))*ao
img=np.zeros(N*N); img[Hh]=col
np.savez('/tmp/fit/g.npz',N=N,H=Hh,ph=ph,n=n,part=part,diff=diff,spec=spec,ao=ao,depth=t[Hh],fres=1-np.clip((n*V).sum(-1),0,1),z=ph[:,2])
Image.fromarray((np.clip(img,0,1).reshape(N,N)*255).astype('uint8')).save('/tmp/fit/shade.png')
