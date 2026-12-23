# Draws Umbra's shadow cat, an original character, and writes the looping GIF the app shows. Run: python make.py
import math,os
from PIL import Image,ImageDraw
N=36; FPS=12; LOOP=12.0; GROUND=33
C=dict(body=(27,24,48),dark=(17,15,32),light=(46,40,82),rim=(112,92,196),eye=(150,240,255),core=(240,254,255),
       ear=(92,50,110),fang=(236,240,255),pool=(20,17,38),wisp=(84,70,150))
# Left half of the head; the right half is its mirror. r rim, b body, l light fur, e inner ear.
HEAD='''
..rr........
..rbr.......
..rbbr......
.rbebbr.....
.rbeebbrrrrr
.rbeebbbblll
.rbebbbbbbll
rbbbbbbbbbbb
rbbbbbbbbbbb
rbbbbbbbbbbb
rbbbbbbbbbbb
rbbbbbbbbbbb
rbbbbbbbbbbb
.rbbbbbbbbbb
.rbbbbbbbbbb
..rdbbbbbbbb
...rddbbbbbb
'''.split()
def cat(t,look=0,lids=0,squash=0,mouth=False):
    """The sitting cat on its own layer, feet on GROUND."""
    im=Image.new('RGBA',(N,N)); p=im.load()
    def put(x,y,c):
        if 0<=x<N and 0<=y<N: p[x,y]=C[c]+(255,)
    cx=17
    # tail: a smoky curl that sways, thinning to loose pixels
    pts=[]
    for i in range(34):
        s=i/33; sway=math.sin(t*2.1-s*2.6)*2.0*s
        x=cx+4+8*math.sin(s*1.9)+sway; y=GROUND-2-14*s**1.3
        pts.append((x,y,2.3-1.0*s))
    tail=set()
    for x,y,r in pts:
        for a in range(int(x-3),int(x+4)):
            for b in range(int(y-3),int(y+4)):
                if (a-x)**2+(b-y)**2<=r*r+.3: tail.add((a,b))
    for a,b in tail:
        edge=any(q not in tail for q in((a+1,b),(a-1,b),(a,b-1),(a,b+1)))
        put(a,b,'rim' if edge else 'body')
    # body: a small bean with two front paws
    body=set()
    for y in range(20,GROUND+1):
        k=(y-20)/(GROUND-20); w=5+2.6*math.sin(min(1,k*1.05)*math.pi*.62)
        for x in range(round(cx-w),round(cx+w)): body.add((x,y))
    for x,y in body:
        side=(x-1,y) not in body or (x+1,y) not in body
        put(x,y,'rim' if side else 'body')
    for x in range(cx-3,cx+3):
        for y in range(23,27):
            if abs(x-cx+.5)+(y-23)*.9<3.4: put(x,y,'light')
    for y in range(28,GROUND+1): put(cx-1,y,'dark'); put(cx,y,'dark')
    for x in (cx-6,cx-5,cx-4,cx-3,cx-2,cx+1,cx+2,cx+3,cx+4,cx+5): put(x,GROUND,'rim')
    for x in (cx-4,cx+3): put(x,GROUND-1,'dark')
    # head
    top=5+squash
    m={'r':'rim','b':'body','l':'light','d':'dark','e':'ear'}
    for y,row in enumerate(HEAD):
        for x,ch in enumerate(row):
            if ch=='.': continue
            put(cx-12+x,top+y,m[ch]); put(cx+11-x,top+y,m[ch])
    for x in range(cx-8,cx+8): put(x,top+17,'rim')
    # an ear with a nick in it
    p[cx+9,top+1]=(0,0,0,0)
    # eyes: big slanted glows
    for sgn in (-1,1):
        ex=(cx-9 if sgn<0 else cx+4)
        for y in range(5):
            for x in range(5):
                inner=x if sgn<0 else 4-x        # grows toward the nose
                if y==0 and inner>1: continue    # slanted lid: sly look
                if y==1 and inner>3: continue
                if y==4 and inner in(0,4): continue
                if y<lids*5 and lids<1: continue
                if lids>=1:
                    if y==3: put(ex+x,top+8+y,'eye')
                    continue
                put(ex+x,top+8+y,'eye')
        if lids<.5:
            px=ex+2+look
            for y in(1,2,3): put(px,top+8+y,'dark')
            put(px-1 if look>=0 else px+1,top+9,'core')
    # nose, mouth, one fang
    put(cx-1,top+13,'ear'); put(cx,top+13,'ear')
    for x in(cx-3,cx-2,cx+1,cx+2): put(x,top+15,'dark')
    put(cx-1,top+14,'dark');put(cx,top+14,'dark')
    put(cx+2,top+16,'fang')
    if mouth: put(cx-1,top+15,'ear');put(cx,top+15,'ear');put(cx-3,top+16,'fang')
    return im
def pool(im,x,w,t):
    """The shadow on the floor, with a wobbling rim."""
    p=im.load()
    for y in range(-2,3):
        r=w*math.sqrt(max(0,1-(y/2.6)**2))+math.sin(t*7+y*1.7)*.6
        for a in range(round(x-r),round(x+r)):
            if 0<=a<N: p[a,GROUND+y]=C['pool' if abs(a+.5-x)<r-1.2 and y>-2 else 'rim' if y<=0 else 'wisp']+(255,)
def eyes(im,x,t,up,shut=False):
    """Only a dome with two eyes looks out of the shadow."""
    p=im.load(); h=round(5*up)
    for y in range(h):
        r=6.5*math.sqrt(1-((y+.2)/6)**2)
        for a in range(round(x-r),round(x+r)):
            if 0<=a<N: p[a,GROUND-1-y]=C['rim' if abs(a+.5-x)>r-1.1 or y==h-1 else 'body']+(255,)
    for s in(-1,1):            # ear tips
        for i,row in enumerate(((5,),(4,5),(3,4,5,6))):
            for a in row:
                q=round(x-.5+s*a+(s<0)*0); y=GROUND-h-3+i
                if h>=4 and 0<=q<N: p[q,y]=C['body' if i==2 and a in(4,5) else 'rim']+(255,)
    if h>=4:
        for s in(-4,2):
            for a in range(2):
                for b in range(1 if shut else 2):
                    q=round(x)+s+a
                    if 0<=q<N: p[q,GROUND-3+b]=C['eye']+(255,)
def ease(k): k=max(0,min(1,k)); return k*k*(3-2*k)
# (from, to, where it sits): between them it dives and glides
SITS=((0,3.6,0),(6.6,9.2,3),(11.4,12.6,0))
def frame(t):
    im=Image.new('RGBA',(N,N))
    def sit(dx,sink,now,**k):
        c=cat(now,**k)
        if sink>0:
            cut=Image.new('RGBA',(N,N)); q=c.load(); o=cut.load(); d=round(sink*30)
            for y in range(N):
                for x in range(N):
                    sy=y-d
                    if y<=GROUND and 0<=sy<N:
                        wob=round(math.sin(y*.9+now*9)*1.4*min(1,sink*2)*(y/GROUND))
                        if 0<=x+wob<N: o[x,y]=q[x+wob,sy]
            c=cut
        pool(im,17+dx,8.5+3.5*math.sin(min(1,sink)*math.pi)+(1.5 if sink else 0),now) if sink>0 else None
        im.alpha_composite(c,(dx,0)) if dx>=0 else im.alpha_composite(c.crop((-dx,0,N,N)))
        if sink>0:   # front lip of the pool
            f=Image.new('RGBA',(N,N)); pool(f,17+dx,8.5+3.5*math.sin(min(1,sink)*math.pi)+1.5,now)
            im.alpha_composite(f.crop((0,GROUND,N,N)),(0,GROUND))
    w=2*math.pi/LOOP*4/2.1  # tail sways a whole number of times per loop
    now=t
    dive=.6; rise=.5
    for a,b,dx in SITS:
        if a<=t<b:
            if t>b-dive and b<LOOP: sit(dx,ease((t-b+dive)/dive),now*w,lids=.4)
            elif a>0 and t<a+rise:
                k=(t-a)/rise; sit(dx,1-ease(k),now*w)
            else:
                blink=any(0<=t-x<.17 for x in(1.4,1.75,8.1,11.95)); look=0
                if 2.2<=t<3: look=1
                if 7.3<=t<8: look=-1
                sit(dx,0,now*w,lids=1 if blink else 0,look=look,mouth=7.3<=t<8)
                p=im.load()   # smoke curling off it
                for i in range(3):
                    s=(t/2+i/3)%1; x=round([5,27,22][i]+dx+math.sin(s*5+i)*1.5); y=round([14,10,4][i]-s*9)
                    if s<.75 and 0<=x<N and 0<=y<N and p[x,y][3]==0: p[x,y]=C['wisp']+(255,)
            return im
    # gliding as a shadow
    if t<6.6: k=(t-3.6)/3.0; x=17-6*ease(k*2) if k<.5 else 11+9*ease(k*2-1)
    else: k=(t-9.2)/2.2; x=20+4*ease(k*2.5) if k<.4 else 24-7*ease((k-.4)/.6)
    pool(im,x,8,t)
    up=ease(min(k,1-k)*6); eyes(im,x,t,up,shut=.46<k<.52); 
    f=Image.new('RGBA',(N,N)); pool(f,x,8,t); im.alpha_composite(f.crop((0,GROUND,N,N)),(0,GROUND))
    return im
if __name__=='__main__':
    here=os.path.dirname(os.path.abspath(__file__))
    fs=[frame(i/FPS) for i in range(int(LOOP*FPS))]
    cols=[v for c in C.values() for v in c]; pal=Image.new('P',(1,1)); pal.putpalette([0,0,0]+cols+[0]*(765-len(cols)))
    idx={c:i+1 for i,c in enumerate(C.values())}
    out=[]
    for f in fs:
        g=Image.new('P',(N,N),0); g.putpalette(pal.getpalette()); g.putdata([idx[q[:3]] if q[3] else 0 for q in f.get_flattened_data()]); out.append(g)
    out[0].save(here+'/../../Umbra/Resources/ShadowCat.gif' if os.path.isdir(here+'/../../Umbra/Resources') else here+'/ShadowCat.gif',
        save_all=True,append_images=out[1:],duration=[80 if i%3 else 90 for i in range(len(out))],loop=0,transparency=0,disposal=2,optimize=False)
