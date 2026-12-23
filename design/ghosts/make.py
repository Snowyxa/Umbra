# Draws Umbra's ghosts, 32 x 32 pixels. `python make.py` writes a preview and Umbra/Views/GhostSprites.swift.
import cairosvg,os,re,fly
N=32
C={'O':'#04070D','D':'#161D3A','M':'#263463','L':'#3F5AA0','H':'#7FA5E6','K':'#070B16','E':'#ECFAFF','B':'#7FE0FF','P':'#D87BA8','W':'#FFFFFF','r':'#E0475B','q':'#A32C44','I':'#0F1530','y':'#E9C46A'}
def inside(p,x,y):
    c=False
    for i in range(len(p)):
        (a,b),(d,e)=p[i],p[i-1]
        if (b>y)!=(e>y) and x<(d-a)*(y-b)/(e-b)+a: c=not c
    return c
def fill(g,p,c,only=None):
    for y in range(N):
        for x in range(N):
            if inside(p,x+.5,y+.5) and (only is None or g[y][x] in only): g[y][x]=c
def mir(p): return p+[(32-x,y) for x,y in reversed(p)]
def outline(g):
    s=[r[:] for r in g]
    for y in range(N):
        for x in range(N):
            if s[y][x]=='.' and any(0<=y+a<N and 0<=x+b<N and s[y+a][x+b]!='.' for a,b in((0,1),(1,0),(0,-1),(-1,0))): g[y][x]='O'
def put(g,it):
    for y,xs,c in it:
        for x in xs: g[y][x]=c
STATE='open'  # open, closed, talk, left or right
HEM=0         # 0-2: the lower edge sways
def sway(g):
    d=(0,1,-1)[HEM]
    for y in range(26,N):
        r=g[y]; g[y]=(['.']+r[:-1]) if d>0 else (r[1:]+['.']) if d<0 else r
    return g
def eyes(g,y,l,w=4,h=5,sl=2,lo='B'):
    if STATE=='closed':
        for m in(lambda x:x,lambda x:31-x): put(g,[(y+3,[m(l)],'E'),(y+2,[m(l+i) for i in range(1,w-1)],'E'),(y+3,[m(l+w-1)],'E')])
        return
    dx={'left':-1,'right':1}.get(STATE,0)
    for m in(lambda x:x,lambda x:31-x):
        for k in range(h):
            for i in range(w):
                if i>=w-max(0,sl-k): continue
                if k==h-1 and i==0: continue
                g[y+k][m(l+i)+dx]=lo if k>=h-2 and not(k==h-2 and i<w-1) or k==h-1 else 'E'
def mouth(g,y):
    if STATE=='talk': return put(g,[(y-1,[15,16],'E'),(y,[14,15,16,17],'r'),(y+1,[15,16],'r')])
    put(g,[(y,[14,15,16],'E'),(y-1,[17],'E'),(y+1,[15],'W')])
def new(): return [['.']*N for _ in range(N)]
def s1(): # cloak: peaked hood, wide jagged cape
    g=new()
    fill(g,mir([(16,1),(12,5),(8,8),(6,13),(7,18),(3,22),(0.6,29),(4,27),(6,31),(10,27),(13,30.5),(16,27)]),'M')
    fill(g,[(16,1),(20,5),(24,8),(26,13),(25,18),(29,22),(31.4,29),(28,27),(26,31),(22,27),(19,30),(18,20),(22,17),(22,11)],'D','M')
    fill(g,[(16,1),(12,5),(8,8),(6,13),(7,18),(8,18),(8,13),(10,9),(14,6)],'L','M')
    fill(g,mir([(16,6),(11,10),(9,14),(10,18.5),(13,20),(16,20)]),'K'); outline(g)
    eyes(g,11,10); mouth(g,18); put(g,[(16,[9,10,21,22],'P'),(21,range(10,22),'r'),(22,range(12,20),'q'),(22,[15,16],'y'),(23,[15,16],'y')]); return sway(g)
def s2(): # twin points, wisp tail
    g=new()
    fill(g,[(3,2),(9,6),(16,6.5),(23,6),(29,2),(28.5,10),(29,16),(26,21),(22,24),(20,27),(23,29),(27,28),(24,31.5),(18,31),(14,27),(10,24),(5,21),(3,16),(3.5,10)],'M')
    fill(g,[(29,2),(28.5,10),(29,16),(26,21),(22,24),(20,27),(23,29),(27,28),(24,31.5),(19,31),(17,26),(21,21),(25,16),(25,7)],'D','M')
    fill(g,[(3,2),(9,6),(14,6.5),(7,9),(5,14),(4.5,18),(3,16),(3.5,10)],'L','M')
    fill(g,mir([(16,10),(9,9.5),(6,12),(6,17),(9,20.5),(16,21)]),'K'); outline(g)
    put(g,[(5,[5,26],'q'),(6,[6,25],'q')]); eyes(g,11,8,5,6,2); mouth(g,18); put(g,[(18,[7,8,23,24],'P')]); return sway(g)
def s3(): # spiky shadow, claws
    g=new()
    fill(g,[(16,0.5),(18.5,5),(23,1.5),(23.5,6.5),(29.5,5),(27,10.5),(31.5,13),(27.5,16),(29,20),(25,21),(24,26),(20,24),(16,31.5),(12,24),(8,26),(7,21),(3,20),(4.5,16),(0.5,13),(5,10.5),(2.5,5),(8.5,6.5),(9,1.5),(13.5,5)],'M')
    fill(g,[(23,1.5),(23.5,6.5),(29.5,5),(27,10.5),(31.5,13),(27.5,16),(29,20),(25,21),(24,26),(20,24),(16,31.5),(17,22),(24,18),(24,10),(20,7)],'D','M')
    fill(g,[(2.5,5),(8.5,6.5),(9,1.5),(13.5,5),(13,7),(8,10),(7,16),(4.5,16),(0.5,13),(5,10.5)],'L','M')
    fill(g,mir([(16,9),(10,9),(7.5,12),(8,17),(11,20.5),(16,21)]),'K'); outline(g)
    eyes(g,11,9,5,5,3); put(g,[(20,range(13,19),'r')] if STATE=='talk' else []); put(g,[(17,[10,21],'E'),(18,range(11,21),'E'),(19,[12,15,16,19],'E'),(16,[8,9,22,23],'P')]); return sway(g)
def s4(): # chibi: big folded hood, scarf, tiny hands
    g=new()
    fill(g,[(5,4),(1,2),(1.5,7),(4,11),(3.5,17),(7,21),(25,21),(28.5,17),(28,11),(24,6),(17,3.5),(10,3)],'M')
    fill(g,[(9,21),(23,21),(26,28),(23,27),(21,31),(18,28.5),(16,31),(14,28.5),(11,31),(9,27),(6,28)],'D')
    fill(g,[(28.5,17),(28,11),(24,6),(19,4),(24,9),(25,15),(22,21),(25,21)],'D','M')
    fill(g,[(5,4),(1,2),(1.5,7),(4,11),(5,14),(6,10),(9,6),(15,4),(10,3)],'L','M')
    fill(g,mir([(16,7),(10,8),(6.5,11),(6.5,16),(9,19.5),(16,20)]),'K')
    fill(g,[(5.5,22),(8,21),(10,24),(7.5,26)],'M'); fill(g,[(26.5,22),(24,21),(22,24),(24.5,26)],'M'); outline(g)
    eyes(g,10,8,5,6,2); mouth(g,17); put(g,[(17,[7,8,23,24],'P'),(20,range(8,24),'r'),(21,range(8,24),'r'),(22,range(9,23),'q'),(21,[24,25],'r'),(22,[25,26,27],'r'),(23,[27,28,29],'q')]); return sway(g)
L=[('A  Cloak',s1),('B  Twin points',s2),('C  Spiky',s3),('D  Scarf',s4)]
def rect(g,ox,oy,s): return ''.join(f'<rect x="{ox+x*s}" y="{oy+y*s}" width="{s+.06}" height="{s+.06}" fill="{C[c]}"/>' for y,r in enumerate(g) for x,c in enumerate(r) if c!='.')
if __name__=='__main__':
    o=''
    for i,(n,f) in enumerate(L):
        g=f(); X=i*340
        o+=rect(g,X+22,20,9.3)+f'<circle cx="{X+270}" cy="365" r="31" fill="#1B272F"/>'+rect(g,X+270-28,365-28,1.75)+f'<text x="{X+30}" y="373" fill="#EAF4F8" font-family="sans-serif" font-weight="bold" font-size="24">{n}</text>'
    cairosvg.svg2png(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1360 410"><rect width="1360" height="410" fill="#0F171D"/>{o}</svg>'.encode(),write_to='/tmp/shape.png',output_width=1360)

    names=['cloak','points','spiky','scarf']; root=os.path.join(os.path.dirname(os.path.abspath(__file__)),'../../Umbra/Views/GhostSprites.swift')
    if os.path.exists(root):
        t=open(root).read(); out=[]; used=set()
        for key,(_,f) in zip(names,L):
            fr=[]
            for st,h in [('open',0),('open',1),('open',2),('closed',0),('talk',0),('left',0),('right',0)]:
                STATE,HEM=st,h; fr.append('/'.join(''.join(r) for r in f()))
            used|=set(''.join(fr)); out.append(f'        case .{key}: return """\n'+'\n'.join('            '+x for x in fr)+'\n            """')
        # The flyer: 8 flying, 12 turning over, then eyes closed and talking.
        fr=[fly.frame(i/8) for i in range(8)]+[fly.frame(i/6,-i*30,'closed') for i in range(12)]+[fly.frame(0,0,'closed'),fly.frame(0,0,'talk')]
        fr=['/'.join(''.join(r) for r in g) for g in fr]; used|=set(''.join(fr)); C.update(fly.C); names.insert(0,'flyer')
        out.insert(0,'        case .flyer: return """\n'+'\n'.join('            '+x for x in fr)+'\n            """')
        t=re.sub(r'    case [a-z][\w, ]+\n\n    var id','    case '+', '.join(names)+'\n\n    var id',t,count=1)
        t=re.sub(r'(private static let palette.*? = \[\n).*?\n    \]',lambda m:m[1]+'\n'.join(f'        "{k}": 0x{C[k][1:]},' for k in sorted(used-set('./')))+'\n    ]',t,flags=re.S)
        i=t.index('        switch self {\n'); t=t[:i]+'        switch self {\n'+'\n'.join(out)+'\n        }\n    }\n}\n'
        open(root,'w').write(t)
