"""Blender -b tools/blender/source/SK_Hero_Tripo.blend -P tools/blender/legendary_armors.py"""
import os,sys,math,bpy
from math import sin,cos,tau,pi
from mathutils import Vector
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import relic_armors as base
from relic_armors import c
out=os.path.join(c.ROOT,'docs','art','armaduras_lendarias')
os.makedirs(out,exist_ok=True)
sets={
    'jade_lendario':('081c24','093637','108763','a6f6bc','d29337','ffe49a','37ffd2','ff829b','0a443c','176657'),
    'onix_lendario':('0d0b20','141632','233891','17b9f4','da8321','ffdd70','ff5716','ad162d','641023','a71b33'),
    'mare_lendaria':('081126','142747','2555a0','99daff','84abc3','eefaff','25faff','03abae','063055','026881')}

class Part(base.Part):
    def crest(self,points,y,h,k,bone,rim=4):
        x=sum(p[0] for p in points)/len(points); z=sum(p[1] for p in points)/len(points)
        self.solid([[(x+(u-x)*r,y-depth*h,z+(v-z)*r) for u,v in points]
            for r,depth in [(.64,-.31),(.87,-.2),(1,0),(1,.36),(.93,.58),(.81,.65),(.76,.69),(.38,1)]],
            [k,rim,1,rim,4 if rim==4 else rim,0 if rim==4 else rim,k],bone)
    def rope(self,p,b,k=4,r=4):
        self.spike([(x,y,z,r) for x,y,z in p],b,k)
    def ring(self,x,y,z,r,wire,b,k=4,n=32):
        self.rope([(x+r*cos(i*tau/n),y,z+r*sin(i*tau/n)) for i in range(n+1)],b,k,wire)
    def bud(self,x,y,z,r,b):
        for j in range(5):
            q=tau*j/5
            self.gem(x+r*.53*sin(q),y,z+r*.53*cos(q),r*.44,b,7,1.1)
        self.gem(x,y-r*.33,z,r*.38,b,6,1)
    def leaf(self,x,y,z,dx,dz,w,b,k=2):
        d=math.hypot(dx,dz)
        pts=[(x+dx*u-w*dz*v/d,z+dz*u+w*dx*v/d) for u,v in [(0,0),(.28,.78),(.61,1),(1,0),(.52,-.6),(.22,-.58)]]
        self.crest(pts,y,w*.85,k,b)
    def gem(self,x,y,z,r,bone,k=6,elong=1.18):
        # Smaller inset cores on the extremities
        if z<1100 and k==6 and r>=18:
            super().gem(x,y,z,r,bone,1,elong)
            r0=r
            super().gem(x,y-r0*.57,z,r*.52,bone,k,elong)
        else:super().gem(x,y,z,r,bone,k,elong)

def crown(a,t):
    b='head'
    for j in range(3):
        z=1529+84*j
        a.crest([(-121,z+68),(0,z+27),(121,z+68),(94,z-6),(0,z-53),(-94,z-6)],180,-43,2 if j!=1 else 1,b)
    a.crest([(0,1848),(48,1736),(0,1556),(-48,1736)],213,-22,2,b)
    for s in (1,-1):
        def shape(p,y,d,k,r=4):a.crest([(x*s,z) for x,z in p],y,d,k,b,r)
        shape([(19,1665),(133,1711),(163,1770),(90,1742),(30,1717)],-178,29,1)
        shape([(22,1641),(129,1674),(90,1640),(34,1626)],-196,12,6,6)
        shape([(31,1618),(137,1654),(108,1565),(55,1496),(62,1576)],-178,24,1)
        for j in range(3):
            x=53+19*j
            a.rope([(s*x,-204,1611+6*j),(s*(x-7),-203,1579+14*j)],b,5,2.3)
        if t==0:
            a.spike([(s*196,14,1832,24),(s*143,4,1928,15),(s*149,4,2000,3)],b)
            a.spike([(s*218,31,1931,15),(s*274,35,2011,10),(s*276,39,2081,1)],b,5)
            a.spike([(s*216,7,1875,14),(s*310,21,1885,8),(s*348,28,1927,1)],b)
            for j in range(3):
                a.leaf(s*(25+34*j),-143+j*9,1750,s*(38+j*12),187-j*23,36,b,2 if j!=1 else 3)
            a.bud(s*188,-23,1840,39,b)
            a.bud(s*269,-3,1899,23,b)
            a.rope([(s*278,0,1909),(s*278,0,1798)],b,5,2.8)
            a.gem(s*278,0,1780,12,b,6,1.8)
            shape([(0,1776),(28,1875),(0,1978)],-145,36,3)
        elif t==1:
            for j in range(3):
                shape([(141,1766-j*49),(242,1816-j*67),(292-j*21,1873-j*91),(238,1780-j*70),(159,1725-j*44)],-76,27,2 if j%2 else 3)
            shape([(0,1599),(47,1618),(49,1550),(0,1480)],-202,58,1)
            shape([(7,1587),(33,1576),(9,1530)],-243,21,5)
            for j in range(3):
                x=s*(154+j*24)
                a.rope([(x,-114,1565),(x,-114,1467+j*14)],b,4,3)
                a.gem(x,-116,1469+j*14,10,b,6,1.6)
        else:
            shape([(0,1749),(117,1852),(191,2028),(187,1850),(145,1762),(62,1716)],-124,47,2)
            shape([(56,1765),(140,1868),(160,1932),(138,1820)],-164,19,6,3)
            for j in range(3):
                a.leaf(s*131,-108,1590+53*j,s*(155+8*j),103+j*24,32,b,7 if j!=1 else 2)
            a.rope([(s*91,-171,1663),(s*166,-119,1720),(s*235,-102,1806)],b,6,3)
    if t==1:
        a.ring(0,203,1810,274,13,b)
        a.ring(0,204,1810,250,4,b,6)
        for j in range(17):
            u=pi*j/16
            r=302+(40 if j%4==0 else 0)
            a.spike([(270*cos(u),203,1810+270*sin(u),13),(r*cos(u),203,1810+r*sin(u),1)],b,5)
        a.ring(0,-125,1880,79,12,b)
        a.gem(0,-130,1880,70,b,6,1)
        a.crest([(0,1830),(28,1764),(0,1740),(-28,1764)],-169,28,5,b)
    elif t==2:
        a.crest([(0,1783),(-40,1902),(0,2103),(40,1902)],-144,49,3,b)
        a.crest([(0,1844),(-13,1900),(0,2048),(13,1900)],-187,8,6,b,6)
    else:a.gem(0,-183,1843,27,b,6,1.84)

def cloak(a,t):
    # Folded double-sided mantle. Top follows chest, hem follows pelvis.
    def bind(p):
        f=min(1,max(0,(p.z-.93)/.40))
        return {'chest':f,'hips':1-f}
    def point(u,v):
        w=234+(254,209,295)[t]*v**.7
        edge=(abs(u)**2*104 if t==0 else 125*(1-abs(u)) if t==1 else 94*cos(3*pi*u))
        z=1400-v*(1150,1240,1060)[t]+edge*v**4
        y=164+112*min(1,v*6)+125*v+46*v*v+cos(u*pi*8)*(10+26*v)-abs(u)*57
        return (w*u,y,z)
    for j in range(32):
        lo=-1+j/16;hi=lo+.0625
        def band(u,v):
            x,y,z=point(u,v)
            return [(x,y,z),(x,y+11,z)]
        rows=[]
        for v in [0,.10,.23,.42,.68,.86,.92,.943,.979,1]:
            rows.append(band(lo,v)+band(hi,v)[::-1])
        k=4 if j in (0,31) else 9 if j%4 in (0,3) else 8
        a.solid(rows,[k]*6+[4,1,5],bind)
    for s in (-1,1):
        a.rope([(x,y+14,z) for x,y,z in [point(s*.88,v) for v in (0,.10,.23,.42,.68,.86,.92,.943,.979,1)]],bind,4,5)
    # Raised collar, helmet spine and unique heraldry.
    a.crest([(0,1322),(215,1396),(269,1348),(148,1289),(0,1248),(-148,1289),(-269,1348),(-215,1396)],249,-61,1,'chest')
    for s in (-1,1):
        a.crest([(0,1307),(s*193,1362),(s*278,1318),(s*162,1265),(0,1238)],283,-45,2,'chest')
        for j in range(3):
            x=249+j*30
            a.crest([(s*(x-96),1393-45*j),(s*(x+25),1450-62*j),(s*(x+102),1366-61*j),(s*(x+17),1302-49*j)],104,-68,2 if j!=1 else 1,'upperarm.'+('l' if s>0 else 'r'))
    if t==0:
        for s in (-1,1):
            for j in range(3):
                z=997+j*78
                a.crest([(0,z),(s*79,z+105),(s*(227-j*33),z+155),(s*142,z+47)],334,-21,2 if j!=1 else 3,bind)
            a.rope([(0,365,964),(s*72,363,914),(s*140,369,842),(s*131,385,759),(s*90,402,718)],bind,4,7)
        for j in range(6):
            q=j*pi/3
            a.crest([(sin(q+i*tau/8)*49+sin(q)*52,1101+cos(q)*52+cos(q+i*tau/8)*49) for i in range(8)],362,-21,7,bind)
        a.ring(0,389,1101,40,9,bind,5)
        a.crest([(0,1150),(42,1101),(0,1052),(-42,1101)],383,-23,6,bind)
    elif t==1:
        for j in range(16):
            q=tau*j/16
            r=205 if j%2 else 247
            a.spike([(116*sin(q),359,1050+116*cos(q),19),(r*sin(q),360,1050+r*cos(q),1)],bind,5)
        a.ring(0,367,1050,119,15,bind)
        a.ring(0,370,1050,88,6,bind,5)
        a.crest([(84*sin(j*tau/16),1050+84*cos(j*tau/16)) for j in range(16)],360,-24,6,bind)
    else:
        for s in (-1,1):
            a.crest([(0,966),(s*139,1038),(s*192,1213),(s*194,1019),(0,882)],353,-22,7,bind)
            a.rope([(s*43,371,910),(s*120,381,856),(s*190,390,863),(s*251,392,914)],bind,5,7)
        a.crest([(0,1279),(47,1115),(0,714),(-47,1115)],367,-33,6,bind)
    for j in range(3):
        a.crest([(0,866-j*81),(24-j*4,822-j*81),(0,789-j*81),(-24+j*4,822-j*81)],370+j*13,-17,5,bind)

def mantle(a,t):
    cloak(a,t)
    b='chest'
    for s,sd in [(1,'l'),(-1,'r')]:
        arm='upperarm.'+sd
        def shp(p,y,h,k,bone=arm):a.crest([(s*x,z) for x,z in p],y,h,k,bone)
        if t==0:
            for j in range(5):
                a.leaf(s*(175+j*27),-75-j*6,1350-j*26,s*(89+24*j),231-j*39,48,arm,3 if j%2==0 else 2)
            a.bud(s*267,-159,1370,61,arm)
            a.spike([(s*316,12,1373,22),(s*418,20,1459,16),(s*426,0,1542,2)],arm)
            for j in range(3):a.leaf(s*(34+42*j),-189,1284+j*13,s*86,117,26,b,2)
        elif t==1:
            for j in range(6):
                z=1371-35*j
                shp([(154,z),(286,z+44),(488-17*j,z+174-15*j),(420-16*j,z+73-10*j),(289,z-7),(197,z-32)],-69-j*8,42,2 if j%2 else 3)
            a.ring(s*269,-156,1350,61,10,arm)
            a.gem(s*269,-163,1350,51,arm,6,1)
            for j in range(3):
                shp([(19,1269-j*41),(143,1323-j*46),(208,1375-j*54),(166,1308-j*47),(40,1227-j*42)],-179,32,2 if j%2 else 3,b)
        else:
            for j in range(4):
                x=222+40*j
                a.spike([(s*x,10,1374-j*32,41),(s*(x+55),26,1474-j*40,30),(s*(x+80),46,1596-j*42,1)],arm,3 if j%2 else 7)
            for j in range(3):
                shp([(180,1371-j*51),(308,1427-j*51),(468-j*15,1392-j*49),(399-j*12,1301-j*51),(302,1263-j*51)],-94-j*5,36,2 if j!=1 else 7)
            a.ring(s*290,-167,1344,49,6,arm,5)
            for j in range(3):
                a.leaf(s*40,-195,1270-j*38,s*158,97-j*20,28,b,7 if j==0 else 2)
        # Articulated trim around each side of the waist
        for i in range(3):
            z=1045+i*55
            shp([(42,z+10),(155,z+66),(135,z+14),(61,z-13)],-161,31,1,c.nearest_weights)
        for j in range(6):
            a.gem(s*(45+21*j),-176+2*j,993,7,'hips',5,1)
        a.rope([(s*31,-185,979),(s*78,-181,941),(s*126,-170,933),(s*174,-156,965)],'hips',5,4)
    a.ring(0,-224,1296,64,6,b,5)
    for j in range(8):
        u=j*pi/4
        a.gem(63*cos(u),-231,1296+63*sin(u),8,b,5,1)
    if t==1:
        a.crest([(0,1237),(24,1165),(0,1068),(-24,1165)],-195,23,6,b)
    else:
        for i in range(3):a.gem(0,-195,1180-i*53,10,b,6,1.7)

def trim(a,t,slot):
    for s,sd in [(1,'l'),(-1,'r')]:
        if slot=='gloves':
            b='lowerarm.'+sd
            for j in range(3):
                z=816+53*j
                x=360-17*j
                a.crest([(s*(x-68),z+58),(s*(x-16),z+35),(s*(x+53),z+94),(s*(x+77),z+30),(s*x,z-22)],-65,26,1 if j%2 else 2,b)
            a.gem(s*341,-95,896,20,b)
            a.crest([(s*370,827),(s*433,775),(s*420,721),(s*385,702),(s*334,777)],-40,26,2,'hand.'+sd)
            if t==0:a.leaf(s*381,-52,883,s*85,170,31,b)
            elif t==2:a.spike([(s*406,19,897,20),(s*466,31,1050,2)],b,3)
            else:
                for i in range(3):a.leaf(s*379,-51,852+i*45,s*90,86,22,b,3)
        elif slot=='bottom':
            b='upperleg.'+sd
            if t==2:
                for j in range(4):
                    z=935-64*j
                    a.crest([(s*74,z),(s*195,z+12),(s*(280-j*9),z-101),(s*164,z-173),(s*86,z-87)],-129-j*2,30,2 if j%2 else 7,b)
            if t==0:
                for j in range(2):a.leaf(s*(109+70*j),-152,898,s*(48+54*j),-238+j*35,36,b,3 if j else 2)
            for j in range(3):
                a.gem(s*110,-182,823-j*52,8,b,5,1) if t==1 else None
            b='lowerleg.'+sd
            a.leaf(s*198,-69,500,s*74,139,26,b,2 if t==0 else 3)
            a.crest([(s*154,571),(s*197,503),(s*155,424),(s*109,503)],-110,20,1,b)
            a.gem(s*155,-132,512,19,b)
        else:
            b='lowerleg.'+sd
            for j in range(3):
                z=195+j*56
                a.crest([(s*116,z+81),(s*188,z+18),(s*267,z+89),(s*255,z+34),(s*187,z-22),(s*120,z+40)],-21,21,1 if j%2 else 2,b)
            a.crest([(s*169,423),(s*210,350),(s*189,157),(s*146,339)],-43,24,2,b)
            a.gem(s*175,-67,339,14,b)
            for j in range(2):
                a.lathe([(65+j*26,s*209,-19+j*42,111-j*9,155-j*19),(81+j*26,s*209,-12+j*42,107-j*9,151-j*19)],[4],'foot.'+sd)
            if t==1:a.leaf(s*230,-18,204,s*75,112,22,b,3)
    if slot=='bottom':
        a.crest([(0,921),(30,842),(0,699),(-30,842)],-191,18,1,c.skirt_w)
        a.gem(0,-208,835,15,c.skirt_w,6,2.2)

def material(name,metal,rough,glow=False):
    m=bpy.data.materials.new(name)
    m.use_nodes=True
    tree=m.node_tree
    p=tree.nodes.get('Principled BSDF')
    v=tree.nodes.new('ShaderNodeVertexColor');v.layer_name='Tint'
    tree.links.new(v.outputs[0],p.inputs['Base Color'])
    p.inputs['Metallic'].default_value=metal
    p.inputs['Roughness'].default_value=rough
    if glow:
        p.inputs['Emission Color'].default_value=c.srgb(base.pal[6])
        p.inputs['Emission Strength'].default_value=2.7
    return m

def save_piece(ob,slot,sid,mats):
    ob.name=slot+'__'+sid
    ob.parent=c.rig
    ob.matrix_parent_inverse=c.rig.matrix_world.inverted()
    ob.modifiers.new('HB_Rig','ARMATURE').object=c.rig
    m=ob.data
    m.materials.clear()
    for mat in mats:m.materials.append(mat)
    tint=m.color_attributes['Tint']
    m.color_attributes.active_color=tint
    m.color_attributes.render_color_index=list(m.color_attributes.keys()).index('Tint')
    lookup={tuple(round(v,4) for v in c.srgb(h)):j for j,h in enumerate(base.pal)}
    for f in m.polygons:
        code=lookup.get(tuple(round(v,4) for v in tint.data[f.loop_start].color),0)
        f.material_index=2 if code==6 else 1 if code in (0,8,9) else 0
    bpy.ops.object.select_all(action='DESELECT')
    c.rig.select_set(True);ob.select_set(True)
    bpy.context.view_layer.objects.active=c.rig
    bpy.ops.export_scene.gltf(filepath=os.path.join(c.OUT,ob.name+'.glb'),export_format='GLB',
        use_selection=True,export_animations=False,export_vertex_color='ACTIVE',export_skins=True,
        export_morph=False,export_def_bones=True)
    ob.hide_set(True);ob.hide_render=True

def forge(sets,custom=None,gallery=None):
    sc=bpy.context.scene
    bpy.context.preferences.filepaths.use_file_compression=True
    bpy.context.preferences.filepaths.save_version=0
    for ob in list(bpy.data.objects):
        if ob.name not in bpy.context.view_layer.objects:continue
        ob.hide_render=True
        if ob.type=='MESH':ob.hide_set(True)
    for k in c.body.data.shape_keys.key_blocks[1:]:k.value=c.LOOK.get(k.name,0)
    under=base.bases()
    for ob in under.values():ob.hide_render=True;ob.hide_set(True)
    groups=[]
    for t,(sid,pal) in enumerate(sets.items()):
        base.pal=pal
        mats=[material(sid+'_Metal',.63,.29),material(sid+'_Veludo',0,.83),material(sid+'_Luz',.11,.21,True)]
        group=[]
        for slot in base.slots:
            a=Part()
            if custom:custom(a,t,slot)
            elif slot=='helm':base.helm(a,t);crown(a,t)
            elif slot=='top':base.torso(a,t);mantle(a,t)
            else:base.limbs(a,t,slot);trim(a,t,slot)
            ob=a.build(slot)
            if slot in under:
                sub=under[slot].copy();sub.data=under[slot].data.copy();c.COL.objects.link(sub)
                sub.hide_set(False);sub.hide_render=False
                attr=sub.data.color_attributes['Tint']
                for item in attr.data:item.color=c.srgb(pal[0])
                ob=c.join([ob,sub],slot)
            save_piece(ob,slot,sid,mats)
            group.append(ob)
        groups.append(group)
    for ob in under.values():bpy.data.objects.remove(ob,do_unlink=True)
    c.rig.hide_set(True)
    cam=bpy.data.objects.new('Retrato',bpy.data.cameras.new('Retrato'));c.COL.objects.link(cam)
    sc.camera=cam;cam.data.type='ORTHO'
    cam.location=(0,-7,1.08);cam.rotation_euler=(pi/2,0,0)
    cam.data.ortho_scale=2.37
    sc.render.resolution_x=660;sc.render.resolution_y=1160;sc.render.resolution_percentage=100
    sc.render.image_settings.file_format='PNG'
    sc.world=bpy.data.worlds.new('Noite');sc.world.color=(.012,.02,.04)
    sc.render.engine='BLENDER_WORKBENCH'
    sc.display.shading.light='STUDIO'
    sc.display.shading.color_type='VERTEX'
    sc.display.shading.show_cavity=True
    sc.display.shading.cavity_type='WORLD'
    sc.view_settings.view_transform='Standard'
    for area in bpy.context.screen.areas:
        if area.type=='VIEW_3D':
            v=area.spaces.active;v.overlay.show_overlays=False;v.shading.color_type='VERTEX'
            v.region_3d.view_rotation=cam.rotation_euler.to_quaternion()
            v.region_3d.view_location=(0,0,1.06);v.region_3d.view_distance=2.1;v.region_3d.view_perspective='ORTHO'
    for sid,group in zip(sets,groups):
        for ob in group:ob.hide_render=False;ob.hide_set(False)
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(c.ROOT,'tools','blender','source','armor_'+sid+'.blend'))
        for ob in group:ob.hide_render=True;ob.hide_set(True)
    if gallery:
        gallery(sc,cam,groups)
        return
    for i,group in enumerate(groups):
        for ob in group:
            ob.hide_render=False;ob.hide_set(False);ob.modifiers.clear();ob.parent=None
            ob.location=((i-1)*1.115,0,0)
    sc.render.resolution_x=1620;sc.render.resolution_y=1120
    cam.data.ortho_scale=3.44
    def photo(angle,tag):
        for group in groups:
            for ob in group:ob.rotation_euler.z=angle
        sc.render.filepath=os.path.join(out,tag+'.png')
        bpy.ops.render.render(write_still=True)
    photo(0,'frente')
    photo(pi,'costas')
    cam.data.ortho_scale=3.78
    photo(.56,'perfil')



    # Gallery render with the same metal, textile and emissive materials as the exports.
    for ob in list(sc.objects):
        if ob.type=='LIGHT':ob.hide_render=True
    sc.render.engine='CYCLES'
    sc.cycles.samples=9
    sc.cycles.max_bounces=3
    sc.cycles.use_denoising=True
    sc.world.color=(.27,.32,.43)
    sc.view_settings.view_transform='AgX'
    sc.view_settings.look='AgX - Medium High Contrast'
    sc.view_settings.exposure=-.12
    def light(pos,power,size,color,target=(0,0,1)):
        lamp=bpy.data.lights.new('Softbox','AREA')
        lamp.energy=power;lamp.shape='DISK';lamp.size=size;lamp.color=color
        ob=bpy.data.objects.new('Softbox',lamp);c.COL.objects.link(ob)
        ob.location=pos
        ob.rotation_euler=(Vector(target)-ob.location).to_track_quat('-Z','Y').to_euler()
    light((-3,-3,4.2),380,3.3,(1,.83,.65))
    light((3,-2,2.3),220,2.6,(.56,.79,1))
    light((0,1.1,3.6),510,2.8,(.59,.78,1))
    light((0,-4,1.1),115,2,(1,.86,.77))
    # Curved cyclorama
    p=[(-4,-.002),(.65,-.002)]+[(.65+cos(q*pi/20),1+sin(q*pi/20)) for q in range(-9,1)]+[(1.65,5)]
    mesh=bpy.data.meshes.new('Fundo')
    mesh.from_pydata([(x,y,z) for y,z in p for x in (-8,8)],[],[(j,j+1,j+3,j+2) for j in range(0,len(p)*2-2,2)])
    wall=bpy.data.objects.new('Fundo',mesh);c.COL.objects.link(wall)
    m=bpy.data.materials.new('Ardósia');m.use_nodes=True
    shader=m.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Base Color'].default_value=(.009,.015,.032,1)
    shader.inputs['Roughness'].default_value=.88
    shader.inputs['Specular IOR Level'].default_value=.15
    wall.data.materials.append(m)
    for f in mesh.polygons:f.use_smooth=True
    cam.location=(0,-7,1.51)
    cam.rotation_euler=(Vector((0,0,1.075))-cam.location).to_track_quat('-Z','Y').to_euler()
    cam.data.ortho_scale=3.56
    sc.render.resolution_x=1920;sc.render.resolution_y=1312
    photo(.105,'lendarias')

if __name__=="__main__":forge(sets)
