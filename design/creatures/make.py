# Draws Umbra's creatures and writes them to Umbra/Views/CreatureSprites.swift. Run: python make.py
# Each one has 8 flying drawings, 12 for a flip, one with its eyes closed and one talking.
import os,re
import fly,dragon
target=os.path.join(os.path.dirname(os.path.abspath(__file__)),'../../Umbra/Views/CreatureSprites.swift')
def frames(f): return [f(i/8) for i in range(8)]+[f(i/6,-i*30,'closed') for i in range(12)]+[f(0,0,'closed'),f(.2,0,'talk')]
out=[]; used=set()
for name,f in (('dragon',dragon.frame),('shadow',fly.frame)):
    rows=['/'.join(''.join(r) for r in g) for g in frames(f)]; used|=set(''.join(rows))
    out.append(f'        case .{name}: return """\n'+'\n'.join('            '+r for r in rows)+'\n            """')
t=open(target).read()
t=re.sub(r'(private static let palette.*? = \[\n).*?\n    \]',lambda m:m[1]+'\n'.join(f'        "{k}": 0x{fly.C[k][1:]},' for k in sorted(used-set('./')))+'\n    ]',t,flags=re.S)
i=t.index('        switch self {\n')
open(target,'w').write(t[:i]+'        switch self {\n'+'\n'.join(out)+'\n        }\n    }\n}\n')
