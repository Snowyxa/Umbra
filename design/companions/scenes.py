# Draws the little scene behind each companion in the Coach button, one pixel per point, in Umbra/Resources/Companions.
# The names are the ones of `CoachAnimal` in UmbraKit. Run: python scenes.py
import math,os,random
from PIL import Image,ImageDraw
OUT=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','..','Umbra','Resources','Companions')
def h(x): return tuple(int(x[i:i+2],16) for i in (0,2,4))
def mix(a,b,t): return tuple(round(a[i]+(b[i]-a[i])*t) for i in range(3))
S=38 # points = pixels of the scene
def scene(n):
    random.seed(5); im=Image.new('RGB',(S,S)); d=ImageDraw.Draw(im)
    def bands(cs):
        for y in range(S): d.line([(0,y),(S,y)],fill=h(cs[min(len(cs)-1,y*len(cs)//S)]))
    def dots(c,pts):
        for p in pts: d.point(p,fill=h(c))
    if n=='ice':
        bands(['14285C','1B3673','24478C','2F5AA3'])
        for x,y in [(5,12),(31,8),(19,4),(33,20),(3,22)]:
            d.line([(x-1,y),(x+1,y)],fill=h('BFE4FF')); d.line([(x,y-1),(x,y+1)],fill=h('BFE4FF'))
        d.rectangle([0,33,S,S],fill=h('8FC4EC'))
    if n=='sakura': # a pink cat needs a dark evening sky, not more pink
        bands(['151C36','1C2644','243152','2D3C5E'])
        d.line([(0,9),(10,4),(20,3)],fill=h('0E1326'),width=2)
        for x,y in [(5,8),(12,4),(19,3),(33,12),(3,21)]:
            d.point((x,y),fill=h('FFF0A8'))
            for a,b in ((1,0),(-1,0),(0,1),(0,-1)): d.point((x+a,y+b),fill=h('F2A9C4'))
        d.rectangle([0,34,S,S],fill=h('46587C'))
    # The ones below belong to nobody: you pick them in Settings.
    if n=='night':
        bands(['0B1020','0F162B','141D36','1A2542'])
        dots('DCE6FF',[(5,9),(12,4),(31,6),(35,17),(3,20),(22,3)]); dots('6F7FA8',[(8,15),(28,12),(17,7),(34,25),(2,29)])
        d.rectangle([0,34,S,S],fill=h('24304F'))
    if n=='mist':
        bands(['3A4654','465362','536170','617080'])
        d.polygon([(0,30),(0,22),(8,17),(16,24),(25,16),(S,23),(S,30)],fill=h('4B5968'))
        d.rectangle([0,33,S,S],fill=h('7D8C9B'))
    if n=='dawn':
        bands(['35406B','5E5A84','96788F','CFA08F'])
        d.ellipse([24,14,33,23],fill=h('FFE3B0'))
        d.rectangle([0,33,S,S],fill=h('4A4468'))
    if n=='blossom':
        bands(['5A1B47','6E2453','863260','9C4170'])
        d.line([(0,10),(12,4),(22,3)],fill=h('3B1226'),width=2)
        for x,y in [(6,8),(12,4),(18,3),(23,4),(32,14),(4,21),(34,24)]:
            d.point((x,y),fill=h('FFF0A8'))
            for a,b in ((1,0),(-1,0),(0,1),(0,-1)): d.point((x+a,y+b),fill=h('FFB3CF'))
        d.rectangle([0,34,S,S],fill=h('D987A9'))
    if n=='matcha':
        bands(['1D3A2A','234632','2B543A','346343'])
        for x,y in [(6,11),(31,9),(3,23),(34,21),(19,4)]:
            d.polygon([(x-3,y+1),(x,y-2),(x+3,y-1),(x,y+2)],fill=h('6FA85A')); d.line([(x-2,y+1),(x+2,y-1)],fill=h('B9E08C'))
        d.rectangle([0,34,S,S],fill=h('8A5A3A'))
    if n=='eclipse':
        bands(['3A2A66','4B357D','62468F','7D5A9C'])
        d.ellipse([5,4,32,31],fill=h('FFE7AE')); d.ellipse([7,6,30,29],fill=h('F2C766'))
        dots('FFF3CF',[(3,7),(35,10),(33,3),(2,24),(36,25),(4,16)])
    if n=='pearl':
        bands(['1F4E78','24608A','2C749B','3789AB'])
        for x,y,r in [(5,13,2),(32,8,2),(34,20,1),(3,23,1),(19,4,1)]:
            d.ellipse([x-r,y-r,x+r,y+r],outline=h('BFEFFF')); 
        d.rectangle([0,33,S,S],fill=h('F0C9A8')); dots('FFE8D2',[(4,35),(12,36),(30,35),(24,36)])
    if n=='ginger':
        bands(['1C4A63','22647A','2F8290','4FA39F'])
        d.ellipse([23,4,35,16],fill=h('FFE9A8'))
        d.polygon([(0,34),(0,26),(9,20),(18,28),(28,22),(S,30),(S,34)],fill=h('17505C'))
        d.rectangle([0,33,S,S],fill=h('123F4A'))
    if n=='panda':
        bands(['A9D98A','98CC79','86BE69','74AE5B'])
        for x in (3,9,30,35):
            d.line([(x,0),(x,S)],fill=h('4C8A3F'),width=2)
            for y in range(4+x%5,S,8): d.line([(x-1,y),(x+1,y)],fill=h('D3F0B4'))
        for x,y in [(13,6),(25,9),(27,4)]: d.line([(x-2,y+1),(x+2,y-1)],fill=h('3B7434'))
        d.rectangle([0,34,S,S],fill=h('3F7A38'))
    if n=='polarBear':
        bands(['0F2140','13294F','18335F','1E3E70'])
        for x in range(S):
            y=7+3*math.sin(x/5); 
            for k in range(6): d.point((x,int(y+k)),fill=mix(h('5FE3B0'),h('18335F'),k/6))
        dots('FFFFFF',[(4,3),(20,2),(34,4),(33,19),(3,20)])
        d.polygon([(0,34),(0,27),(7,23),(12,30),(26,30),(33,25),(S,28),(S,34)],fill=h('5C9CC9'))
        d.rectangle([0,33,S,S],fill=h('CFE9F7'))
    return im
for name in ['ice','sakura','matcha','eclipse','pearl','ginger','panda','polarBear']:
    scene(name).save(os.path.join(OUT,name+'-scene.png'))
for name in ['night','mist','dawn','blossom']: # `CoachBackdrop.Scene` in UmbraKit
    scene(name).save(os.path.join(OUT,'backdrop-'+name+'.png'))
