"""Ícones 192x192 dos poderes do Druida: poses de tools/druid_icon_poses.gd + traços desenhados.
   python tools/druid_icons.py <pasta das poses>"""
import sys, math, random
from PIL import Image, ImageDraw, ImageFilter, ImageChops
SRC, OUT, N = sys.argv[1], 'assets/ui/skills/druid_', 768
JADE, PALE, LEAF, SEA, BARK = (66,242,143), (225,255,238), (133,235,82), (61,224,214), (104,76,48)

def back(tint):
    im = Image.new('RGB', (N, N)); px = im.load()
    small = Image.new('RGB', (96, 96)); p = small.load()
    for y in range(96):
        for x in range(96):
            d = min(1, math.hypot(x-48, y-48)/62)
            k = (1-d)**1.3
            p[x, y] = tuple(int(6+c*0.40*k) for c in tint)
    return small.resize((N, N), Image.BICUBIC).convert('RGBA')

def glow(im, layer, blur=22, power=1.5):
    a = layer.filter(ImageFilter.GaussianBlur(blur))
    a.putalpha(a.getchannel('A').point(lambda v: min(255, int(v*power))))
    im.alpha_composite(a); im.alpha_composite(layer)

def L(): 
    l = Image.new('RGBA', (N, N), (0,0,0,0)); return l, ImageDraw.Draw(l)

def beast(im, pose, w, cx=.5, cy=.5, flip=True, tint=JADE, corner=False):
    a = Image.open(f'{SRC}/{pose}.png').convert('RGBA'); a = a.crop(a.getbbox())
    if flip: a = a.transpose(Image.FLIP_LEFT_RIGHT)
    s = N*w/max(a.size); a = a.resize((int(a.width*s), int(a.height*s)), Image.LANCZOS)
    at = (-14, N-a.height+14) if corner else (int(N*cx-a.width/2), int(N*cy-a.height/2))
    l = Image.new('RGBA', (N, N), (0,0,0,0)); l.paste(a, at)
    halo = Image.new('RGBA', (N, N), tint+(0,)); halo.putalpha(l.getchannel('A').filter(ImageFilter.GaussianBlur(26)))
    ink = Image.new('RGBA', (N, N), (6,26,20,0)); ink.putalpha(l.getchannel('A').filter(ImageFilter.MaxFilter(9)))
    im.alpha_composite(halo); im.alpha_composite(ink); im.alpha_composite(l)

def streak(d, a, b, w, col, bend=0):
    (x0,y0),(x1,y1) = a,b; n = 24; L1=[];L2=[]
    ln = math.hypot(x1-x0,y1-y0); nx,ny = -(y1-y0)/ln,(x1-x0)/ln
    for i in range(n+1):
        t=i/n; k=math.sin(math.pi*t)**.8*w; o=math.sin(math.pi*t)*bend
        x,y = x0+(x1-x0)*t+nx*o, y0+(y1-y0)*t+ny*o
        L1.append((x+nx*k,y+ny*k)); L2.append((x-nx*k,y-ny*k))
    d.polygon(L1+L2[::-1], fill=col)

def claws(im, flip=False, col=JADE, w=26, c=(.5,.5), s=1.0, bend=60):
    l,d = L()
    for i in (-1,0,1):
        o = i*125*s; k = (1.0 if i==0 else .84)*s
        a = (N*c[0]-240*k+o*.7, N*c[1]-240*k-o*.7); b = (N*c[0]+240*k+o*.7, N*c[1]+240*k-o*.7)
        if flip: a=(2*N*c[0]-a[0],a[1]); b=(2*N*c[0]-b[0],b[1])
        streak(d,a,b,w*s*1.7,col+(255,),bend); streak(d,a,b,w*s*.85,PALE+(255,),bend)
    glow(im,l)

def ring(im, r, col, w=14, squash=1, cy=.5, dash=0):
    l,d = L(); box=(N/2-r,N*cy-r*squash,N/2+r,N*cy+r*squash)
    if dash:
        for i in range(dash): d.arc(box,360*i/dash,360*i/dash+230/dash,fill=col+(255,),width=w)
    else: d.ellipse(box,outline=col+(255,),width=w)
    glow(im,l)

def leaf(d, x, y, r, ang, col):
    f=lambda t,s:(x+math.cos(ang)*t*r-math.sin(ang)*s*r, y+math.sin(ang)*t*r+math.cos(ang)*s*r)
    up=[f(t,math.sin(math.pi*(t+1)/2)**.9*.36) for t in [i/10-1 for i in range(21)]]
    dn=[f(t,-math.sin(math.pi*(t+1)/2)**.9*.36) for t in [i/10-1 for i in range(21)]]
    d.polygon(up+dn[::-1],fill=col+(255,)); d.polygon(up+[f(1,0),f(-1,0)],fill=tuple(int(c*.62+PALE[i]*.38) for i,c in enumerate(col))+(255,))
    d.line([f(-1.15,0),f(.8,0)],fill=(12,60,36,255),width=max(3,int(r*.05)))

def leaves(im, n, seed, col=LEAF, r=(300,350), size=38):
    random.seed(seed); l,d=L()
    for i in range(n):
        a=math.tau*i/n+random.random()*.4; q=random.uniform(*r); leaf(d,N/2+math.cos(a)*q,N/2+math.sin(a)*q,size*random.uniform(.7,1.2),a+1.8,col)
    glow(im,l,14,1.1)

def rays(im, n, r0, r1, w, col, a0=0, a1=360):
    l,d=L()
    for i in range(n):
        a=math.radians(a0+(a1-a0)*i/n); q=r1*(1 if i%2==0 else .8)
        streak(d,(N/2+math.cos(a)*r0,N/2+math.sin(a)*r0),(N/2+math.cos(a)*q,N/2+math.sin(a)*q),w,col+(255,))
    glow(im,l,16)

def feather(d,x,y,r,ang,col=JADE): leaf(d,x,y,r,ang,col)

def swirl(im, col, arms=3, r=330, squash=1, turn=1.6, w=52):
    l,d=L()
    for k in range(arms):
        for c,s in ((col,1),(PALE,.4)):
            A=[];B=[]
            for i in range(41):
                t=i/40; a=math.tau*k/arms+t*math.pi*turn; q=r*(.12+.88*t); h=math.sin(math.pi*min(t*1.02,1))*w*s
                A.append((N/2+math.cos(a)*(q+h),N/2+math.sin(a)*(q+h)*squash)); B.append((N/2+math.cos(a)*(q-h),N/2+math.sin(a)*(q-h)*squash))
            d.polygon(A+B[::-1],fill=c+(255,))
    glow(im,l)

def root(d, pts, w, tip=JADE):
    for i in range(len(pts)-1):
        a,b=pts[i],pts[i+1]; w0,w1=w*(1-i/(len(pts)-1)),w*(1-(i+1)/(len(pts)-1))
        ln=math.hypot(b[0]-a[0],b[1]-a[1]); nx,ny=-(b[1]-a[1])/ln,(b[0]-a[0])/ln
        c=BARK if i<len(pts)-2 else tip
        d.polygon([(a[0]+nx*w0,a[1]+ny*w0),(b[0]+nx*w1,b[1]+ny*w1),(b[0]-nx*w1,b[1]-ny*w1),(a[0]-nx*w0,a[1]-ny*w0)],fill=c+(255,))
        d.polygon([(a[0]+nx*w0,a[1]+ny*w0),(b[0]+nx*w1,b[1]+ny*w1),(b[0],b[1]),(a[0],a[1])],fill=tuple(min(255,int(v*1.45)) for v in c)+(255,))

def roots(im, n, spread, base=.95, top=.18):
    l,d=L()
    for i in range(n):
        u=(i/(n-1)-.5)*2; x=N*(.5+u*spread*.6); h=N*(base-top)*(1-.35*abs(u))
        root(d,[(x,N*base),(x+u*30-20,N*base-h*.35),(x+u*90+25,N*base-h*.7),(x+u*170,N*base-h)],44)
    glow(im,l,18,.9)

def save(im, name):
    v=Image.new('L',(N,N),255); im=im.convert('RGB').resize((192,192),Image.LANCZOS); im.save(OUT+name+'.png')

I={}
def icon(name, tint=JADE):
    def w(f):
        im=back(tint); f(im); save(im,name); I[name]=1
    return w

for f,t in (('tiger',JADE),('bear',LEAF),('eagle',JADE),('dolphin',SEA)):
    @icon('form_'+f,t)
    def _(im,f=f,t=t): ring(im,330,t,12,dash=9); beast(im,f+'_head',.96,tint=t,corner=True)
@icon('lifebreath',LEAF)
def _(im):
    ring(im,320,JADE,12); rays(im,12,150,300,16,JADE); leaves(im,10,3,size=48,r=(300,320))
    l,d=L(); c=N/2; pts=[]
    for i in range(80):
        a=math.tau*i/80; pts.append((c+11.5*16*math.sin(a)**3, c-20-11.5*(13*math.cos(a)-5*math.cos(2*a)-2*math.cos(3*a)-math.cos(4*a))))
    d.polygon(pts,fill=LEAF+(255,)); d.polygon([(c+(x-c)*.72,c+(y-c)*.72-8) for x,y in pts],fill=PALE+(255,)); glow(im,l,30)
@icon('form_human')
def _(im):
    ring(im,320,JADE,14,dash=6); l,d=L(); c=N/2
    d.ellipse((c-85,170,c+85,340),fill=PALE+(255,)); d.pieslice((c-190,365,c+190,850),180,360,fill=PALE+(255,)); glow(im,l,30); leaves(im,8,5)
@icon('attack',LEAF)
def _(im):
    l,d=L()
    for i in range(3):
        o=(i-1)*150; streak(d,(150+o*.5,600-o*.5),(620+o*.5,130-o*.5),34 if i==1 else 22,LEAF+(255,)); streak(d,(200+o*.5,550-o*.5),(620+o*.5,130-o*.5),12,PALE+(255,))
    glow(im,l); leaves(im,8,9)
@icon('special',LEAF)
def _(im):
    ring(im,310,LEAF,14,.42,.72); l,d=L(); root(d,[(384,640),(370,470),(395,330),(384,250)],62,BARK); glow(im,l,12)
    l,d=L()
    for i in range(9): leaf(d,384+math.cos(math.pi*(1+i/8))*150,290+math.sin(math.pi*(1+i/8))*110,120,math.pi*(1+i/8),LEAF)
    glow(im,l,20)
@icon('technique',LEAF)
def _(im): roots(im,5,.62); ring(im,300,JADE,12,.3,.86)
@icon('dodge',LEAF)
def _(im):
    l,d=L()
    for i in range(4): streak(d,(90,200+i*120),(640-60*(i%2),200+i*120),22,(JADE if i%2 else LEAF)+(255,),40)
    glow(im,l); l,d=L(); leaf(d,470,384,190,-.4,LEAF); glow(im,l,24)

@icon('attack_tiger')
def _(im): claws(im)
@icon('special_tiger')
def _(im): rays(im,10,120,390,16,JADE,150,240); beast(im,'tiger_leap',.92)
@icon('technique_tiger')
def _(im): rays(im,16,250,380,18,JADE); beast(im,'tiger_roar',.94,corner=True)
@icon('rend')
def _(im): claws(im,True,w=30); l,d=L(); [leaf(d,x,y,r,1.4,JADE) for x,y,r in ((250,640,34),(330,690,26),(520,650,30))]; glow(im,l)
@icon('ghostrush')
def _(im):
    l,d=L(); [streak(d,(20,y),(600,y+20),18,JADE+(255,)) for y in (210,330,450,560)]; glow(im,l); beast(im,'tiger_run',.86,.56)
@icon('frenzy')
def _(im): claws(im,False,w=22,s=.95); claws(im,True,w=22,s=.95); rays(im,12,280,380,12,PALE)
@icon('attack_bear',LEAF)
def _(im): claws(im,False,LEAF,w=36,s=1.0,bend=90)
@icon('special_bear',LEAF)
def _(im): [ring(im,r,LEAF,12) for r in (250,310,370)]; beast(im,'bear_roar',.9,tint=LEAF)
@icon('technique_bear',LEAF)
def _(im):
    beast(im,'bear_run',.6,tint=LEAF); l,d=L()
    for i in range(8):
        a=math.tau*i/8; x,y=384+math.cos(a)*285,384+math.sin(a)*285; q=[(-75,-42),(0,-62),(75,-42),(75,42),(0,62),(-75,42)]
        R=lambda u,v:(x-math.sin(a)*u+math.cos(a)*v, y+math.cos(a)*u+math.sin(a)*v)
        d.polygon([R(*p) for p in q],fill=BARK+(255,),outline=(30,20,12,255)); d.line([R(-45,0),R(45,0)],fill=JADE+(255,),width=14)
    glow(im,l,14,.9)
@icon('quake',LEAF)
def _(im):
    roots(im,7,.75,.72,.2); ring(im,330,LEAF,18,.36,.74); l,d=L()
    for a in (200,235,270,305,340,20,160):
        q=math.radians(a); streak(d,(384,570),(384+math.cos(q)*360,570-math.sin(q)*130 if a<181 else 570-math.sin(q)*-130*-1),10,JADE+(255,),14)
    glow(im,l)
@icon('bullrush',LEAF)
def _(im):
    l,d=L(); [streak(d,(10,y),(560,y+10),24,LEAF+(255,)) for y in (230,360,490,600)]; glow(im,l); beast(im,'bear_run',.88,.56,tint=LEAF)
@icon('rootline',LEAF)
def _(im):
    l,d=L()
    for i in range(5):
        x=110+i*125; b=690-i*70; h=200+i*62; root(d,[(x,b),(x-10,b-h*.4),(x+45,b-h*.75),(x+115,b-h)],24+i*7)
    glow(im,l,20,.9)
@icon('attack_eagle')
def _(im):
    l,d=L(); [feather(d,x,y,r,-.75) for x,y,r in ((290,500,150),(420,330,200),(560,470,130))]; glow(im,l); 
@icon('special_eagle')
def _(im):
    l,d=L(); [streak(d,(130+o,60),(420+o,560),16,JADE+(255,)) for o in (0,110,220,330)]; glow(im,l); im2=Image.open(f'{SRC}/eagle_dive.png'); beast(im,'eagle_dive',.86)
@icon('technique_eagle')
def _(im): ring(im,320,PALE,10,dash=5); swirl(im,JADE,3,340,.5,1.2,26); beast(im,'eagle_fly',.9)
@icon('featherstorm')
def _(im):
    random.seed(4); l,d=L()
    for x,y,r in ((180,180,95),(400,150,120),(610,230,90),(280,390,130),(520,440,125),(180,590,85),(400,620,105),(630,630,80)):
        streak(d,(x+70,y-210),(x,y),8,JADE+(255,)); feather(d,x,y,r,1.9)
    glow(im,l)
@icon('gale')
def _(im): swirl(im,JADE,4,360,1,1.3,40)
@icon('skyclaw')
def _(im):
    l,d=L(); c=384
    for u in (-1,-.35,.35,1):
        P0=(c+u*60,170);P1=(c+u*210,330);P2=(c+u*220,500);P3=(c+u*95,680)
        d.line([P0,P1,P2],fill=JADE+(255,),width=66,joint='curve'); [d.ellipse((x-33,y-33,x+33,y+33),fill=JADE+(255,)) for x,y in (P1,P2)]
        d.polygon([(P2[0]-34,P2[1]),(P2[0]+34,P2[1]),P3],fill=PALE+(255,))
    d.ellipse((c-105,70,c+105,260),fill=JADE+(255,)); glow(im,l)
@icon('attack_dolphin',SEA)
def _(im):
    l,d=L()
    for i,r in enumerate((110,190,270)): d.arc((150-r+i*110,384-r,150+r+i*110,384+r),-55,55,fill=(PALE if i==0 else SEA)+(255,),width=44-i*8)
    glow(im,l)
@icon('special_dolphin',SEA)
def _(im):
    beast(im,'dolphin_leap',.9,.5,.4,tint=SEA); l,d=L()
    for i in range(9): x=130+i*64; leaf(d,x,640-40*math.sin(i),46,-1.57+(i-4)*.14,SEA)
    glow(im,l); ring(im,300,SEA,14,.2,.86)
@icon('technique_dolphin',SEA)
def _(im): [ring(im,r,SEA,10) for r in (230,300,365)]; beast(im,'dolphin_sing',.82,.5,.52,tint=SEA)
@icon('waterjet',SEA)
def _(im):
    l,d=L(); d.polygon([(70,640),(130,700),(720,170),(600,60)],fill=SEA+(255,)); d.polygon([(90,660),(115,682),(690,140),(630,85)],fill=PALE+(255,))
    [leaf(d,x,y,r,-.8,SEA) for x,y,r in ((260,340,44),(400,560,50),(480,190,40),(600,400,46))]; glow(im,l)
@icon('tide',SEA)
def _(im):
    l,d=L()
    for s,c in ((1,(13,100,132)),(.82,(26,150,170)),(.62,SEA)):
        P=[(N*.02,N*.92)]+[(N*.02+t*N*.62*1.0, N*.92-(t**1.6)*N*.72*s) for t in [i/20 for i in range(21)]]
        cx,cy,r=N*.64,N*.92-N*.72*s+130*s,130*s
        P+=[(cx+r*math.cos(a),cy-r*math.sin(a)) for a in [math.pi/2-i*math.pi*1.15/16 for i in range(17)]]
        P+=[(cx-20,cy+60*s),(N*.6,N*.7),(N*.72,N*.86),(N*.98,N*.92)]
        d.polygon(P,fill=c+(255,))
    for i in range(7): leaf(d,430+i*34,175+abs(i-2)*26,34,-.9+i*.35,PALE)
    glow(im,l)
@icon('whirlpool',SEA)
def _(im): swirl(im,SEA,4,360,.72,2.0,34)
print(len(I))
