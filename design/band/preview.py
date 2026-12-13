import numpy as np, cairocffi as cairo, math, sys
V=np.load('/tmp/rot/vis.npz'); P,N,w,part,vis,S,EG=V['P'],V['N'],V['w'],V['part'],V['vis'],V['S'],V['edge']
F=len(vis)
# camera bases for lighting
sys.path.insert(0,'/tmp/rot'); 
def basis(a):
    az,el,roll=np.radians([a,float(V['el']),float(V['roll'])]); t=V['target']
    eye=t+6*np.array([np.cos(el)*np.sin(az),np.sin(el),np.cos(el)*np.cos(az)])
    f=(t-eye)/np.linalg.norm(t-eye); r=np.cross(f,[0,1,0]); r/=np.linalg.norm(r); u=np.cross(r,f)
    return eye,f,r*np.cos(roll)+u*np.sin(roll), u*np.cos(roll)-r*np.sin(roll)
allS=S.reshape(-1,2); lo=allS.min(0); hi=allS.max(0); span=(hi-lo).max()*1.04; ctr=(lo+hi)/2
def frame(k,px=500):
    s=cairo.ImageSurface(cairo.FORMAT_ARGB32,px,px); c=cairo.Context(s); c.set_source_rgb(0.055,0.059,0.071); c.paint()
    eye,f,r,u=basis(float(V['az'])+360*k/F)
    L=0.35*r+0.85*u-0.5*f; L/=np.linalg.norm(L)
    lam=np.clip((N*L).sum(1),0,1); view=-(P-eye); view/=np.linalg.norm(view,axis=1)[:,None]
    spec=np.clip((N*((L+view)/np.linalg.norm(L+view,axis=1)[:,None])).sum(1),0,1)
    sil=1-np.abs((N*view).sum(1))
    a=np.clip(np.where(part==1,0.45+0.4*lam+0.8*spec**30,0.25+0.75*lam**1.3)+0.5*sil**4,0,1)
    a=np.where(EG,np.maximum(a,0.8),a)
    idx=np.where(vis[k])[0]
    for i in idx:
        x=(S[k,i,0]-ctr[0])/span*px+px/2; y=(-(S[k,i,1]-ctr[1]))/span*px+px/2
        c.set_source_rgba(1,1,1,a[i]); c.arc(x,y,0.95*px/600,0,2*math.pi); c.fill()
    return s
for k in (0,15,30,60,90):
    frame(k).write_to_png(f'/tmp/rot/f{k}.png')
