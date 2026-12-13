import numpy as np
from PIL import Image
N=1100  # render size, downscaled later for smooth edges
def norm(v): return v/np.linalg.norm(v,axis=-1,keepdims=True)
# camera
eye=np.array([2.4,1.35,3.3]); target=np.array([0,0.05,0]); up=np.array([0,1,0])
f=norm(target-eye); r=norm(np.cross(f,up)); u=np.cross(r,f)
ys,xs=np.mgrid[0:N,0:N]
sx=(xs+0.5)/N*2-1; sy=1-(ys+0.5)/N*2
fov=0.62
dirs=norm(f[None,None]+ (sx[...,None]*r+sy[...,None]*u)*fov)
D=dirs.reshape(-1,3); O=np.broadcast_to(eye,D.shape).copy()

R=1.0
def strap(p):
    q=np.stack([np.sqrt(p[:,0]**2+(p[:,1]/0.84)**2)-R, p[:,2]],-1)
    d=np.abs(q)-np.array([0.045,0.34])
    return np.linalg.norm(np.maximum(d,0),axis=-1)+np.minimum(np.maximum(d[:,0],d[:,1]),0)-0.025
def pod(p):
    c=p-np.array([0,R*0.84+0.07,0])
    d=np.abs(c)-np.array([0.56,0.085,0.40])
    return np.linalg.norm(np.maximum(d,0),axis=-1)+np.minimum(np.max(d,axis=-1),0)-0.07
def scene(p):
    a=strap(p); b=pod(p)
    return np.minimum(a,b), (b<a)
t=np.zeros(len(D)); hit=np.zeros(len(D),bool); alive=np.ones(len(D),bool)
for i in range(160):
    idx=np.where(alive)[0]
    if len(idx)==0: break
    p=O[idx]+D[idx]*t[idx,None]
    d,_=scene(p)
    t[idx]+=d*0.75
    h=d<0.0008; hit[idx[h]]=True
    done=h|(t[idx]>9); alive[idx[done]]=False
P=O+D*t[:,None]
e=0.0015
def nrm(p):
    ex=np.array([e,0,0]); ey=np.array([0,e,0]); ez=np.array([0,0,e])
    n=np.stack([scene(p+ex)[0]-scene(p-ex)[0], scene(p+ey)[0]-scene(p-ey)[0], scene(p+ez)[0]-scene(p-ez)[0]],-1)
    return norm(n)
H=np.where(hit)[0]; ph=P[H]; n=nrm(ph); _,isPod=scene(ph)
L1=norm(np.array([-0.6,1.0,0.9])); L2=norm(np.array([1.0,0.2,-0.8]))  # key light, violet rim
V=-D[H]
diff=np.clip((n*L1).sum(-1),0,1)
hv=norm(L1+V); spec=np.clip((n*hv).sum(-1),0,1)
rim=np.clip((n*L2).sum(-1),0,1)**2
fres=(1-np.clip((n*V).sum(-1),0,1))**3
# strap knit texture: fine ribs along the band
ang=np.arctan2(ph[:,1],ph[:,0]); rib=0.5+0.5*np.sin(ang*260)*np.sin(ph[:,2]*90)
strap_col=np.array([0.20,0.20,0.22])*(0.82+0.18*rib[:,None])
pod_col=np.array([0.07,0.07,0.08])
base=np.where(isPod[:,None],pod_col,strap_col)
shine=np.where(isPod, spec**60*0.9+spec**8*0.12, spec**14*0.10)
violet=np.array([0.545,0.424,0.941])
col=base*(0.22+0.95*diff[:,None]) + shine[:,None] + violet*rim[:,None]*np.where(isPod,0.28,0.08)[:,None] + fres[:,None]*0.10
# small sensor-edge line on the pod top
col=np.clip(col,0,1)
img=np.zeros((N*N,4)); img[H,:3]=col; img[H,3]=1
im=Image.fromarray((img.reshape(N,N,4)*255).astype(np.uint8),'RGBA')
bbox=im.getbbox(); im=im.crop(bbox)
side=max(im.size); canvas=Image.new('RGBA',(side+40,side+40),(0,0,0,0)); canvas.paste(im,((side+40-im.size[0])//2,(side+40-im.size[1])//2))
canvas.resize((600,600),Image.LANCZOS).save('band.png')
prev=Image.new('RGBA',(600,600),(14,15,18,255)); prev.alpha_composite(Image.open('band.png')); prev.convert('RGB').save('band_preview.png')
print("done", bbox)
