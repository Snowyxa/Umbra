# Builds the ghost sprites (24x24) from a hand-set outline per row, shades them, and draws a preview.
import cairosvg,math
N=24
C={'O':'#05080F','D':'#1A2342','M':'#2A3866','L':'#4462A8','H':'#86AEEB','R':'#7FE0FF','K':'#070B16','E':'#ECFAFF','B':'#7FE0FF','P':'#D87BA8','W':'#FFFFFF'}
# row: (first, last) filled body pixel
head={4:(8,14),5:(6,16),6:(5,17),7:(4,18),8:(4,19),9:(3,19),10:(3,20),11:(3,20),12:(3,20),13:(3,20),14:(3,20),15:(3,20)}
whole=dict(head); whole.update({16:(3,20),17:(3,20),18:(2,20),19:(2,21)})
peek=dict(head); peek.update({16:(3,20),17:(2,21),18:(2,21),19:(1,22),20:(0,23),21:(0,23),22:(0,23),23:(0,23)})
horn={}
def make(rows,hem=0,pk=False):
    g=[['.']*N for _ in range(N)]
    def put(y,a,b):
        for x in range(a,b+1): g[y][x]='M'
    for y,(a,b) in rows.items(): put(y,a,b)
    for y,(a,b) in horn.items(): put(y,a,b)
    if not pk:  # three ragged tails that sway
        for k,(a,b,l) in enumerate([(1,7,3),(8,15,4),(16,22,3)]):
            s=[0,1,0,-1][(hem+k)%4]
            for d in range(l):
                y=20+d; w=max(0,(b-a)//2-d)
                m=(a+b)//2+(s if d else 0); put(y,max(0,m-w),min(23,m+w))
    full=[r[:] for r in g]; f=lambda y,x:0<=y<N and 0<=x<N and full[y][x]!='.'
    for y in range(N):
        for x in range(N):
            if not f(y,x): continue
            edge=not(f(y-1,x) and f(y+1,x) and f(y,x-1) and f(y,x+1))
            if pk and y>=17: edge=False
            a,b=rows.get(y,(3,20))
            if edge: g[y][x]='O'
            elif x-a<=2 and y<15: g[y][x]='L'
            elif b-x<=3 or y>=18: g[y][x]='D'
    if pk:
        for x in range(4,19): g[17][x]='L' if x<12 else 'M'
        for y,x in [(19,6),(20,5),(21,5),(22,4),(19,17),(20,18),(21,18),(22,19)]: g[y][x]='M'
    for y,x in [(6,7),(6,8),(7,6),(8,5),(9,5),(5,9),(5,10)]: g[y][x]='H'
    return g
def face(g,eyes='open',look=0,mouth=False):
    # dark visor of the hood, softly rounded
    for y,(a,b) in {8:(6,17),9:(5,18),10:(5,18),11:(5,18),12:(5,18),13:(5,18),14:(5,18),15:(6,17),16:(8,15)}.items():
        for x in range(a,b+1): g[y][x]='K'
    if eyes=='open':
        for s in (0,1):
            m=(lambda x:x) if s==0 else (lambda x:23-x)
            # tall glowing eyes; one pixel off the inner top corner makes them look sure of themselves
            for y,xs in {9:(7,8),10:(7,8,9),11:(7,8,9),12:(7,8,9),13:(7,8,9)}.items():
                for x in xs: g[y][m(x)+look]='E'
            for x in (7,8,9): g[13][m(x)+look]='B'
            g[12][m(9)+look]='B'
    else:
        for s in (0,1):
            m=(lambda x:x) if s==0 else (lambda x:23-x)
            for y,x in [(12,6),(11,7),(11,8),(12,9)]: g[y][m(x)]='E'
    for x in (5,6,17,18): g[14][x]='P'
    if mouth:
        for x in (11,12): g[14][x]='E'; g[15][x]='B'
    else:
        for y,x in [(15,10),(15,11),(15,12),(14,13)]: g[y][x]='E'
        g[16][11]='W'
    return g
def rects(g,ox,oy,s):
    return ''.join(f'<rect x="{ox+x*s}" y="{oy+y*s}" width="{s+.05}" height="{s+.05}" fill="{C[c]}"/>' for y,r in enumerate(g) for x,c in enumerate(r) if c!='.')
def bubble(g,cx,cy,r,i):
    s=2*r*1.08/24
    return f'<clipPath id="c{i}"><circle cx="{cx}" cy="{cy}" r="{r}"/></clipPath><circle cx="{cx}" cy="{cy}" r="{r}" fill="#17222A"/><g clip-path="url(#c{i})">{rects(g,cx-12*s,cy-r-r*.05,s)}</g><circle cx="{cx}" cy="{cy}" r="{r}" fill="none" stroke="#7FE0FF" stroke-opacity=".4" stroke-width="{max(1,r/50)}"/>'
if __name__=='__main__':
    o=''; i=0
    for k,a in enumerate([{},{'eyes':'closed'},{'look':1},{'mouth':True}]): o+=bubble(face(make(peek,pk=True),**a),105+k*205,105,95,k)
    o+=bubble(face(make(peek,pk=True)),855,105,31,9)
    for h in range(3): o+=rects(face(make(whole,h)),920+h*190,12,7.6)
    cairosvg.svg2png(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1500 210"><rect width="1500" height="210" fill="#0B1218"/>{o}</svg>'.encode(),write_to='/tmp/pix.png',output_width=1500)
