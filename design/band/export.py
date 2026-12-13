import numpy as np, struct
V=np.load('/tmp/rot/vis.npz'); P,N,part,edge,vis,S=V['P'],V['N'],V['part'],V['edge'],V['vis'],V['S']
F,Np=vis.shape
allS=S[vis] if vis.any() else S.reshape(-1,2)
lo=allS.min(0); hi=allS.max(0); span=float((hi-lo).max()*1.04); ctr=(lo+hi)/2
hdr=struct.pack('<4sII',b'UBND',Np,F)+struct.pack('<11f',float(V['az']),float(V['el']),float(V['roll']),float(V['fov']),float(V['dist']),*map(float,V['target']),float(ctr[0]),float(ctr[1]),span)
pts=np.concatenate([P.astype('<f4'),N.astype('<f4')],1).tobytes()
flags=(part.astype(np.uint8)&3)|(edge.astype(np.uint8)<<2)
bits=np.packbits(vis,axis=1,bitorder='little').tobytes()
open('/home/claude/umbra/Umbra/Resources/BandCloud.bin','wb').write(hdr+pts+flags.tobytes()+bits)
print(Np,F,len(hdr)+len(pts)+len(flags)+len(bits), ctr, span)
