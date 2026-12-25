# Draws Umbra's shadow cat, an original character, and writes three sheets (12 drawings a second, 12 per row):
# FlyingCat flies around the logo (Profile), SittingCat stays put (the Coach button and chat),
# TalkingCat is what she does while the Coach answers, SleepingCat lies on the Sleep Planner's meter. Run: python make.py
import math,os
from PIL import Image,ImageDraw
N=36; FPS=12; LOOP=12.0; GROUND=33
C=dict(body=(158,216,247),dark=(104,172,226),light=(226,246,255),rim=(44,92,168),eye=(22,38,84),core=(255,255,255),
       ear=(255,176,204),fang=(255,255,255),iris=(74,132,222),stripe=(96,164,224))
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
def cat(t,look=0,lids=0,squash=0,mouth=False,tucked=False,paw=0):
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
        # tucked: close to her side, never wider than her ears, so she looks centred in a round button
        if tucked: x=cx+4+4.2*math.sin(s*1.9)+sway*.4; y=GROUND-2-11*s**1.3
        pts.append((x,y,2.3-1.0*s))
    tail=set()
    for x,y,r in pts:
        for a in range(int(x-3),int(x+4)):
            for b in range(int(y-3),int(y+4)):
                if (a-x)**2+(b-y)**2<=r*r+.3: tail.add((a,b))
    for a,b in tail:
        edge=any(q not in tail for q in((a+1,b),(a-1,b),(a,b-1),(a,b+1)))
        put(a,b,'rim' if edge else 'stripe' if b%5<2 else 'body')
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
    # tabby stripes on its forehead
    for x in (cx-4,cx+3): put(x,top+5,'stripe'); put(x,top+6,'stripe')
    for x in (cx-1,cx): put(x,top+5,'stripe'); put(x,top+6,'stripe'); put(x,top+7,'stripe')
    # big round eyes with a sparkle
    for ex in (cx-9,cx+4):
        if lids>=1:      # a happy closed eye
            for x,y in((0,3),(1,2),(2,2),(3,2),(4,3)): put(ex+x,top+8+y,'eye')
            continue
        lx=max(-1,min(1,look))
        for y in range(6):
            for x in range(5):
                if y in(0,5) and x in(0,4): continue
                if y<lids*5: continue
                put(ex+x,top+7+y,'iris' if y==4 and 0<x<4 else 'eye')
        if lids<.5:
            for x,y in((1+lx,1),(2+lx,1),(1+lx,2),(2+lx,2),(3-(lx>0),4)): put(ex+x,top+7+y,'core')
    # blush, nose and a smile
    for x in (cx-11,cx-10,cx+9,cx+10): put(x,top+13,'ear')
    put(cx-1,top+12,'ear'); put(cx,top+12,'ear')
    if mouth=='small':
        for x in (cx-1,cx): put(x,top+14,'rim'); put(x,top+15,'ear')
    elif mouth=='wide':
        for x in range(cx-3,cx+3): put(x,top+14,'rim')
        for x in range(cx-2,cx+2): put(x,top+15,'eye'); put(x,top+16,'ear')
    elif mouth:
        for x in range(cx-2,cx+2): put(x,top+14,'rim')
        put(cx-1,top+15,'ear'); put(cx,top+15,'ear')
    else:
        for x,y in((-3,13),(-2,14),(-1,13),(0,13),(1,14),(2,13)): put(cx+x,top+y,'rim')
    if paw:                  # one round paw up beside her, waving along with the words
        tip=(cx-10.5-(paw>1),24.0-(paw>1)); arm=set()
        for i in range(12):
            k=i/11; x=cx-6+(tip[0]-cx+6)*k; y=29+(tip[1]-29)*k; r=1.9+.7*k
            arm|={(a,b) for a in range(int(x-4),int(x+5)) for b in range(int(y-4),int(y+5)) if (a-x)**2+(b-y)**2<=r*r+.3}
        for a,b in arm:
            edge=any(q not in arm and q not in body for q in((a+1,b),(a-1,b),(a,b-1),(a,b+1)))
            put(a,b,'rim' if edge else 'light' if (a-tip[0])**2+(b-tip[1])**2<2.6 else 'body')
    return im
def sitting(t):
    """The Coach button's cat: she stays put. Only her tail sways, she blinks, looks around and smiles."""
    w=2*math.pi/LOOP*4/2.1  # tail sways a whole number of times per loop
    blink=any(0<=t-x<.17 for x in(1.4,1.75,5.2,11.2))
    happy=8<=t<9.4          # Umbra jumps here when you switch tabs
    look=1 if 2.6<=t<3.8 else -1 if 6.2<=t<7.2 else 0
    c=cat(t*w,lids=1 if blink or happy else 0,look=look,mouth=happy,tucked=True)
    f=Image.new('RGBA',(N,N)); f.alpha_composite(c,(1,0))  # her face exactly in the middle
    return f
TALK=3.0
# Her mouth, 12 times a second: words with short breaths between them. . shut, s small, o open, w wide
WORDS='.sosw.osow..soswso.wosos...sowos.wo.'
def talking(t):
    """While the Coach answers: her mouth moves, her head nods along and one paw helps explain."""
    i=round(t*FPS); m={'.':False,'s':'small','o':True,'w':'wide'}[WORDS[i%len(WORDS)]]
    paw=(1+(i//3)%2) if 12<=i<26 else 0
    nod=1 if i%9 in(3,4,5) else 0
    c=cat(t*2*math.pi/TALK*2/2.1,lids=1 if i in(8,9,29,30) else 0,look=1 if 14<=i<24 else 0,squash=nod,mouth=m,tucked=True,paw=paw)
    f=Image.new('RGBA',(N,N)); f.alpha_composite(c,(1,0))
    return f
# Flying: bigger cells, because her body and tail stretch out.
F=48
def tube(points):
    out=set()
    for x,y,r in points:
        for a in range(int(x-r-2),int(x+r+3)):
            for b in range(int(y-r-2),int(y+r+3)):
                if (a-x)**2+(b-y)**2<=r*r+.3: out.add((a,b))
    return out
def line(a,b,ra,rb,n=14,bend=0):
    pts=[]
    for i in range(n+1):
        k=i/n; dx,dy=b[0]-a[0],b[1]-a[1]; l=math.hypot(dx,dy) or 1; s=math.sin(k*math.pi)*bend
        pts.append((a[0]+dx*k-dy/l*s,a[1]+dy*k+dx/l*s,ra+(rb-ra)*k))
    return pts
def paint(im,part,fill,rim=True):
    p=im.load()
    for a,b in part:
        if not(0<=a<F and 0<=b<F): continue
        edge=any(q not in part for q in((a+1,b),(a-1,b),(a,b-1),(a,b+1)))
        c='rim' if edge and rim else fill(a,b) if callable(fill) else fill
        p[a,b]=C[c]+(255,)
def head(im,cx,top,look=0,lids=0,mouth=False):
    """The same face as the sitting cat: cut from her drawing, without her body."""
    c=cat(0,look=look,lids=lids,mouth=mouth,tucked=True); q=c.load()
    for y in range(5,23):
        for x in range(5,29):
            inside=False
            row=y-5
            if row<17:
                r=HEAD[row]; i=x-5
                inside=(r[i] if i<12 else r[23-i])!='.'
            else: inside=9<=x<25
            if inside:
                a,b=cx-12+x-5,top+row
                if 0<=a<F and 0<=b<F: im.putpixel((a,b),q[x,y])
def stripes(a,b): return 'stripe' if (a+b)%6<2 else 'body'
def tail(root,phase,heading,length=26,curl=1.5,wave=.75):
    """A long smoky tail: every bit follows the one before it, so waves run down to the tip."""
    x,y=root; pts=[]; n=30
    for i in range(n+1):
        s=i/n; pts.append((x,y,1.5+.9*s*s))
        d=heading+curl*s*s+wave*math.sin(phase-s*4.2)*(.25+s)
        x+=math.cos(d)*length/n; y+=math.sin(d)*length/n
    return tube(pts)
def glide(k):
    """Swimming through the air to the right."""
    im=Image.new('RGBA',(F,F)); w=2*math.pi*k; up=round(math.sin(w)*1.2)
    hip=(18,31-1.6*math.sin(w)); neck=(29,29+up)
    paint(im,tail((hip[0]-2,hip[1]),w,math.pi*1.0,20,2.2,.4),stripes)
    kick=math.sin(w)*2.2
    for o,f in((1.5,-1),(3,1)): paint(im,tube(line((hip[0],hip[1]+o),(hip[0]-7,hip[1]+5+f*kick),2.4,1.7)),'dark' if f<0 else 'body')
    paint(im,tube(line((neck[0]+3,neck[1]+2),(41,34+up-kick*.5),2.2,1.9)),'dark')
    body=tube(line(hip,neck,4.6,5.2,18,1.8+1.2*math.sin(w+1)))
    paint(im,body,lambda a,b:'light' if b>hip[1]+2 and 17<a<29 else stripes(a,b) if b<hip[1]-1 else 'body')
    paint(im,tube(line((neck[0]+1,neck[1]+4),(38,38+up+kick*.5),2.2,2)),lambda a,b:'light' if a>36 else 'body')
    head(im,32,9+up,look=1)
    return im
def hover(k,mouth=False,lids=0,look=0,wave=False):
    """Upright in the air: feet dangle, paws paddle, the tail draws a slow S."""
    im=Image.new('RGBA',(F,F)); w=2*math.pi*k; s=math.sin(w); up=round(s)
    hip=(24+s*.8,35); neck=(24,25+up)
    paint(im,tail((hip[0]+2,hip[1]),w,.45,23,-3.0,.4),stripes)
    for f in(-1,1): paint(im,tube(line((hip[0]+f*2.8,hip[1]),(hip[0]+f*4.2+s*1.2,hip[1]+6+f*s*.9),2.6,2.3)),'body')
    body=tube(line(neck,hip,4.8,5.6,14))
    paint(im,body,lambda a,b:'light' if abs(a-24)<3 and b<hip[1]+1 else 'body')
    for f in(-1,1):
        tip=(24+f*10.5,31+f*s*2) if not(wave and f<0) else (12+math.sin(2*w)*1.6,23)
        if not(wave and f<0): paint(im,tube(line((24+f*3,28+up),tip,2.1,2)),lambda a,b:'light' if abs(a-24)>9 else 'body')
    head(im,24,6+up,look=look,lids=lids,mouth=mouth)
    if wave: paint(im,tube(line((20,29+up),(10+math.sin(2*w)*1.4,25),2.1,2.3)),lambda a,b:'light' if a<12 else 'body')
    return im
def curl(k):
    """Rolled up for a flip: the app turns her round."""
    im=Image.new('RGBA',(F,F)); w=2*math.pi*k
    ring=[(24+15.5*math.cos(a),25+14.5*math.sin(a),2.6-1.0*j/30) for j,a in((j,.55+j/30*3.3+.12*math.sin(w)) for j in range(31))]
    paint(im,tube(ring),stripes)
    paint(im,tube(line((18,33),(30,33),6.2,6.2)),lambda a,b:'light' if 20<a<28 and b<37 else 'body')
    for f in(-1,1): paint(im,tube(line((24+f*7,37),(24+f*3,38),2.6,2.4)),lambda a,b:'light' if b>37 else 'body')
    head(im,24,11,lids=1,mouth=True)
    return im
def flying(i):
    """Row 1 glides, rows 2 and 3 talk upright in the air, row 4 is rolled up for a flip."""
    if i<12: return glide(i/12)
    if i<36: return hover((i-12)/24,wave=True,mouth=(False,'small',True,'wide',True,'small')[(i-12)//2%6],lids=1 if i in(29,30) else 0)
    return curl((i-36)/12)
# Resting on the meter: 4 seconds, 6 drawings a second, her underside on the bottom row of the cell.
REST=24
def sleepy(i):
    """Too little sleep: she sits up with heavy eyes that keep falling shut."""
    c=cat(math.sin(2*math.pi*i/REST)*.5,lids=1 if i in(9,10,11,20) else .5,tucked=True)
    im=Image.new('RGBA',(F,F)); im.paste(c,(F//2-17,F-1-GROUND))
    return im
def asleep(i,zeds):
    """Lying down, chin on her paws, tail around her. Her side goes up and down; the z's drift away."""
    im=Image.new('RGBA',(F,F)); w=2*math.pi*i/REST; up=.9*max(0,math.sin(w))
    paint(im,tube(line((29,39-up/2),(38,40-up/2),8+up/2,6.6+up/2,16)),lambda a,b:'stripe' if a%6<2 and b<38 else 'body')
    paint(im,tube(line((43,41),(27,45),2.4,1.9,24,-2.5)),stripes)
    paint(im,tube(line((10,45.4),(24,45.4),1.9,1.9)),'light')
    head(im,17,28,lids=1)
    for z in range(zeds):
        k=(i/REST+z/zeds)%1; x=round(31+12*k+math.sin(k*6)); y=round(26-18*k); fade=round(255*min(1,k*6,(1-k)*2.5))
        for a,b in((0,0),(1,0),(2,0),(3,0),(2,1),(1,2),(0,3),(1,3),(2,3),(3,3)):
            if x+a<F and y+b>=0: im.putpixel((x+a,y+b),C['stripe']+(fade,))
    return im
if __name__=='__main__':
    here=os.path.dirname(os.path.abspath(__file__)); COLS=12
    def sheet(name,cell,frames):
        im=Image.new('RGBA',(cell*COLS,cell*((len(frames)+COLS-1)//COLS)))
        for i,f in enumerate(frames): im.paste(f,(i%COLS*cell,i//COLS*cell))
        im.save(here+f'/../../Umbra/Resources/{name}.png')
    sheet('SittingCat',N,[sitting(i/FPS) for i in range(int(LOOP*FPS))])
    sheet('TalkingCat',N,[talking(i/FPS) for i in range(int(TALK*FPS))])
    sheet('FlyingCat',F,[flying(i) for i in range(48)])
    sheet('SleepingCat',F,[sleepy(i) for i in range(REST)]+[asleep(i,1) for i in range(REST)]+[asleep(i,3) for i in range(REST)])
