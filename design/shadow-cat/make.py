# Draws Umbra's shadow cat, an original character, and writes two sheets (12 drawings a second, 12 per row):
# ShadowCat roams and dives (Profile), SittingCat stays put (the Coach button and chat),
# TalkingCat is what she does while the Coach answers. Run: python make.py
import math,os
from PIL import Image,ImageDraw
N=36; FPS=12; LOOP=12.0; GROUND=33
C=dict(body=(158,216,247),dark=(104,172,226),light=(226,246,255),rim=(44,92,168),eye=(22,38,84),core=(255,255,255),
       ear=(255,176,204),fang=(255,255,255),pool=(24,46,92),wisp=(127,224,255),iris=(74,132,222),stripe=(96,164,224))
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
                    if 0<=q<N: p[q,GROUND-3+b]=C['core' if not shut and a==0 and b==0 else 'eye']+(255,)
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
if __name__=='__main__':
    here=os.path.dirname(os.path.abspath(__file__)); COLS=12
    for draw,name,loop in((frame,'ShadowCat',LOOP),(sitting,'SittingCat',LOOP),(talking,'TalkingCat',TALK)):
        n=int(loop*FPS)
        sheet=Image.new('RGBA',(N*COLS,N*((n+COLS-1)//COLS)))
        for i in range(n): sheet.paste(draw(i/FPS),(i%COLS*N,i//COLS*N))
        sheet.save(here+f'/../../Umbra/Resources/{name}.png')
