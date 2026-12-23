# Draws the ghosts. `python make.py` writes a preview to /tmp/six.png.
# STATE is open, closed, talk, left or right; HEM is 0-2. GhostSprites.swift holds every one of those as text.
import cairosvg,pix
C=dict(pix.C); C.update({'r':'#E0475B','q':'#A32C44','g':'#C9D6DE','s':'#8A9BA4','y':'#E9C46A','t':'#B98D3E','n':'#7A5A2A','w':'#F2F8FC','v':'#C4D3E6','u':'#93A7C6','k':'#070B16','b':'#101828','c':'#3FA9DD','e':'#2360A0','o':'#E8893A','x':'#4B5C6B','z':'#2C3A46'})
N=24
def P(g,items):
    for y,xs,c in items:
        for x in ([xs] if isinstance(xs,int) else xs):
            if 0<=x<N and 0<=y<N: g[y][x]=c
R=range
def body(h=0,pal=None):
    g=pix.make(pix.whole,HEM)
    if pal: g=[[pal.get(c,c) for c in r] for r in g]
    return g
def visor(g):
    for y,(a,b) in {8:(6,17),9:(5,18),10:(5,18),11:(5,18),12:(5,18),13:(5,18),14:(5,18),15:(6,17),16:(8,15)}.items():
        P(g,[(y,R(a,b+1),'k')])
STATE='open'; HEM=0
def closed(c='E',top=11):
    for m in (lambda x:x,lambda x:23-x): P(g_[0],[(top+1,m(6),c),(top,[m(7),m(8)],c),(top+1,m(9),c)])
g_=[None]
def eyes(g,c='E',lo='B',top=9,slant=1,rows=5):
    g_[0]=g
    if STATE=='closed': return closed(c,top+2)
    dx={'left':-1,'right':1}.get(STATE,0)
    for m in (lambda x:x,lambda x:23-x):
        for k in range(rows):
            xs=[7,8,9]
            if k<slant: xs=xs[:len(xs)-(slant-k)]
            P(g,[(top+k,[m(x)+dx for x in xs],lo if k==rows-1 else c)])
def cheeks(g,y=14): P(g,[(y,[5,6,17,18],'P')])
def grin(g,y=15):
    if STATE=='talk': P(g,[(y-1,[11,12],'E'),(y,[10,11,12,13],'r'),(y+1,[11,12],'r')])
    else: P(g,[(y,[10,11,12],'E'),(y-1,13,'E'),(y+1,11,'W')])
def a():  # shadow: hood, sharper look, torn hood edge, fang
    g=body(); visor(g); eyes(g,slant=2); cheeks(g); grin(g); P(g,[(8,[8,15],'M'),(8,[11],'D')]); return g
def b():  # ninja: red band with flying tails, eyes in the slit
    g=body(); P(g,[(y,R(5,19),'k') for y in (10,11,12,13)]); eyes(g,top=10,rows=4,slant=1)
    P(g,[(7,R(4,20),'r'),(8,R(4,20),'r'),(9,R(4,20),'q'),(7,[11,12],'g'),(8,R(10,14),'g'),(9,[11,12],'s')])
    P(g,[(8,[20,21],'r'),(7,[21,22],'r'),(6,[22,23],'r'),(9,[20,21],'q'),(10,[21,22],'q'),(11,[22,23],'q')])
    P(g,[(14,[5,6,17,18],'P')]); return g
def c():  # reaper with a little scythe
    g=body(); visor(g); eyes(g,slant=2); cheeks(g); grin(g)
    P(g,[(y,21,'n') for y in R(3,22)]+[(y,22,'t') for y in R(3,22)])
    P(g,[(2,R(13,23),'g'),(1,R(15,23),'g'),(3,R(11,16),'g'),(4,R(10,13),'g'),(5,[9,10],'s'),(3,[16,17,18],'s'),(2,[22],'s'),(0,R(17,22),'s')])
    P(g,[(15,[20,21,22],'L'),(16,[20,21,22],'M')]); return g
def d():  # shades
    g=body(); visor(g); dx=1 if STATE=='right' else -1 if STATE=='left' else 0
    P(g,[(9,R(4,20),'g')])
    for o in (5,13):
        P(g,[(10,R(o,o+6),'c'),(11,R(o,o+6),'c'),(12,R(o,o+6),'e'),(13,R(o+1,o+5),'e')])
        if STATE!='closed': P(g,[(10,[o+3+dx,o+4+dx],'W'),(11,[o+2+dx,o+3+dx],'W'),(12,o+1+dx if dx>=0 else o+1,'W')])
    P(g,[(10,[11,12],'g')]); cheeks(g,15); grin(g); return g
def e():  # ronin with a straw hat and a katana
    g=body(); visor(g); eyes(g,slant=2,top=10,rows=4); cheeks(g)
    P(g,[(2,R(10,14),'y'),(3,R(8,16),'y'),(4,R(6,18),'y'),(5,R(4,20),'y'),(6,R(2,22),'y'),(7,R(0,24),'t'),(8,R(1,23),'n'),(3,[9,12,15],'t'),(4,[8,12,16],'t'),(5,[6,12,18],'t'),(6,[4,9,15,20],'t')])
    P(g,[(9,R(5,19),'k')]); grin(g)
    P(g,[(19-i//2,[0+i],'g') for i in R(0,14)]); P(g,[(20-i//2,[0+i],'s') for i in R(0,14)]); P(g,[(12,[15,16],'y'),(13,[14,15],'y')]) if 0 else None
    P(g,[(13,14,'y'),(12,14,'y'),(14,14,'y'),(12,15,'r'),(12,16,'q'),(11,17,'r'),(11,18,'q')]) if 0 else None
    return g
def f():  # bone ghost: pale, scar, full fang grin
    pal={'D':'u','M':'v','L':'w','H':'W'}
    g=body(pal=pal)
    for m,s in ((lambda x:x,0),(lambda x:23-x,1)):
        for y,xs in {9:(6,7),10:(6,7,8),11:(6,7,8,9),12:(6,7,8,9),13:(7,8)}.items(): P(g,[(y,[m(x) for x in xs],'k')])
    dx=1 if STATE=='right' else -1 if STATE=='left' else 0
    if STATE!='closed': P(g,[(11,[7+dx,8+dx,15+dx,16+dx],'r'),(12,[7+dx,8+dx,15+dx,16+dx],'r'),(11,[7+dx,15+dx],'W')])
    P(g,[(7,17,'q'),(8,17,'q'),(14,16,'q'),(15,16,'q')])
    P(g,[(14,[4,5,18,19],'P'),(15,R(8,16),'k'),(16,R(9,15),'k'),(15,[9,11,12,14],'W'),(16,[10,13],'r' if STATE=='talk' else 'W')]); return g
def h():  # shadow king: small crown, cape collar
    g=body(); visor(g); eyes(g,slant=2); cheeks(g); grin(g)
    P(g,[(1,[7,11,12,16],'y'),(2,[7,8,11,12,15,16],'y'),(3,R(7,17),'y'),(4,R(7,17),'t'),(3,[9,14],'r'),(3,[11],'B')])
    P(g,[(16,[3,4,5,18,19,20],'r'),(17,R(4,20),'r'),(18,R(6,18),'q'),(17,[11,12],'y')]); return g
def j():  # flame eyes: cold fire
    g=body(); visor(g); g_[0]=g
    if STATE=='closed': closed('B')
    else:
      for m in (lambda x:x,lambda x:23-x):
        P(g,[(12,[m(7),m(8),m(9)],'E'),(11,[m(7),m(8)],'E'),(13,[m(7),m(8),m(9)],'E'),(10,[m(7),m(6)],'B'),(9,m(6),'B'),(11,m(6),'B'),(8,m(5),'B'),(12,m(6),'B')])
    P(g,[(15,R(9,15),'E'),(14,[8,15],'E'),(16,R(10,14) if STATE=='talk' else [10,13],'r' if STATE=='talk' else 'W')]); cheeks(g,14); return g
def k_():  # samurai: helmet with a gold crescent, red mask
    g=body(); visor(g); eyes(g,slant=2,top=10,rows=4)
    P(g,[(4,R(7,17),'z'),(5,R(5,19),'z'),(6,R(4,20),'z'),(7,R(3,21),'x'),(8,R(2,22),'r'),(9,R(1,5),'r'),(9,R(19,23),'r'),(10,R(1,4),'q'),(10,R(20,23),'q'),(11,[1,2],'q'),(11,[21,22],'q')])
    P(g,[(5,[7,8,9],'x'),(6,[6,7],'x'),(1,[6,17],'y'),(2,[6,7,16,17],'y'),(3,[7,8,15,16],'y'),(4,[8,9,10,13,14,15],'y'),(5,R(10,14),'t'),(6,[11,12],'r')])
    P(g,[(14,R(6,18),'r'),(15,R(6,18),'r'),(16,R(8,16),'q')]); 
    if STATE=='talk': P(g,[(15,R(9,15),'k')])
    else: P(g,[(15,[8,15],'W'),(14,[8,15],'W'),(15,R(10,14),'q')])
    return g
def l_():  # little demon
    g=body(); visor(g); eyes(g,c='E',lo='r',slant=2); cheeks(g); grin(g)
    for m in (lambda x:x,lambda x:23-x):
        P(g,[(1,m(3),'g'),(2,[m(3),m(4)],'r'),(3,[m(3),m(4),m(5)],'r'),(4,[m(4),m(5),m(6)],'r'),(5,[m(5),m(6)],'q'),(6,m(5),'q')])
    return g
def m_():  # pirate with an eyepatch
    g=body(); visor(g); eyes(g,slant=1)
    P(g,[(y,R(13,19),'k') for y in R(9,14)]+[(8,R(5,19),'z'),(9,R(14,18),'z'),(10,R(13,19),'z'),(11,R(14,18),'z'),(12,[15,16],'z'),(10,15,'x')]); cheeks(g); grin(g)
    P(g,[(2,R(9,15),'z'),(3,R(6,18),'z'),(4,R(3,21),'z'),(5,R(2,22),'z'),(6,[1,2,3,4,19,20,21,22],'z'),(6,R(5,19),'x'),(1,R(10,14),'x'),(2,[8,15],'x'),(3,[5,18],'x')])
    P(g,[(3,[11,12],'W'),(4,[10,11,12,13],'W'),(4,[11],'W'),(5,[11,12],'W'),(4,[10,13],'g')]); return g
def n_():  # knight: steel helm, blue glow in the slit, feather
    g=body(); P(g,[(4,R(8,16),'x'),(5,R(6,18),'x'),(6,R(5,19),'s'),(7,R(4,20),'s')]+[(y,R(4,20),'s') for y in R(8,17)])
    P(g,[(y,[4,5],'g') for y in R(7,16)]+[(y,[17,18,19],'x') for y in R(7,17)]+[(5,[7,8,9],'g'),(6,[6,7,8],'g'),(16,R(5,19),'x')])
    P(g,[(9,R(5,19),'z'),(10,R(5,19),'k'),(11,R(5,19),'k'),(12,R(5,19),'k'),(13,R(6,18),'z')]); 
    if STATE!='closed':
        dx=1 if STATE=='right' else -1 if STATE=='left' else 0
        P(g,[(10,[7+dx,16+dx],'E'),(11,[7+dx,8+dx,15+dx,16+dx],'E'),(12,[7+dx,8+dx,15+dx,16+dx],'B')])
    P(g,[(15,[9,11,13,15],'k'),(14,[9,11,13,15],'k')]); P(g,[(3,[12,13],'r'),(2,R(12,16),'r'),(1,R(13,18),'r'),(2,[16,17,18],'q'),(3,[17,18,19],'q'),(0,[14,15,16],'r'),(4,[18,19],'q')]); return g
L=[('Shadow',a),('Ninja',b),('Reaper',c),('Shades',d),('Ronin',e),('Bone',f),('King',h),('Cold fire',j),('Samurai',k_),('Demon',l_),('Pirate',m_),('Knight',n_)]
def rect(g,ox,oy,s): return ''.join(f'<rect x="{ox+x*s}" y="{oy+y*s}" width="{s+.06}" height="{s+.06}" fill="{C[c]}"/>' for y,r in enumerate(g) for x,c in enumerate(r) if c!='.')
def draw(out='/tmp/six.png'):
    o=''
    for i,(n,fn) in enumerate(L):
        g=fn(); n=f'{i+1} {n}'; X=(i%4)*330; Y=(i//4)*330
        o+=rect(g,X+25,Y+18,10)
        o+=f'<circle cx="{X+292}" cy="{Y+225}" r="31" fill="#17222A"/>'+rect(g,X+292-28.8,Y+225-31,2.4)
        o+=f'<text x="{X+145}" y="{Y+300}" fill="#EAF4F8" font-family="sans-serif" font-weight="bold" font-size="20" text-anchor="middle">{n}</text>'
    cairosvg.svg2png(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1340 990"><rect width="1340" height="990" fill="#0B1218"/>{o}</svg>'.encode(),write_to=out,output_width=1340)
if __name__=='__main__': draw()
