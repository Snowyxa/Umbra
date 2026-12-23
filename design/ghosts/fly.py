# Umbra's flying shadow, 40 x 40 pixels, facing right. Every frame is drawn from shapes, so the flip is real pixel art too.
import math
from PIL import Image,ImageDraw
N=40
C={'O':'#04070D','D':'#161D3A','M':'#28366A','L':'#4663B0','K':'#070B16','E':'#ECFAFF','B':'#7FE0FF','P':'#D87BA8','W':'#FFFFFF','r':'#E8485E','q':'#A32C44','y':'#E9C46A'}
def frame(phase=0,turn=0,face='open',lean=0):
    g=[['.']*N for _ in range(N)]
    w=lambda o,a: a*math.sin(phase*2*math.pi+o)
    a=math.radians(turn+lean); ca,sa=math.cos(a),math.sin(a); cx,cy=20,19
    def rot(p): return [(cx+(x-cx)*ca-(y-cy)*sa, cy+(x-cx)*sa+(y-cy)*ca) for x,y in p]
    def poly(p,c,only=None):
        p=rot(p)
        for y in range(N):
            for x in range(N):
                X,Y=x+.5,y+.5; k=False
                for i in range(len(p)):
                    (x1,y1),(x2,y2)=p[i],p[i-1]
                    if (y1>Y)!=(y2>Y) and X<(x2-x1)*(Y-y1)/(y2-y1)+x1: k=not k
                if k and (only is None or g[y][x] in only): g[y][x]=c
    # scarf ribbons stream behind, under everything
    poly([(14,19),(9,19+w(0,1)),(5,17+w(-1,2)),(1,18+w(-2,3)),(1.5,21+w(-2,3)),(6,20.5+w(-1,2)),(10,22+w(0,1)),(14,22)],'r')
    poly([(14,21),(10,22.5+w(.5,1)),(5,23+w(-.6,2)),(5.5,25.5+w(-.6,2)),(10,25+w(.5,1)),(14,23.5)],'q')
    # cape with three torn points
    t1,t2,t3=w(0,1.6),w(-1.1,2),w(-2.2,2.4)
    poly([(14,20),(26,21),(26.5,26),(23,29.5),(20,35+t1),(17.5,30.5),(12.5,36+t2),(12,30),(5.5,33.5+t3),(9,26.5)],'M')
    poly([(20,21),(26,21),(26.5,26),(23,29.5),(20,35+t1),(18.5,31),(22,26)],'D',only='M')
    poly([(14,20),(9,26.5),(5.5,33.5+t3),(10,28),(15,23)],'L',only='M')
    # little hands
    h=w(1,1.2); poly([(24,23.5),(29.5,22.5+h),(32.5,24+h),(30,26.5+h),(25,27)],'L'); poly([(18,25),(20,28.5-h),(17,30-h),(14.8,27-h/2)],'L')
    # hood, tip folded back
    tip=w(-.4,1.6)
    poly([(32,11),(29.5,6),(24,3),(17,3),(10,4),(3,1.5+tip),(6,6.5+tip/2),(9,11),(9.5,16),(13,20.5),(20,22.5),(27,21.5),(31.5,17)],'M')
    poly([(3,1.5+tip),(6,6.5+tip/2),(9,11),(9.5,16),(12,14),(12.5,9.5),(16,6),(23,4.3),(17,3),(10,4)],'L',only='M')
    poly([(9.5,16),(13,20.5),(20,22.5),(27,21.5),(31.5,17),(24,20),(16,19),(12,14)],'D',only='M')
    poly([(30.5,10),(27,7),(20,7),(15.5,10),(15,15.5),(18.5,19.5),(26,20),(30.5,16.5),(31.3,13)],'K')
    if face=='closed':
        for x in (17.2,25.2): poly([(x,14),(x+2.2,11.4),(x+4.4,14),(x+3.6,14.6),(x+2.2,13),(x+.8,14.6)],'E')
    else:
        poly([(17,8.7),(19.3,9.6),(22,12),(22,15.6),(18,15.6),(17,14)],'E'); poly([(17.2,13.8),(22,13.8),(22,15.7),(18,15.7)],'B')
        poly([(29.6,9.2),(28,9.8),(25.4,12),(25.4,15.6),(28.8,15.6),(29.6,14)],'E'); poly([(25.4,13.8),(29.6,13.8),(28.8,15.7),(25.4,15.7)],'B')
    poly([(15.5,15.8),(17.6,15.8),(17.6,17),(15.8,17)],'P')
    if face=='talk': poly([(22,16.6),(26,16.6),(25.4,19.4),(22.6,19.4)],'r')
    else: poly([(21,17),(25,17.2),(26.5,16),(27.4,16.6),(25.8,18.3),(24,18.4),(23.4,19.8),(22.6,18.4),(21,18)],'E')
    # knot
    poly([(12.5,18.5),(16,20.7),(22,22),(28,20.8),(28,23),(22,24.6),(15,23.2),(12,21)],'r'); poly([(14,22),(22,23.6),(28,22),(28,23.2),(22,24.8),(15,23.4)],'q',only='r')
    s=[r[:] for r in g]
    for y in range(N):
        for x in range(N):
            if s[y][x]=='.' and any(0<=y+b<N and 0<=x+d<N and s[y+b][x+d]!='.' for b,d in((0,1),(1,0),(0,-1),(-1,0))): g[y][x]='O'
    return g
def img(g,flip=False):
    im=Image.new('RGBA',(N,N))
    for y in range(N):
        for x in range(N):
            if g[y][x]!='.': im.putpixel((x,y),tuple(int(C[g[y][x]][i:i+2],16) for i in(1,3,5))+(255,))
    return im.transpose(0) if flip else im
def preview():
    sheet=Image.new('RGBA',(40*7*4,40*3*4+8),'#0F171D')
    fr=[frame(i/7) for i in range(7)]+[frame(i/7,-i*360/12,'closed' ) for i in range(12)][:12]+[frame(0,0,'closed'),frame(0,0,'talk')]
    for i,g in enumerate(fr): im=img(g).resize((160,160),0); sheet.paste(im,((i%7)*160,(i//7)*160),im)
    sheet.save('/tmp/fly.png')
if __name__=='__main__': preview()
