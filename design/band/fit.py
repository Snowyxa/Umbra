import numpy as np, sys, time
sys.path.insert(0,'/tmp/fit'); from model import *
from PIL import Image
M=np.load('/tmp/mask.npy')  # photo window mask (940x820)
ys,xs=np.where(M); mt,mb,mr=ys.min(),ys.max(),xs.max()
step=4; PM=M[::step,::step]; PY,PX=np.mgrid[0:PM.shape[0],0:PM.shape[1]]*step
def score(params,N=110,ret=False):
    A,B,th,c,W,H,az,el,roll=params
    m=Band(1.0,B,th,c,W,H); O,D=camera(az,el,roll,N)
    _,hit=trace(m,O,D,iters=90,eps=2e-3,step=0.9); S=hit.reshape(N,N)
    if S.sum()<50: return 0
    sy,sx=np.where(S); rt,rb,rr=sy.min(),sy.max(),sx.max()
    sc=(rb-rt)/(mb-mt)
    ry=np.round(rt+(PY-mt)*sc).astype(int); rx=np.round(rr+(PX-mr)*sc).astype(int)
    ok=(ry>=0)&(ry<N)&(rx>=0)&(rx<N); R=np.zeros_like(PM); R[ok]=S[ry[ok],rx[ok]]
    iou=(R&PM).sum()/(R|PM).sum()
    return (iou,R) if ret else iou
names=['A','B','th','c','W','H','az','el','roll']
best=np.load('/tmp/fit/best.npy')
lo=np.array([1,0.7,0,0.35,0.3,0.15,0,-40,-90]); hi=np.array([1,1.5,110,0.95,0.6,0.45,89,60,90])
rng=np.random.default_rng(1); bs=score(best); t0=time.time()
for i in range(int(sys.argv[1]) if len(sys.argv)>1 else 150):
    sigma=(hi-lo)*(0.03 if i<600 else 0.012)
    cand=np.clip(best+rng.normal(0,1,9)*sigma,lo,hi); cand[0]=1
    sc=score(cand)
    if sc>bs: best,bs=cand,sc; print(i,round(bs,4),dict(zip(names,np.round(best,3))),flush=True)
print('time',time.time()-t0); np.save('/tmp/fit/best.npy',best)
iou,R=score(best,N=200,ret=True)
over=np.zeros(PM.shape+(3,),np.uint8); over[...,0]=PM*255; over[...,1]=R*255
Image.fromarray(over).resize((410,470)).save('/tmp/fit/overlay.png'); print('final',iou)
