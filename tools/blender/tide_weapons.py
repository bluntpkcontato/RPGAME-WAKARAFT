"""Blender -b -P tools/blender/tide_weapons.py. Ecos do Ermo • Maré."""
import os, sys, math
import bpy
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import new_weapons as w
from new_weapons import V, BOTH, jewel, plate, ring, wrap_grip, shard

def sea(a):
    for name, colors, style in [
        ('deep','101329 183657 21757c',''),
        ('surf','124668 0da899 80ffdc',''),
        ('foam','60d8ca caffef ffffff',''),
        ('gold','854025 e39748 ffe49a',''),
        ('pearl','eb6968 ffb795 fff9cf','facet'),
        ('light','09b699 74ffdc','glow'),
        ('wood','13162e 333455 566384','wood'),
        ('cord','70392e d6794d','leather')]:
        swatches=colors.split()
        stops=[(i/(len(swatches)-1),'#'+c) for i,c in enumerate(swatches)]
        if style: a.add(name,stops,style)
        else: a.add(name,stops)

def fin(b, points, depth=.024, face='deep', rim='gold'):
    plate(b,[(x/1000,y/1000) for x,y in points],depth,face,rim,.007)

def blade(b):
    rows=[(.23,.045,.045,.01),(.14,.083,.062,.015),(.04,.059,.083,.013),
          (-.09,.057,.068,.01),(-.22,.075,.055,.008),(-.34,.069,.047,.005),
          (-.46,.045,.032,0),(-.605,0,0,0)]
    w.sword_blade(b,rows,.021,'foam','surf','deep',bevel=.016,fuller_key='light',fuller_glow=True,groove_key='deep')
    for s in BOTH:
        fin(b,[(s*x,y) for x,y in [(0,197),(96,210),(150,174),(183,97),(190,186),(139,249),(58,261),(0,248)]],.032)
        for j in range(3):
            x=42+j*32
            fin(b,[(s*(x-28),218),(s*x,156+j*14),(s*(x+53),61+j*27),(s*(x+29),184+j*10),(s*x,229)],.034-j*.004,'surf','foam')
    fin(b,[(0,78),(60,187),(48,246),(0,289),(-48,246),(-60,187)],.043)
    jewel(b,0,.209,.044,.034,.047,.022,'pearl','gold')
    wrap_grip(b,.269,.449,.022,'wood','cord',7)
    for y in [.28,.445]: ring(b,y,.032,.011,'gold')
    b.lathe([(.445,.021),(.48,.052),(.51,.039),(.56,0)],'deep',8)
    jewel(b,0,.49,.042,.02,.024,.009,'pearl','gold')

def staff(b):
    w.staff_shaft(b,-.87,.62,'wood',knots=(-.63,.39))
    wrap_grip(b,-.12,.12,.022,'wood','cord',8)
    for y in [-.82,-.14,.14,.46,.55]: ring(b,y,.035,.012,'gold')
    w.helix(b,.15,.55,1.4,.027,'surf',.009,.006)
    b.lathe([(-.94,0),(-.86,.038),(-.82,.031)],'surf',8)
    b.lathe([(.53,.027),(.61,.078),(.65,.063),(.726,0)],'gold',8)
    for s in BOTH:
        fin(b,[(s*x,y) for x,y in [(0,553),(99,633),(164,795),(139,923),(65,1010),(95,907),(102,820),(62,728),(0,684)]],.036)
        fin(b,[(s*x,y) for x,y in [(27,596),(121,693),(200,899),(182,759),(143,655),(79,606)]],.041,'surf','foam')
        fin(b,[(s*x,y) for x,y in [(19,584),(119,609),(176,683),(72,636)]],.045,'surf','gold')
        jewel(b,.133*s,.776,.038,.014,.026,.012,'light','gold')
    jewel(b,0,.63,.064,.036,.05,.02,'pearl','gold')
    b.lathe([(.742,0),(.76,.044),(.80,.067),(.84,.064),(.879,.038),(.91,0)],'pearl',10)
    shard(b,V(0,.914),V(0,1.065),.033,'light',6,True,shoulder=.32)

def bow(b):
    w._bow_core(b,'wood','gold','cord','pearl')
    for s in BOTH:
        w._limb(b,w.NOCK,s,[.026,.039,.05,.046,.03,.02,.008],[.026,.032,.029,.025,.023,.019,.008],
                [.026,.024,.021,.018,.014,.010,.006],('gold','deep','surf','deep','light'),.01,[0,.006,.008,.006,.004,0,0])
        for j in range(3):
            x,y=-23-j*16,154+j*66
            fin(b,[(x+dx,s*(y+dy)) for dx,dy in [(16,0),(-55,36),(-92,135),(-32,84),(6,70)]],.03-j*.003,'surf','gold')
        fin(b,[(-65,307*s),(-78,416*s),(-21,523*s),(89,611*s),(22,508*s),(-22,396*s)],.022,'deep','foam')
        jewel(b,-.057,.311*s,.032,.026,.043,.012,'pearl','gold')
        fin(b,[(76,s*534),(96,s*623),(164,s*695),(139,s*603),(157,s*562)],.019,'surf','gold')
    w._nock(b,.265,.606,'gold')

w.WEAPONS={'tide_blade':(sea,blade,81),'tide_staff':(sea,staff,82),'tide_bow':(sea,bow,83)}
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
    with bpy.data.libraries.load(path) as (data,dst):
        dst.objects=data.objects
    obj=dst.objects[0]
    scene.collection.objects.link(obj)
    obj.location=((-0.71,0,.54)[i],(0,-.06,0)[i],0)
    obj.scale=(1.48, .89,1.33)[i]*V(1,1,1)
    obj.rotation_euler=(0,.22,math.pi if i==0 else 0)
cam=bpy.data.cameras.new('Maré')
cam.type='ORTHO'
cam.ortho_scale=2.48
scene.camera=bpy.data.objects.new('Camera',cam)
scene.collection.objects.link(scene.camera)
scene.camera.location=(0,0,4)
scene.render.engine='BLENDER_WORKBENCH'
scene.render.resolution_x=1240
scene.render.resolution_y=1040
scene.view_settings.view_transform='Standard'
scene.display.shading.light='STUDIO'
scene.display.shading.color_type='TEXTURE'
scene.display.shading.show_specular_highlight=False
scene.display.shading.background_type='WORLD'
scene.world=bpy.data.worlds.new('Noite')
scene.world.color=(.012,.022,.044)
scene.render.filepath=os.path.join(w.ART_DIR,'mare.png')
bpy.ops.render.render(write_still=True)
