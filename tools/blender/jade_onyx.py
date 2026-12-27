"""Ecos do Ermo • Jardim de Jade / Sol de Ônix. Blender 5.2 -b -P jade_onyx.py"""
import os,sys,math
from math import sin,cos,pi,tau
import bpy
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import new_weapons as w
from new_weapons import V,BOTH,ring,jewel,wrap_grip

def palette(onyx):
    def paint(a):
        for k,c in [
          ('gold','9a4b1d e89932 fff1a9 c98929 ffe099' if onyx else '86502c d4a258 fff1b3 c38a41 fffadb'),
          ('rim','ffe39a fffde2 f5b541' if onyx else 'd7eee1 ffffff ffe8b7'),
          ('dark','0b1123 242642 10162e 4d5475' if onyx else '09342e 126458 082f36 3c8370'),
          ('face','14204a 43527a 10172c 2b4162' if onyx else '4a9e89 bbf6dc 74b999 e9fff5'),
          ('light','4d6599 1e2341 373f60 707da8' if onyx else 'f7ffff c2ead4 69ae9e dffff2'),
          ('enamel','091146 0848a7 19bbe8' if onyx else '034231 009468 92ee8a'),
          ('gem','960d2a ff3214 ff9d21 fff5a3' if onyx else '00664c 0ce09c a6ffad ffffff'),
          ('petal','7d1a22 d6401a ff9941' if onyx else 'b54e62 ff9d9e ffe6cd fffff1'),
          ('wood','100d1a 382035 422935' if onyx else '331e23 653128 935439'),
          ('leather','24162d 6b2830' if onyx else '241420 613e34'),
          ('braid','77322b bf6239' if onyx else '75452e d58e52')]:
            stops=c.split()
            a.add(k,[(j/(len(stops)-1),'#'+v) for j,v in enumerate(stops)],
                  {'gem':'facet','wood':'wood','leather':'leather','braid':'leather'}.get(k,'metal'),
                  hi='l' if k in ('gold','light','rim') else '',noise=.48)
    return paint

def finish(ob):
    me=ob.data
    metal,gem=me.materials[:]
    matte=metal.copy()
    matte.name=ob.name+'_Leather'
    me.materials.append(matte)
    for mat,m,r in [(metal,.54,.31),(gem,.08,.19),(matte,0,.77)]:
        p=mat.node_tree.nodes.get('Principled BSDF')
        p.inputs['Metallic'].default_value=m
        p.inputs['Roughness'].default_value=r
        p.inputs['Emission Strength'].default_value=.68 if mat==gem else 0
    for f in me.polygons:
        u,v=me.uv_layers.active.data[f.loop_start].uv
        if int(u*8)+8*int((1-v)*8)>=8: f.material_index=2
    for area in bpy.context.screen.areas:
        if area.type=='VIEW_3D':
            view=area.spaces.active
            view.overlay.show_overlays=False
            view.shading.color_type='TEXTURE'
            view.region_3d.view_rotation=(1,0,0,0)
            view.region_3d.view_perspective='ORTHO'
            view.region_3d.view_distance=1.95 if 'staff' in ob.name else 1.4

def plate(b,pts,h,face='dark',edge='gold',d=6):
    w.plate(b,[(x/1000,y/1000) for x,y in pts],h/1000,face,edge,d/1000)

def line(b,pts,z,r=3,key='gold',smooth=False):
    for s in BOTH:
        p=[V(x/1000,y/1000,z*s/1000) for x,y in pts]
        if smooth:p=w.curve(p,3)
        b.sweep(p,[(r/1000,r/1000)]*len(p),key,5)

def stone(b,x,y,z,a,c,k='gem',n=8):
    jewel(b,x/1000,y/1000,z/1000,a/1000,c/1000,a*.00056,k,'gold',n,rim=min(.005,a*.00028))

def leaf(b,x,y,dx,dy,r,z,k='enamel',bend=.21):
    p=[V((x+dx*t-dy*f)/1000,(y+dy*t+dx*f)/1000) for t,f in [(0,0),(.42,bend),(.76,bend*.66),(1,0)]]
    for s in BOTH if z else [1]:
        w.leaf(b,p,r/1000,k,'gold' if k!='petal' else 'rim',min(.012,r*.0005),3,z*s/1000)

def flower(b,x,y,r,z):
    for j in range(5):
        a=j*tau/5+pi/2
        leaf(b,x,y,r*cos(a),r*sin(a),r*.285,z,'petal',.06)
    stone(b,x,y,z+7,r*.30,r*.30)

def collar(b,y,r):
    ring(b,y,r,.015,'dark',12)
    for t in BOTH:ring(b,y+.013*t,r+.002,.004,'gold',12)

def handle(b):
    wrap_grip(b,.264,.455,.0215,'leather','braid',7)
    w.helix(b,.283,.435,-6,.0234,'gold',.002,.0025)
    for y in (.272,.448):collar(b,y,.031)

def jade_blade(b):
    handle(b)
    rows=[(.24,.052),(.15,.08),(.095,.073),(.04,.053),(-.12,.054),(-.28,.071),(-.38,.068),(-.48,.046),(-.615,0)]
    w.sword_blade(b,[(y,r,r,r*.145) for y,r in rows],.021,'rim','face','light',bevel=.014,fuller_key='gem',fuller_glow=True,groove_key='gold')
    for s in BOTH:
        p=w.curve([V(s*x,y) for x,y in [(0,.236),(.076,.216),(.134,.159),(.176,.163),(.183,.199),(.158,.217)]],4)
        b.sweep(p,[(.024-i*.0008,.027-i*.001) for i in range(len(p))],'gold',8)
        leaf(b,22*s,238,123*s,-168,36,18,'enamel',-.135*s)
        leaf(b,18*s,249,200*s,-17,25,9,'dark',.12*s)
        leaf(b,16*s,214,62*s,-190,20,28,'enamel',.12*s)
        line(b,[(s*32,145),(s*40,88),(s*17,10),(s*30,-86),(s*19,-180)],21,2.6,'gold',True)
        line(b,[(s*19,-180),(s*41,-294),(s*24,-384),(0,-481)],20,2.5,'gold',True)
        stone(b,s*149,167,21,10,10)
    plate(b,[(0,103),(54,188),(36,248),(0,275),(-36,248),(-54,188)],37)
    flower(b,0,201,65,41)
    b.lathe([(.45,.02),(.483,.046),(.518,.03),(.551,0)],'enamel',10)
    flower(b,0,489,35,37)

def shaft(b):
    w.staff_shaft(b,-.88,.625,'wood',.022,12,(-.58,.355))
    wrap_grip(b,-.121,.121,.022,'leather','braid',8)
    for y in [-.806,-.14,.14,.505,.583]:collar(b,y,.033)
    b.lathe([(-.94,0),(-.88,.036),(-.829,.029),(-.796,.022)],'gold',10)
    b.lathe([(-.915,0),(-.87,.037),(-.841,.035),(-.827,.027)],'enamel',10)
    for start,end in [(-.79,-.16),(.16,.486)]:
        for phase,k in [(0,'gold'),(pi,'enamel')]:
            w.helix(b,start,end,2.25,.024,k,.006,.004,phase=phase)

def jade_staff(b):
    shaft(b)
    for s in BOTH:
        pts=w.curve([V(x*s,y) for x,y in [(0,.536),(.066,.658),(.156,.763),(.15,.9),(.098,.936),(.074,.901),(.092,.878)]],4)
        b.sweep(pts,[(.03-i*.001,.033-i*.0011) for i in range(len(pts))],'gold',8)
        leaf(b,20*s,578,196*s,307,38,14,'enamel',-.134*s)
        leaf(b,0,610,114*s,165,36,32,'dark',-.20*s)
        leaf(b,46*s,654,159*s,77,22,24,'enamel',-.14*s)
        leaf(b,137*s,853,-73*s,195,27,0,'enamel',-.21*s)
        flower(b,148*s,827,41,29)
        leaf(b,0,423,64*s,139,18,0,'enamel',.16*s)
    b.lathe([(.53,.022),(.592,.061),(.69,.054),(.74,0)],'dark',10)
    flower(b,0,645,72,55)
    w.shard(b,V(0,.715),V(0,.982),.071,'gem',9,True,shoulder=.4,off=0)
    stone(b,0,1010,0,17,30)
    stone(b,0,820,68,13,27,'petal',4)

def bow_core(b,pts):
    w._bow_core(b,'leather','gold','braid','gem')
    for s in BOTH:
        w._limb(b,pts,s,[.027,.038,.044,.037,.031,.02,.009],[.026,.03,.03,.026,.022,.015,.008],
                [.026,.024,.022,.02,.016,.012,.007],('gold','dark','enamel','gold','gem'),.011,[0,.005,.006,.006,.004,0,0])
    w._nock(b,.265,.606,'gold')

def jade_bow(b):
    bow_core(b,w.NOCK)
    for s in BOTH:
        leaf(b,-12,143*s,-115,s*246,38,0,'enamel',.105*s)
        leaf(b,-32,255*s,-43,238*s,27,16,'face',.19*s)
        leaf(b,-22,185*s,-131,87*s,22,16,'dark',.13*s)
        leaf(b,69,522*s,76,164*s,20,0,'enamel',.11*s)
        p=w.curve([V(x,y*s) for x,y in [(-.032,.177),(-.138,.304),(-.136,.415),(-.078,.429),(-.064,.386),(-.094,.376)]],4)
        b.sweep(p,[(.012-i*.0004,.013-i*.0004) for i in range(len(p))],'gold',7)
        flower(b,-62,281*s,57,34)
        flower(b,87,535*s,35,20)
        line(b,[(-4,s*124),(-44,s*200),(-52,s*275)],26,3,'gold',True)

def beetle(b,x,y,z,q=1):
    def shape(poly,h,k):
        plate(b,[(x+q*u,y+q*v) for u,v in poly],z+h*q,k,'gold',4*q)
    shape([(0,61),(39,32),(42,-10),(26,-45),(0,-59),(-26,-45),(-42,-10),(-39,32)],0,'dark')
    for s in BOTH:
        shape([(s*u,v) for u,v in [(2,14),(36,22),(37,-10),(22,-38),(3,-49)]],7,'enamel')
        line(b,[(x+s*q*10,y+q*4),(x+s*q*28,y-q*9)],z+7*q,2*q,'rim')
    stone(b,x,y+q*29,z+5*q,19*q,17*q,'gem',10)

def wings(b,x,y,dx,dy,s,h,scale=1):
    for j in range(5):
        u=j/5
        def point(t,f):
            if abs(dy)>abs(dx):
                return (x+scale*(dx*t-dy*f), y+s*scale*(dy*t+dx*f))
            return (x+scale*(dx*t-math.copysign(1,dx)*dy*f), y+s*scale*(dy*t+abs(dx)*f))
        pts=[point(.04,u*.09),point(1-.082*j,u*.355),point(.78-.063*j,u*.355+.063),point(.08,u*.09+.02)]
        plate(b,pts,h+j*1.9,'enamel' if j%2==0 else 'dark','gold',3.1*scale)

def onyx_blade(b):
    handle(b)
    pts=[V(x,y) for x,y in [(0,.24),(0,.14),(0,.035),(.014,-.05),(.104,-.131),(.137,-.244),(.119,-.359),(.064,-.463),(-.004,-.543),(-.117,-.615)]]
    w.edge(b,pts,[.044,.043,.032,.044,.076,.088,.09,.084,.058,0],[.044,.043,.032,.044,.055,.068,.059,.04,.02,0],
           [.021,.021,.021,.021,.02,.019,.018,.016,.012,0],'rim','face','light',bevel=.018,fuller=[.007,.009,.008,.008,.01,.01,.009,.006,.003,0],fuller_key='enamel',groove_key='gold')
    line(b,[(38,-16),(123,-99),(167,-204),(154,-335),(93,-457),(3,-548)],17,3.8,'gold',True)
    for i,(x,y) in enumerate([(88,-131),(105,-198),(108,-265),(93,-332)]):
        w.rune(b,x*.001,y*.001,.020,.016,'gold',i)
    for s in BOTH:
        wings(b,0,244,204*s,16,-1,19)
        stone(b,116*s,210,24,9,9)
    beetle(b,0,208,35,1.2)
    b.lathe([(.45,.021),(.468,.04),(.501,.043),(.529,.019),(.535,0)],'gold',10)
    ring(b,.485,.044,.012,'enamel')
    stone(b,0,484,41,14,17)

def onyx_staff(b):
    shaft(b)
    b.lathe([(.52,.025),(.61,.058),(.65,.043),(.706,.066),(.741,.061),(.751,0)],'gold',12)
    for s in BOTH:
        wings(b,0,736,243*s,-15,-1,23)
        plate(b,[(s*x,y) for x,y in [(14,588),(82,666),(143,789),(138,908),(89,975),(109,861),(79,771),(18,731)]],30,'enamel','gold',10)
        stone(b,s*122,866,31,11,20)
        for j in range(3):
            y=.746
            x=s*(.192-.033*j)
            b.sweep([V(x,y),V(x,y-.105-.026*j)],[(.003,.003)]*2,'gold',5)
            w.shard(b,V(x,y-.099-.026*j),V(x,y-.164-.026*j),.014,'gem',6,True,off=0)
    beetle(b,0,687,92,1.38)
    for rad,t,k in [(.097,.013,'gold'),(.082,.008,'dark'),(.073,.005,'gold')]:
        b.sweep([V(rad*cos(a*tau/36),.868+rad*sin(a*tau/36)) for a in range(36)],[(t,t)]*36,k,7,closed=True)
    stone(b,0,868,9,70,70,'gem',16)
    for j in range(9):
        a=pi*(.18+j*.08)
        r=.201 if j==4 else .167 if j%2==0 else .138
        w.shard(b,V(.094*cos(a),.868+.094*sin(a)),V(r*cos(a),.868+r*sin(a)),.013,'gold',5,off=0)
    for y in (-.45,-.50,-.55,.322,.372,.422):ring(b,y,.03,.009,'gold')

def onyx_bow(b):
    bow_core(b,[(0,.1),(-.042,.206),(-.015,.309),(.051,.39),(.08,.478),(.144,.58),(.265,.606)])
    for s in BOTH:
        wings(b,-19,205*s,-72,214,s,18,.96)
        plate(b,[(x,y*s) for x,y in [(-20,258),(-53,338),(35,428),(44,532),(102,571),(67,402)]],24,'dark','gold',7)
        line(b,[(-22,315*s),(44,410*s),(61,509*s),(97,558*s)],24,4,'gold')
        plate(b,[(x,y*s) for x,y in [(62,509),(55,648),(117,597),(223,603),(137,555)]],19,'enamel','gold',8)
        beetle(b,-51,235*s,35,.94)
        stone(b,100,s*568,24,17,21)
        for j in range(3):
            line(b,[(-2+j*11,s*(370+j*13)),(36+j*11,s*(345+j*14))],21,3,'gold')

w.WEAPONS={}
for i,(name,builders) in enumerate([('jade',(jade_blade,jade_staff,jade_bow)),('onyx',(onyx_blade,onyx_staff,onyx_bow))]):
    for j,(kind,builder) in enumerate(zip(('blade','staff','bow'),builders)):
        w.WEAPONS[name+'_'+kind]=(palette(i),builder,111+i*3+j)
src=os.path.join(w.ROOT,'tools','blender','source')
files=[]
for key in w.WEAPONS:
    path=os.path.join(src,key+'.blend')
    files.append(path)
    if w.ONLY and key not in w.ONLY:continue
    ob=w.build_weapon(key)
    finish(ob)
    w.export(ob,key)
    bpy.data.images['Tex_'+key].pack()
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=path)
    w.render(ob,os.path.join(w.ICON_DIR,key+'.png'),'front',128,True,w.KIND_ICON_ROLL[w.kind_of(key)])

bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
for i,path in enumerate(files):
    row,col=divmod(i,3)
    with bpy.data.libraries.load(path) as (data,dst):dst.objects=data.objects
    ob=dst.objects[0]
    sc.collection.objects.link(ob)
    ob.location=((-0.815,0,.697)[col],(0,-.06,0)[col]+(1.03 if row==0 else -1.03),0)
    ob.scale=(1.48,.89,1.33)[col]*V(1,1,1)
    ob.rotation_euler=(0,.19,pi if col==0 else 0)
cam=bpy.data.cameras.new('Coleções')
cam.type='ORTHO'
cam.ortho_scale=4.13
sc.camera=bpy.data.objects.new('Camera',cam)
sc.collection.objects.link(sc.camera)
sc.camera.location=(0,0,5)
sc.render.resolution_x=1230
sc.render.resolution_y=1860
sc.world=bpy.data.worlds.new('Estúdio')
sc.world.color=(.012,.022,.044)
sc.view_settings.view_transform='Standard'
sc.render.engine='BLENDER_WORKBENCH'
sc.display.shading.light='STUDIO'
sc.display.shading.color_type='TEXTURE'
sc.display.shading.show_specular_highlight=False
sc.display.shading.background_type='WORLD'
sc.render.filepath=os.path.join(w.ART_DIR,'jade_onyx.png')
bpy.ops.render.render(write_still=True)

# Studio lighting is kept outside game assets.
sc.render.engine='CYCLES'
sc.cycles.samples=8
sc.cycles.max_bounces=3
sc.cycles.use_denoising=True
sc.world.color=(.46,.5,.62)
sc.view_settings.view_transform='AgX'
sc.view_settings.look='AgX - Medium High Contrast'
sc.view_settings.exposure=-.23
for pos,power,size,color in [((-2.6,3,4),345,3,(1,.88,.71)),((3,-1,2),160,2,(.62,.83,1)),((0,4,1),160,1.2,(1,.94,.84))]:
    lamp=bpy.data.lights.new('Softbox','AREA')
    lamp.energy=power
    lamp.shape='DISK'
    lamp.size=size
    lamp.color=color
    light=bpy.data.objects.new('Softbox',lamp)
    sc.collection.objects.link(light)
    light.location=pos
    light.rotation_euler=(-light.location).to_track_quat('-Z','Y').to_euler()
bpy.ops.mesh.primitive_plane_add(size=12,location=(0,0,-.29))
bg=bpy.context.object
mat=bpy.data.materials.new('Basalto')
mat.use_nodes=True
p=mat.node_tree.nodes.get('Principled BSDF')
p.inputs['Base Color'].default_value=(.009,.017,.03,1)
p.inputs['Roughness'].default_value=1
p.inputs['Specular IOR Level'].default_value=.06
bg.data.materials.append(mat)
sc.render.filepath=os.path.join(w.ART_DIR,'jade_onyx_studio.png')
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(src,'studio_jade_onyx.blend'))
bpy.ops.render.render(write_still=True)

