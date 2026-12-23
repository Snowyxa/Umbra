# Umbra's baby ice dragon, 44 x 44 pixels, facing right. Drawn from shapes, so the flip is real pixel art too.
import math
import fly
from PIL import Image
N=44   # two spare pixels around it, so horns and wings never get cut off in a flip
C={'N':'#1B2A6B','a':'#C4ECFF','b':'#8EC5F7','c':'#5A86DE','d':'#3D55B8','e':'#EFFBFF','k':'#0A1130','w':'#FFFFFF','h':'#DDE6F5','j':'#9FB0D6','p':'#FF9EC0','t':'#7FE0FF'}
fly.C.update(C)
def frame(phase=0,turn=0,face='open'):
    g=[['.']*N for _ in range(N)]; w=lambda o,a:a*math.sin(phase*2*math.pi+o)
    a=math.radians(turn); ca,sa=math.cos(a),math.sin(a); cx,cy=20,20
    def poly(p,c,only=None):
        p=[(cx+(x-cx)*ca-(y-cy)*sa,cy+(x-cx)*sa+(y-cy)*ca) for x,y in p]
        p=[(x+2,y+2) for x,y in p]
        for y in range(N):
            for x in range(N):
                X,Y=x+.5,y+.5; k=False
                for i in range(len(p)):
                    (x1,y1),(x2,y2)=p[i],p[i-1]
                    if (y1>Y)!=(y2>Y) and X<(x2-x1)*(Y-y1)/(y2-y1)+x1: k=not k
                if k and (only is None or g[y][x] in only): g[y][x]=c
    f=math.sin(phase*2*math.pi)          # 1 = wings up, -1 = wings down
    def wing(ox,oy,dark):
        up=lambda x,y:(ox+x, oy+y*(.35+.65*f) if f>-.2 else oy-y*(.35+.65*-f)*.8)
        m,e=('d','N') if dark else ('c','d')
        poly([up(0,0),up(-3,-9),up(-8,-15),up(-10,-9),up(-15,-9),up(-13,-4),up(-15,0),up(-8,1),(ox-1,oy+4)],m)
        poly([up(0,0),up(-3,-9),up(-8,-15),up(-5.5,-8),up(-3,-1)],e if dark else 'b')
        if not dark: poly([up(-2,0),up(-10,-9),up(-9,-9.6),up(-1,-1)],'d'); poly([up(-2,1),up(-15,0),up(-14,-1),up(-1,-.4)],'d')
    wing(20,18,True)
    # short thick tail with ice spikes
    s=w(-1,1.6)
    poly([(15,26),(10,31+s*.4),(6,31+s),(3,28+s),(2.5,33+s),(6,36+s),(12,36+s*.4),(18,32)],'b')
    poly([(2.5,33+s),(6,36+s),(12,36+s*.4),(18,32),(15,31),(10,34+s*.4),(5,33.6+s)],'c',only='b')
    for x,y in ((7.5,30.6),(11.5,29.4)): poly([(x-1.8,y+s*.6+.8),(x,y-3.4+s*.6),(x+1.8,y+s*.6+.8)],'e')
    # legs, body, belly
    h=w(1,.9)
    poly([(15,29),(20,30),(20.5,34+h),(18,35.5+h),(14.5,34+h)],'c'); poly([(22,29),(26,28),(27,32-h),(25,34-h),(21.5,33-h)],'b')
    poly([(14,21),(20,18),(27,20),(28,26),(25.5,31),(19,32.5),(14,30),(12.5,25.5)],'b'); poly([(14,21),(12.5,25.5),(14,30),(19,32.5),(18,28),(16.5,24)],'c',only='b')
    poly([(23,21),(28,21),(28.4,26),(26,31),(22,31),(21.5,26)],'e',only='b')
    for y in (24,27): poly([(21.5,y),(29,y),(29,y+.9),(21.5,y+.9)],'t',only='e')
    wing(16.5,22.5,False)
    # arms
    poly([(24,22),(28,23+h),(31,22+h),(32,24.5+h),(28,26+h),(23.5,25)],'b')
    # horns, swept back
    poly([(18,8),(13,5),(8,1),(9.5,6),(14,11)],'j'); poly([(22,6),(17.5,3),(13.5,-.5),(14.5,4),(18,8.6)],'h')
    # head with a short snout, cheek spikes
    poly([(15,16),(10.5,15),(13.5,18.4),(10.8,20),(16,21)],'c')
    poly([(17,6.5),(23,4.5),(29,6),(32.5,10),(36.5,12.5),(37.5,16),(35.5,19),(29,21.8),(21,22),(15.5,19.5),(13.5,14.5),(14.5,9.5)],'a')
    poly([(13.5,14.5),(15.5,19.5),(21,22),(29,21.8),(35.5,19),(29,19.6),(21,19.4),(17,16.5),(15.5,10),(14.5,9.5)],'b',only='a')
    poly([(20,6),(23,5),(27,6),(23,7.4)],'e',only='a'); poly([(34.6,13),(35.8,13),(35.8,14.2),(34.6,14.2)],'d')
    if face=='closed':
        for x in (19.5,28.5): poly([(x,14.5),(x+2,12),(x+4,14.5),(x+3.2,15.2),(x+2,13.6),(x+.8,15.2)],'N')
    else:
        # a sloping brow over big shining eyes
        poly([(18.6,9),(21,9.6),(24.4,12),(24.4,16.6),(19.8,16.6),(18.6,15)],'k'); poly([(19,15),(24,15),(24,16.6),(20,16.6)],'t')
        poly([(20,10.6),(22,11.4),(22,13.4),(20,13.4)],'w')
        poly([(32,9.6),(30.6,10),(28.4,12),(28.4,16.4),(31,16.4),(32,15)],'k'); poly([(28.4,15),(32,15),(31,16.4),(28.4,16.4)],'t'); poly([(29.2,11.6),(30.6,11.6),(30.6,13.4),(29.2,13.4)],'w')
    poly([(16.6,16.6),(19,16.6),(19,18),(16.8,18)],'p')
    if face=='talk': poly([(27,18),(33,17.6),(32,20.6),(28,20.8)],'k'); poly([(28.6,19.4),(31.6,19.4),(31,20.7),(28.8,20.7)],'p')
    else: poly([(25.5,18),(30,18.8),(35,17.4),(35.4,18.2),(30,20),(25.5,19)],'N'); poly([(31,18.8),(33.4,18.2),(32.4,21)],'w')
    q=[r[:] for r in g]
    for y in range(N):
        for x in range(N):
            if q[y][x]=='.' and any(0<=y+b<N and 0<=x+d<N and q[y+b][x+d]!='.' for b,d in((0,1),(1,0),(0,-1),(-1,0))): g[y][x]='N'
    return g
if __name__=='__main__':
    sh=Image.new('RGBA',(1232,528),'#0F171D')
    fr=[frame(i/7) for i in range(7)]+[frame(i/6,-i*30,'closed') for i in range(12)]+[frame(0,0,'closed'),frame(.2,0,'talk')]
    for i,g in enumerate(fr): im=fly.img(g).resize((176,176),0); sh.paste(im,((i%7)*176,(i//7)*176),im)
    sh.save('/tmp/dragon.png')
