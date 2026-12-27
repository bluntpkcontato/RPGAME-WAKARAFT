"""Ecos do Ermo. blender -b -P tools/blender/eclipse_phoenix.py"""
import math, sys, os
import bpy
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import new_weapons as w
from new_weapons import V, BOTH, ring, jewel, horn, wrap_grip, shard

def palette(sun):
    def paint(a):
        colors = {
          "dark":("120f2a 252552 534794","2c0e22 702032 b63b21"),
          "metal":("44497a a9c0e9 ffffff","98401a ffad32 fff5a8"),
          "main":("332477 7945cf d7a4ff","941438 f44014 ffbd24"),
          "edge":("819fff c5faff ffffff","ff8f0f ffe057 fff9c8"),
          "fire":("7d24ff f272ff ffffff","ff5200 ffc025 fff9bf"),
          "grip":("111327 312b5a","240e20 5b2824"),
          "thread":("504090 bcb2ff","922220 ef8130")}
        for k,pair in colors.items():
            c=pair[sun].split()
            stops=[(i/(len(c)-1),'#'+v) for i,v in enumerate(c)]
            a.add(k,stops,{'fire':'facet','grip':'leather','thread':'leather'}.get(k,'metal'))
    return paint

def panel(b,pts,h=25,face='dark',rim='metal',d=6):
    w.plate(b,[(x*.001,y*.001) for x,y in pts],h*.001,face,rim,d*.001)

def orbit(b,x,y,r,t,tilt=0,mat='metal',n=28):
    pts=[]
    for i in range(n):
        a=math.tau*i/n
        pts.append(V(x+r*math.cos(a),y+r*math.sin(a)*math.cos(tilt),r*math.sin(a)*math.sin(tilt)))
    b.sweep(pts,[(t,t)]*n,mat,6,closed=True)

def star(b,x,y,r,h):
    panel(b,[(x+u*r,y+v*r) for u,v in [(0,1.55),(.26,.3),(1,0),(.26,-.3),(0,-1.55),(-.26,-.3),(-1,0),(-.26,.3)]],h,'main','edge',r*.09)
    jewel(b,x*.001,y*.001,h*.001,r*.00032,r*.00045,.009,'fire','metal',4)

def feather(b,x,y,dx,dy,width,z):
    for side in BOTH:
        w.leaf(b,[V(x,y),V(x+dx*.5,y+dy*.32),V(x+dx*.8,y+dy*.65),V(x+dx,y+dy)],width,'main','metal',.008,3,z*side)

def hilt(b):
    wrap_grip(b,.27,.45,.022,'grip','thread',8)
    for y in (.277,.448): ring(b,y,.031,.01,'metal')

def eclipse_blade(b):
    hilt(b)
    rows=[(.24,.039),(.133,.073),(.099,.047),(.065,.058),(-.015,.042),(-.42,.031),(-.51,.034),(-.64,0)]
    w.sword_blade(b,[(y,r,r,r*.17) for y,r in rows],.018,'edge','main','dark',bevel=.012,fuller_key='fire',fuller_glow=True,groove_key='dark')
    for s in BOTH:
        panel(b,[(x*s,y) for x,y in [(0,235),(122,184),(168,113),(153,200),(92,244),(0,274)]])
        horn(b,[V(s*.09,.221),V(s*.148,.248),V(s*.2,.239)],.016,'metal')
        jewel(b,s*.127,.2,.024,.012,.017,.007,'fire')
    orbit(b,0,.203,.085,.009)
    star(b,0,202,83,39)
    orbit(b,0,.497,.043,.008)
    star(b,0,497,32,14)
    for i in range(3): w.rune(b,0,-.056-.067*i,.024,.018,'edge',i+1)

def phoenix_blade(b):
    hilt(b)
    pts=[V(x,y) for x,y in [(0,.24),(.005,.13),(.02,.04),(.023,-.09),(.012,-.22),(-.015,-.35),(-.072,-.48),(-.17,-.602)]]
    w.edge(b,pts,[.04,.065,.045,.054,.072,.087,.074,0],[.04,.08,.058,.077,.09,.091,.055,0],[.019]*7+[0],'edge','main','dark',bevel=.022,fuller=[.006,.012,.009,.008,.009,.006,0,0],fuller_key='fire',fuller_glow=True,groove_key='dark')
    for s in BOTH:
        for j in range(3):
            feather(b,s*.015,.245-j*.025,s*(.19-j*.045),-.102-j*.046,.029,.015+j*.01)
    panel(b,[(0,83),(49,188),(40,252),(0,283),(-40,252),(-49,188)],43)
    jewel(b,0,.2,.044,.025,.054,.017,'fire','metal',6)
    b.lathe([(.44,.019),(.48,.045),(.5,.042),(.558,0)],'metal',7)
    jewel(b,0,.49,.038,.02,.03,.01,'main','dark',6)

def shaft(b):
    w.staff_shaft(b,-.86,.59,'grip',knots=(-.59,.34))
    wrap_grip(b,-.12,.12,.023,'dark','thread',7)
    for y in (-.8,-.14,.14,.51,.57): ring(b,y,.034,.012,'metal')
    b.lathe([(-.94,0),(-.85,.036),(-.8,.023)],'metal',8)
    for ph in (0,math.pi): w.helix(b,.15,.51,1.25,.026,'main',.009,.006,phase=ph)

def eclipse_staff(b):
    shaft(b)
    orbit(b,0,.814,.181,.016,0,'dark',36)
    orbit(b,0,.814,.162,.006)
    orbit(b,0,.814,.218,.008,1.22)
    orbit(b,0,.814,.116,.009,-.79,'main')
    b.lathe([(.732,0),(.764,.055),(.814,.078),(.86,.06),(.896,0)],'dark',12)
    jewel(b,0,.814,.075,.034,.054,.018,'fire','metal',8)
    for s in BOTH: star(b,s*181,814,44,26)
    star(b,0,995,58,21)
    star(b,0,615,67,38)
    for i in range(4):
        a=math.pi*(.25+.5*i)
        jewel(b,.18*math.cos(a),.814+.18*math.sin(a),.014,.014,.014,.008,'fire','metal')

def phoenix_staff(b):
    shaft(b)
    b.lathe([(.53,.023),(.6,.064),(.665,.046),(.722,.077),(.75,.04)],'dark',8)
    for s in BOTH:
        for j in range(4):
            feather(b,s*.022,.588+j*.038,s*(.208-.038*j),.175+.043*j,.037,.012+j*.01)
        horn(b,[V(.037*s,.608),V(.102*s,.721),V(.07*s,.866)],.028,'metal',4)
    for x,y,h,r in [(0,.7,.353,.061),(-.038,.73,.197,.033),(.044,.722,.235,.028)]:
        shard(b,V(x,y),V(x*1.42,y+h),r,'fire',7,True,shoulder=.39)
    panel(b,[(0,514),(53,614),(0,762),(-53,614)],54)
    jewel(b,0,.633,.055,.028,.063,.014,'fire','metal',6)
    w.helix(b,-.78,-.37,2,.024,'metal',.006,.005)

def bow(b,sun):
    w._bow_core(b,'grip','metal','thread','fire')
    path=[(0,.10),(-.046,.21),(-.061,.33),(.013,.44),(.119,.50),(.137,.575),(.265,.606)] if not sun else w.NOCK
    for s in BOTH:
        w._limb(b,path,s,[.026,.042,.035,.03,.032,.024,.008],[.026,.028,.03,.025,.018,.017,.008],
                [.026,.023,.021,.018,.016,.012,.006],('metal','dark','main','grip','fire'),.012,[0,.006,.007,.006,.004,0,0])
        if sun:
            for j in range(4):
                feather(b,-.021,(.155+.06*j)*s,-.168+.024*j,(.128+.02*j)*s,.028,.016+.004*j)
            feather(b,.04,.493*s,.026,.183*s,.027,.014)
            feather(b,.09,.545*s,.082,.116*s,.019,.018)
            jewel(b,-.066,.275*s,.043,.021,.045,.012,'fire','metal',6)
        else:
            orbit(b,-.054,.297*s,.089,.009)
            star(b,-54,s*297,72,32)
            panel(b,[(x,y*s) for x,y in [(-65,320),(-112,457),(46,541),(-48,445)]],16,'main','edge')
            star(b,136,555*s,43,21)
            horn(b,[V(.141,.568*s),V(.137,.63*s),V(.17,.692*s)],.017,'metal')
    w._nock(b,.265,.606,'metal')

w.WEAPONS={}
for i,(name,builders) in enumerate([('eclipse',(eclipse_blade,eclipse_staff,lambda b:bow(b,False))),('phoenix',(phoenix_blade,phoenix_staff,lambda b:bow(b,True)))]):
    for j,(kind,builder) in enumerate(zip(('blade','staff','bow'),builders)):
        w.WEAPONS[name+'_'+kind]=(palette(i),builder,91+i*3+j)
src=os.path.join(w.ROOT,'tools','blender','source')
files=[]
for key in w.WEAPONS:
    ob=w.build_weapon(key)
    w.export(ob,key)
    bpy.data.images['Tex_'+key].pack()
    path=os.path.join(src,key+'.blend')
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=path)
    files.append(path)
    w.render(ob,os.path.join(w.ICON_DIR,key+'.png'),'front',128,True,w.KIND_ICON_ROLL[w.kind_of(key)])
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
for i,path in enumerate(files):
    row,i=divmod(i,3)
    with bpy.data.libraries.load(path) as (data,dst):
        dst.objects=data.objects
    obj=dst.objects[0]
    scene.collection.objects.link(obj)
    obj.location=((-0.71,0,.54)[i],(0,-.06,0)[i]+(1.01 if row==0 else -1.01),0)
    obj.scale=(1.48, .89,1.33)[i]*V(1,1,1)
    obj.rotation_euler=(0,.22,math.pi if i==0 else 0)
cam=bpy.data.cameras.new('Eclipse e Fênix')
cam.type='ORTHO'
cam.ortho_scale=4.09
scene.camera=bpy.data.objects.new('Camera',cam)
scene.collection.objects.link(scene.camera)
scene.camera.location=(0,0,4)
scene.render.engine='BLENDER_WORKBENCH'
scene.render.resolution_x=1152
scene.render.resolution_y=1536
scene.view_settings.view_transform='Standard'
scene.display.shading.light='STUDIO'
scene.display.shading.color_type='TEXTURE'
scene.display.shading.show_specular_highlight=False
scene.display.shading.background_type='WORLD'
scene.world=bpy.data.worlds.new('Noite')
scene.world.color=(.012,.022,.044)
scene.render.filepath=os.path.join(w.ART_DIR,'eclipse_phoenix.png')
bpy.ops.render.render(write_still=True)

