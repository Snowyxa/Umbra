"""WHOOP-style band: a fabric loop with a flat segment where a rigid sensor sits,
sensor housing with raised metal side walls, and a metal end cap. SDF + sphere tracing."""
import numpy as np
def norm(v): return v/np.linalg.norm(v,axis=-1,keepdims=True)
def rbox(q,b,r):
    d=np.abs(q)-b
    return np.linalg.norm(np.maximum(d,0),axis=-1)+np.minimum(d.max(-1),0)-r

class Band:
    def __init__(s, A=1.0, B=1.1, th=45, c=0.8, W=0.42, H=0.28, T=0.035, cap=True, tail=(105,240)):
        s.A,s.B,s.W,s.H,s.T=A,B,W,H,T; s.cap=cap; s.tail_from,s.tail_to=tail
        t=np.radians(th); s.nc=np.array([np.cos(t),np.sin(t)]); s.tc=np.array([-np.sin(t),np.cos(t)])
        # chord offset as fraction of the ellipse's support distance along nc
        sup=np.sqrt((A*s.nc[0])**2+(B*s.nc[1])**2); s.c=c*sup
        # chord half length: intersect line with ellipse
        u=np.linspace(-3,3,6001); P=s.nc[None]*s.c+u[:,None]*s.tc[None]
        inside=(P[:,0]/A)**2+(P[:,1]/B)**2<=1; s.L=(u[inside].max()-u[inside].min())/2; s.u0=(u[inside].max()+u[inside].min())/2
    def sd2(s,x,y):
        e=(np.sqrt((x/s.A)**2+(y/s.B)**2)-1)*min(s.A,s.B)
        return np.maximum(e, x*s.nc[0]+y*s.nc[1]-s.c)
    def chord(s,p):
        v=p[:,0]*s.nc[0]+p[:,1]*s.nc[1]-s.c; u=p[:,0]*s.tc[0]+p[:,1]*s.tc[1]-s.u0
        return u,v,p[:,2]
    def strap(s,p):
        d2=np.abs(s.sd2(p[:,0],p[:,1]))-s.T*0.5
        q=np.stack([d2,np.abs(p[:,2])-s.W+s.T*0.5],-1)
        return np.linalg.norm(np.maximum(q,0),axis=-1)+np.minimum(q.max(-1),0)-s.T*0.5
    def pod(s,p):
        u,v,z=s.chord(p); L=s.L*0.97; top=s.T+0.05; Wp=s.W+0.06; R=0.085
        body=rbox(np.stack([u,v-(top-s.H)/2,z],-1),np.array([L-R,(top+s.H)/2-R,Wp-R]),R)
        chan=rbox(np.stack([u,v-1.0,z],-1),np.array([5,1.0+s.T*0.5,s.W+0.004]),0.0)
        d=np.maximum(body,-chan)
        if s.cap:
            capd=rbox(np.stack([u+L-0.10,v-(s.T+0.055-s.H*0.6)/2,z],-1),
                      np.array([0.055,(s.T+0.055+s.H*0.6)/2-0.045,Wp-0.045]),0.045)
            d=np.minimum(d,capd)
            # small hinge under the cap on the near side
            hinge=rbox(np.stack([u+L+0.03,v+s.H*0.55,z-(Wp-0.05)],-1),np.array([0.03,0.035,0.022]),0.012)
            d=np.minimum(d,hinge)
        return d
    def tail(s,p):
        # the strap's free end folds back over the left side and ends in a rounded tab
        d2=np.abs(s.sd2(p[:,0],p[:,1])+1.1*s.T)-s.T*0.5
        q=np.stack([d2,np.abs(p[:,2])-s.W+0.03],-1)
        d=np.linalg.norm(np.maximum(q,0),axis=-1)+np.minimum(q.max(-1),0)-s.T*0.45
        phi=np.arctan2(p[:,1],p[:,0])%(2*np.pi)
        a0,a1=np.radians(s.tail_from),np.radians(s.tail_to)
        sect=np.maximum(a0-phi,phi-a1)*0.95
        # round the tab corners in (along, across) space
        tab=np.linalg.norm(np.maximum(np.stack([sect+0.18,np.abs(p[:,2])-s.W+0.21],-1),0),axis=-1)-0.18
        return np.maximum(d,np.maximum(sect,tab*0+np.where(sect>-0.18,tab,sect)))
    def scene(s,p):
        a=s.strap(p); b=s.pod(p); c=s.tail(p)
        d=np.minimum(np.minimum(a,b),c)
        part=np.where(d==b,1,np.where(d==c,2,0))
        return d,part

def camera(az,el,roll,N,dist=6.0,fov=0.30,target=(0.2,0.15,0)):
    az,el,roll=np.radians([az,el,roll]); target=np.array(target)
    eye=target+dist*np.array([np.cos(el)*np.sin(az),np.sin(el),np.cos(el)*np.cos(az)])
    f=norm(target-eye); r=norm(np.cross(f,[0,1,0])); u=np.cross(r,f)
    r,u=r*np.cos(roll)+u*np.sin(roll), u*np.cos(roll)-r*np.sin(roll)
    ys,xs=np.mgrid[0:N,0:N]; sx=(xs+0.5)/N*2-1; sy=1-(ys+0.5)/N*2
    D=norm(f[None,None]+(sx[...,None]*r+sy[...,None]*u)*fov).reshape(-1,3)
    return np.broadcast_to(eye,D.shape).copy(),D

def trace(model,O,D,iters=140,eps=6e-4,step=0.8):
    t=np.full(len(D),3.0); hit=np.zeros(len(D),bool); alive=np.ones(len(D),bool)
    for i in range(iters):
        idx=np.where(alive)[0]
        if len(idx)==0: break
        d,_=model.scene(O[idx]+D[idx]*t[idx,None]); t[idx]+=d*step
        h=d<eps; hit[idx[h]]=True; alive[idx[h|(t[idx]>10)]]=False
    return t,hit
