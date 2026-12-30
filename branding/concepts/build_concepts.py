"""Five drawn directions plus the final logo, which comes from branding/source/build.py."""
import re,math
def f(v): 
    s=f'{v:.3f}'.rstrip('0').rstrip('.'); return '0' if s in('-0','') else s
N={'M':2,'L':2,'H':1,'V':1,'C':6,'A':7,'Z':0}
def parse(d):
    out=[]
    for c,a in re.findall(r'([MLHVCAZ])([^MLHVCAZ]*)',d):
        n=[float(x) for x in re.findall(r'-?\d*\.?\d+(?:e-?\d+)?',a)]
        if c=='Z': out.append(('Z',[])); continue
        k=N[c]
        for i in range(0,len(n),k): out.append(('L' if c=='M' and i else c,n[i:i+k]))
    return out
def tf(d,s=1,dx=0,dy=0):
    r=''
    for c,n in parse(d):
        if c in'ML': n=[n[0]*s+dx,n[1]*s+dy]
        elif c=='H': n=[n[0]*s+dx]
        elif c=='V': n=[n[0]*s+dy]
        elif c=='C': n=[v*s+(dy if i%2 else dx) for i,v in enumerate(n)]
        elif c=='A': n=[n[0]*s,n[1]*s,n[2],n[3],n[4],n[5]*s+dx,n[6]*s+dy]
        r+=c+' '.join(f(v) for v in n)
    return r
def lift_H(t=24,W=84,R=36,bar=37,g=7):
    """h with the right stem lifted off. t weight, R outer shoulder radius, bar = y of crossbar top, g gap."""
    cx,cy=W-R,bar+R; r=R-t; q=R+g
    base=f'M0 0H{f(t)}V{f(bar)}H{f(cx)}A{f(R)} {f(R)} 0 0 1 {f(W)} {f(cy)}V100H{f(W-t)}V{f(cy)}A{f(r)} {f(r)} 0 0 0 {f(cx)} {f(bar+t)}H{f(t)}V100H0Z'
    y=lambda x: cy-math.sqrt(q*q-(x-cx)**2)
    top=f'M{f(W-t)} 0H{f(W)}V{f(y(W))}A{f(q)} {f(q)} 0 0 0 {f(W-t)} {f(y(W-t))}Z'
    return base,top
LIME,INK,PAPER='#C7FA4F','#070806','#F3F4EC'
def rect(x,y,w,h): return f'M{f(x)} {f(y)}H{f(x+w)}V{f(y+h)}H{f(x)}Z'
C={}
# 1 GATE: slab letters, doorway arch
t=27
C['Gate']=dict(gap=11,
 E=(66,rect(0,0,t,100)+rect(0,0,66,23)+rect(0,38.5,60,23)+rect(0,77,66,23)),
 L=(62,rect(0,0,t,100)+rect(0,77,62,23)),
 H=(92,'M0 0H27V36H65V0H92V100H67V83A21 21 0 0 0 25 83V100H0Z',''),
 A=(100,'M33 0H67L100 100H71V83A21 21 0 0 0 29 83V100H0Z'))
# 2 STEP: stems offset, round counters
C['Step']=dict(gap=13,
 E=(66,'M0 0H66V24H38A7.5 7.5 0 0 0 38 39H60V61H38A7.5 7.5 0 0 0 38 76H66V100H0Z'),
 L=(62,'M0 0H28V66A10 10 0 0 0 38 76H62V100H0Z'),
 H=(90,'M0 14H30V23A15 15 0 0 0 60 23V-14H90V86H60V77A15 15 0 0 0 30 77V114H0Z',''),
 A=(92,'M28 0H64L92 100H64V92A18 18 0 0 0 28 92V100H0ZM46 26A12 12 0 1 0 46 50A12 12 0 1 0 46 26Z'))
# 3 SLASH: leaning, bar cut free and rising
k=0.2
def sk(pts): return 'M'+'L'.join(f'{f(x+(100-y)*k)} {f(y)}' for x,y in pts)+'Z'
R=lambda x,y,w,h: sk([(x,y),(x+w,y),(x+w,y+h),(x,y+h)])
C['Slash']=dict(gap=4,
 E=(64,R(0,0,64,21)+R(0,39.5,58,21)+R(0,79,64,21)),
 L=(58,sk([(0,0),(24,0),(24,79),(58,79),(58,100),(0,100)])),
 H=(88,R(0,0,24,100)+R(64,0,24,100),sk([(31,50),(57,32),(57,56),(31,74)])),
 A=(92,'M58 0H88L104 100H78L70 40L30 100H0Z'))
# 4 WAIST: solid square, circles bitten out
C['Waist']=dict(gap=9,
 E=(70,'M0 0H70V8A17 17 0 0 0 53 25A17 17 0 0 0 70 42V58A17 17 0 0 0 53 75A17 17 0 0 0 70 92V100H0Z'),
 L=(68,'M0 0H30A38 62 0 0 0 68 62V100H0Z'),
 H=(100,'M0 0H20A30 30 0 0 0 80 0H100V100H80A30 30 0 0 0 20 100H0Z',''),
 A=(100,'M50 0A50 100 0 0 1 100 100H76A26 26 0 0 0 24 100H0A50 100 0 0 1 50 0Z'))
# 5 LIFT
b,u=lift_H(26,92,46,36,9)
C['Lift']=dict(gap=13,
 E=(66,rect(0,0,26,100)+'M0 0H66V22H0Z'+'M0 39H60V61H0Z'+'M0 78H66V100H0Z'),
 L=(66,'M0 0H26V54A20 20 0 0 0 46 74H66V100H46A46 46 0 0 1 0 54Z'),
 H=(92,b,u),
 A=(92,'M0 100V46A46 46 0 0 1 92 46V100H66V80H26V100ZM26 58H66V46A20 20 0 0 0 26 46Z'))
def word(c,fg,ac):
    g=C[c]; x=0;o=''
    for l in 'ELHA':
        e=g[l]; o+=f'<path fill="{fg}" fill-rule="{"evenodd" if l=="A" else "nonzero"}" d="{tf(e[1],1,x)}"/>'
        if l=='H' and e[2]: o+=f'<path fill="{ac}" d="{tf(e[2],1,x)}"/>'
        elif l=='H' and ac!=fg: o=o.rsplit('<path',1)[0]+f'<path fill="{ac}" d="{tf(e[1],1,x)}"/>'
        x+=e[0]+g['gap']
    return x-g['gap'],o
def mark(c,fg,ac):
    e=C[c]['H']; o=f'<path fill="{fg if e[2] else ac}" d="{e[1]}"/>'
    if e[2]: o+=f'<path fill="{ac}" d="{e[2]}"/>'
    return e[0],o

NOTES={
 'Gate':('Architectural','Solid and calm, but closer to a good typeface than a mark.'),
 'Step':('Strength','Each side stands higher than the last. The idea is good; the word loses its baseline.'),
 'Slash':('Motion','Fast and familiar. Too close to motorsport and esports marks.'),
 'Waist':('Monogram','The boldest symbol. Its E and A stop reading as letters.'),
 'Lift':('First pick','A curve the right stem has been lifted from. A clear idea that stays an H.'),
}
import pathlib
here=pathlib.Path(__file__).resolve().parent
def doc(w,h,body,vx=0,vy=0,bg=None):
    r=f'<rect x="{f(vx)}" y="{f(vy)}" width="{f(w)}" height="{f(h)}" fill="{bg}"/>' if bg else ''
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{f(vx)} {f(vy)} {f(w)} {f(h)}">{r}{body}</svg>'
def files(c):
    lead = 0
    w,o=word(c,PAPER,LIME); _,m=word(c,INK,INK); extra=26 if c=='Slash' else 0
    mw,s=mark(c,PAPER if C[c]['H'][2] and c=='Slash' else LIME,LIME)
    if c=='Slash': mw+=20
    return {'wordmark':doc(w+extra,132,m,0,-16),'symbol':doc(mw,132,mark(c,INK,INK)[1],0,-16),
            'mono-white':doc(w+extra,132,word(c,'#FFFFFF','#FFFFFF')[1],0,-16),
            'on-elha-ink':doc(w+extra+80,212,o,-40,-56,INK),
            'icon':doc(220,220,s,mw/2-110,-60,INK)}
if __name__=='__main__':
    rows=''
    for i,c in enumerate(C,1):
        d=here/f'{i}-{c.lower()}'; d.mkdir(exist_ok=True); made=files(c)
        for k,v in made.items(): (d/f'{k}.svg').write_text(v)
        kind,note=NOTES[c]; on=c=='Lift'
        rows+=f"""<section><div class="t"><h2>{c}</h2><p class="k">{kind}</p><p>{note}</p></div>
<div class="d">{made['on-elha-ink']}</div><div class="i">{made['icon']}</div><div class="p">{made['wordmark']}</div>
<div class="p s">{made['symbol']}<span class="a">{made['symbol']}</span><span class="b">{made['symbol']}</span></div></section>"""
    ex=here.parent/'exports/svg'; g=lambda k:(ex/f'elha-{k}.svg').read_text()
    icon=(here.parent/'app-icons/elha-icon.svg').read_text(); sym=g('symbol-mono-black')
    rows+=f"""<section><div class="t"><h2>Iron</h2><p class="k">Selected</p><p>The H is a slim hex dumbbell with three clean faces. E and H carry the word.</p></div>
<div class="d w">{g('wordmark-on-dark')}</div><div class="i">{icon}</div><div class="p">{g('wordmark-mono-black')}</div>
<div class="p s">{sym}<span class="a">{sym}</span><span class="b">{sym}</span></div></section>"""
    (here/'comparison-sheet.html').write_text(f"""<!doctype html><meta charset="utf-8"><style>
*{{margin:0;box-sizing:border-box}}body{{background:{PAPER};color:#101408;font:15px/1.45 'Inter',sans-serif;width:1600px;padding:56px}}
h1{{font-size:30px;margin-bottom:32px}}section{{display:grid;grid-template-columns:250px 440px 200px 360px 1fr;height:200px;margin-bottom:12px;background:#fff}}
section>div{{display:grid;place-items:center;overflow:hidden}}.t{{align-content:center;justify-items:start!important;padding:0 24px}}h2{{font-size:22px}}.k{{color:#4F6E00;margin-bottom:8px}}
.d{{background:{INK}}}.d svg{{height:170px;max-width:420px}}.d.w svg{{height:112px}}.i svg{{height:140px;width:140px;border-radius:32px;display:block}}.p svg{{height:104px;width:auto;max-width:300px}}.s>svg{{height:74px!important}}
.s{{display:flex!important;gap:18px;align-items:center;justify-content:center}}.a svg{{height:36px}}.b svg{{height:20px}}</style>
<h1>Elha: six directions for the H</h1>{rows}""")
