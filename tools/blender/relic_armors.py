import os, sys, math, bpy, bmesh
from math import sin,cos,pi,tau
from mathutils import Vector
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import cloth_sets as c

# Millimetres in rest space. Each closed solid gets its own bone binding.
sets={
 'jardim_jade':('122e32','19584e','26926c','b8dfbe','dea75b','fff0b6','5fffd1','ff9b99'),
 'sol_onix':('101426','192342','184e91','30b9d9','d08a30','ffda73','ff6c27','942329'),
 'corte_mare':('101c36','263858','52759c','bcddec','bc7853','ffd39b','52fbff','10aaae')}
slots=['helm','top','gloves','bottom','feet']
out=os.path.join(c.ROOT,'docs','art','armaduras_reliquias')
os.makedirs(out,exist_ok=True)
def cloth(p,n):return '242936'
def gloves():
    bm=c.region_bm({7})
    c.inflate(bm,.007,iters=2)
    return c.finish(bm,'mitenes',radial=True,ratio=.35,paint=cloth,thick=.003,gap=.004)
def bases():
    return dict(top=c.jacket(.012,.945,cloth,.23,regions=(3,5,6)),bottom=c.trousers(.01,1.04,.28,cloth),
                gloves=gloves())

class Part:
    def __init__(self):
        self.verts=[]; self.faces=[]; self.colors=[]; self.weights=[]
    def solid(self,rings,colors,bone):
        n=len(rings[0]); start=len(self.verts)
        for row in rings:
            for xyz in row:
                p=Vector(xyz)*.001
                self.verts.append(p)
                self.weights.append({bone:1} if isinstance(bone,str) else bone(p))
        self.faces.append(tuple(range(start,start+n))[::-1]);self.colors.append(colors[0])
        for j,k in enumerate(colors):
            for i in range(n):
                a=start+i+j*n; b=start+(i+1)%n+j*n
                self.faces.append((a,b,b+n,a+n));self.colors.append(k)
        self.faces.append(tuple(range(len(self.verts)-n,len(self.verts))));self.colors.append(colors[-1])
    def lathe(self,rows,colors,bone,n=16):
        self.solid([[(x+a*sin(t*tau/n),y-b*cos(t*tau/n),z) for t in range(n)] for z,x,y,a,b in rows],colors,bone)
    def crest(self,points,y,h,k,bone,rim=4):
        x=sum(p[0] for p in points)/len(points); z=sum(p[1] for p in points)/len(points)
        self.solid([[(x+(u-x)*r,y-depth*h,z+(v-z)*r) for u,v in points] for r,depth in [(1,0),(1,.42),(.79,.72),(.39,1)]],[1,rim,k],bone)
    def gem(self,x,y,z,r,bone,k=6,elong=1.18):
        self.crest([(x+r*sin(t*pi/4),z+r*elong*cos(t*pi/4)) for t in range(8)],y,r*.61,k,bone,5)
    def spike(self,pts,bone,k=4):
        rows=[]
        for j,(x,y,z,r) in enumerate(pts):
            v=(Vector(pts[min(j+1,len(pts)-1)][:3])-Vector(pts[max(0,j-1)][:3])).normalized()
            u=v.cross(Vector((0,1,0))).normalized(); w=v.cross(u)
            rows.append([Vector((x,y,z))+r*(u*cos(i*pi/4)+w*sin(i*pi/4)) for i in range(8)])
        self.solid(rows,[k]*(len(rows)-1),bone)
    def build(self,name):
        m=bpy.data.meshes.new(name);m.from_pydata(self.verts,[],self.faces);m.update()
        att=m.color_attributes.new('Tint','FLOAT_COLOR','CORNER')
        for face,k in zip(m.polygons,self.colors):
            for l in face.loop_indices:att.data[l].color=c.srgb(pal[k])
        bm=bmesh.new();bm.from_mesh(m)
        bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(m);bm.free()
        m.color_attributes.active_color=m.color_attributes['Tint']
        ob=bpy.data.objects.new(name,m);c.COL.objects.link(ob)
        for bn in sorted(c.BONES):ob.vertex_groups.new(name=bn)
        for i,ws in enumerate(self.weights):
            pairs=sorted(ws.items(),key=lambda t:-t[1])[:4]; total=sum(v for _,v in pairs)
            for bn,v in pairs:ob.vertex_groups[bn].add([i],v/total,'REPLACE')
        return ob

def helm(a,t):
    b='head'
    a.lathe([(1459,0,29,117,154),(1490,0,24,147,188),(1595,0,20,165,194),(1678,0,25,167,192),
             (1710,0,29,171,193),(1794,0,32,144,157),(1850,0,34,90,98),(1875,0,34,25,28)],[4,1,0,4,2,1,4],b,24)
    for s in [-1,1]:
        def mask(pts,y,h,k,r=4):a.crest([(s*x,z) for x,z in pts],y,h,k,b,r)
        mask([(4,1680),(78,1684),(157,1745),(139,1667),(39,1639)],-156,41,3)
        mask([(16,1623),(124,1655),(142,1611),(81,1514),(20,1489)],-149,39,2)
        mask([(26,1639),(108,1661),(83,1641),(36,1631)],-174,13,6,6)
        if t==0:
            a.spike([(s*112,0,1750,37),(s*208,9,1840,28),(s*221,29,1945,17),(s*193,36,2018,1)],b)
            a.spike([(s*201,12,1840,20),(s*274,12,1895,12),(s*298,17,1955,1)],b)
            mask([(109,1670),(133,1788),(201,1893),(186,1785),(153,1714)],-100,50,2)
        elif t==1:
            mask([(109,1762),(186,1953),(205,1814),(174,1686),(127,1662)],-51,66,1)
            mask([(138,1760),(184,1904),(183,1779),(154,1724)],-103,27,7)
            for i in range(4):
                z=1705-i*55
                mask([(120,z),(171+i*8,z+32),(193+i*8,z-43),(131,z-64)],-85,46,2 if i%2 else 1)
        else:
            for i in range(3):
                z=1560+i*56
                mask([(115,z),(157,z+75),(227+i*12,z+144),(194,z+35),(143,z-17)],-65,51,3 if i==2 else 7)
    a.crest([(0,1853),(51,1720),(17,1622),(0,1567),(-17,1622),(-51,1720)],-161,51,4,'head',5)
    a.gem(0,-205,1724,29,b)
    if t==2:
        a.spike([(0,-27,1838,53),(0,7,1948,42),(0,116,1989,31),(0,211,1913,21),(0,245,1819,2)],b,7)
        for x in range(-2,3):a.crest([(x*17-4,1595),(x*17+4,1595),(x*16+3,1516),(x*16-3,1516)],-173,11,0,b,0)
    else:a.crest([(0,1610),(47,1574),(33,1497),(0,1473),(-33,1497),(-47,1574)],-167,31,1,b)
    a.lathe([(1412,0,48,115,116),(1450,0,48,126,131),(1494,0,48,112,123)],[1,4],'neck')

def torso(a,t):
    b='chest'
    a.lathe([(993,0,14,173,155),(1094,0,10,179,165),(1223,0,27,207,189),(1320,0,40,226,201),(1382,0,44,198,175),(1418,0,52,123,128)],[1,1,2,2,4],c.nearest_weights,24)
    for j in range(3):
        z=1038+57*j
        a.crest([(-137,z+66),(0,z+34),(137,z+66),(110,z+3),(0,z-24),(-110,z+3)],-146-j*5,37,1 if j%2 else 2,c.nearest_weights)
    a.lathe([(948,0,12,202,179),(964,0,12,205,182),(1019,0,12,203,180),(1028,0,12,199,174)],[4,0,4],'hips')
    a.gem(0,-175,992,45,'hips')
    for s,sd in [(1,'l'),(-1,'r')]:
        arm='upperarm.'+sd
        for i in range([2,4,3][t]):
            z=1345-i*(40 if t==1 else 47); x=s*(223+14*i); r=[125,106,145][t]-i*10
            a.lathe([(z-40,x,17,r,139-i*7),(z-24,x,17,r+5,145-i*7),(z+34,x,17,r-8,120-i*5),(z+88,x,17,r*.52,72)],[4,2 if i%2==0 else 1,3 if t!=1 else 4],arm,12)
        if t==2:
            for j in range(3):a.spike([(s*(227+j*33),10,1401-j*19,29),(s*(246+j*46),6,1496-j*24,2)],arm,3)
        if t==0:
            for j in range(3):
                x=186+j*45
                a.crest([(s*x,1360),(s*(x+30),1444),(s*(x+83),1476-j*28),(s*(x+52),1371),(s*(x+24),1321)],-97,44,2,arm)
        if t==1:
            for j in range(4):
                a.crest([(s*31,1300-j*23),(s*179,1375-j*29),(s*148,1330-j*29),(s*31,1276-j*23)],-154,31,3 if j%2 else 2,b)
        else:
            for j in range(2):
                z=1378-j*66
                a.crest([(s*9,z-78),(s*95,z-22),(s*187,z),(s*151,z-72),(s*33,z-119)],-145,48,3 if j==0 else 2,b)
        a.gem(s*240,-125,1349,24,arm)
    a.crest([(0,1389),(69,1297),(0,1175),(-69,1297)],-181,38,1,b)
    a.gem(0,-216,1293,40,b,6,1.46 if t!=1 else 1)
    if t==0:
        for j in range(5):
            u=j*tau/5
            a.gem(48*sin(u),-212,1293+48*cos(u),17,b,7)
    for s,sd in [(1,'l'),(-1,'r')]:
        arm='upperarm.'+sd
        if t==1:
            for j in range(3):
                z=1310+j*33
                a.crest([(s*222,z),(s*322,z+55),(s*(394-j*13),z+67),(s*321,z+9),(s*251,z-29)],-100,43,2 if j!=1 else 3,arm)
        elif t==2:
            a.crest([(s*203,1395),(s*287,1447),(s*369,1372),(s*294,1260),(s*221,1308)],-112,39,1,arm)
            a.gem(s*287,-148,1364,34,arm)
        else:
            a.spike([(s*244,10,1380,23),(s*322,33,1410,16),(s*353,53,1468,1)],arm)
    # Dorsal overlapping plates
    for j in range(3):
        z=1150+j*74
        a.crest([(0,z-57),(134,z+32),(105,z+64),(0,z+35),(-105,z+64),(-134,z+32)],150+j*29,-34,2,b)

def limbs(a,t,slot):
    for s,sd in [(1,'l'),(-1,'r')]:
        if slot=='gloves':
            b='lowerarm.'+sd
            a.lathe([(796,s*365,27,62,72),(822,s*356,27,73,79),(846,s*349,27,64,72),(974,s*307,27,88,98),(997,s*300,27,93,99),(1014,s*295,27,86,93)],[4,1,2,4,1],b)
            a.crest([(s*294,1021),(s*370,973),(s*356,826),(s*263,952)],-56,31,3,b)
            a.gem(s*316,-83,948,19,b)
            a.lathe([(767,s*371,27,70,81),(785,s*370,27,75,85),(811,s*363,27,75,82),(865,s*348,27,81,89),(881,s*341,27,85,91)],[4,1,2,4],b)
            if t==0:
                a.crest([(s*341,850),(s*387,932),(s*409,1014),(s*355,978)],-42,28,2,b)
            elif t==1:
                for j in range(2):
                    a.lathe([(908+j*60,s*(328-18*j),27,93,105),(923+j*60,s*(322-18*j),27,94,106)],[4],b)
            else:
                for j in range(2):a.spike([(s*(388-13*j),16,898+55*j,29),(s*(446-17*j),20,946+69*j,1)],b,7)
        if slot=='bottom':
            b='upperleg.'+sd
            for i in range([2,3,3][t]):
                z=958-i*64; x=134+10*i
                a.crest([(s*(x-83),z),(s*(x+75),z+10),(s*(x+100),z-81),(s*(x+29),z-130),(s*(x-63),z-93)],-118+i*7,48,2 if i%2 else 1,b)
            a.lathe([(471,s*160,76,88,111),(546,s*155,60,91,116),(563,s*150,58,89,114)],[1,4],'lowerleg.'+sd)
            a.crest([(s*155,618),(s*230,548),(s*210,472),(s*159,435),(s*90,491),(s*91,555)],-50,53,2,'lowerleg.'+sd)
            a.gem(s*155,-98,528,23,'lowerleg.'+sd)
        if slot=='feet':
            foot='foot.'+sd
            a.lathe([(0,s*208,40,115,216),(25,s*208,40,119,218),(40,s*208,40,119,216),(72,s*208,43,116,210),(119,s*208,77,99,171),(163,s*203,129,85,102)], [0,4,1,2,1],foot,16)
            a.lathe([(34,s*209,-66,113,122),(50,s*209,-67,116,124),(86,s*208,-55,104,115),(109,s*207,-32,77,82)],[4,2,3 if t!=1 else 1],foot,12)
            a.crest([(s*207,122),(s*263,73),(s*207,47),(s*153,73)],-164,25,2,foot)
            b='lowerleg.'+sd
            a.lathe([(111,s*204,132,79,95),(138,s*202,128,82,99),(320,s*180,111,95,111),(386,s*172,93,104,119),(407,s*170,91,99,116)],[4,1,2,4],b)
            a.crest([(s*168,430),(s*235,353),(s*206,125),(s*117,340)],-12,34,3,b)
            a.gem(s*174,-40,336,19,b)
    if slot=='bottom':
        for s,sd in [(1,'l'),(-1,'r')]:
            if t==0:
                a.crest([(s*148,926),(s*238,851),(s*271,621),(s*169,706),(s*120,818)],-137,36,2,'upperleg.'+sd)
            if t==1:
                a.crest([(s*39,938),(s*143,934),(s*197,638),(s*114,570)],-145,29,1,'upperleg.'+sd)
                a.crest([(s*59,913),(s*119,919),(s*159,675),(s*123,631)],-168,13,2,'upperleg.'+sd)
        end=[612,514,677][t]
        for i in range(2):
            r=82-20*i
            a.crest([(-r,961),(r,961),(r*.71,end+79+i*36),(0,end+i*36),(-r*.71,end+79+i*36)],-149-i*15,21,7 if not i else 1,c.skirt_w)
        a.gem(0,-185,835,28,c.skirt_w)

if __name__ == "__main__":
    sc=bpy.context.scene
    bpy.context.preferences.filepaths.use_file_compression=True
    for ob in bpy.data.objects:ob.hide_render=True
    for k in c.body.data.shape_keys.key_blocks[1:]:k.value=c.LOOK.get(k.name,0)
    base=bases()
    for ob in base.values():ob.hide_render=True;ob.hide_set(True)
    allsets=[]
    for t,(sid,pal) in enumerate(sets.items()):
        group=[]
        for slot in slots:
            a=Part()
            if slot=='helm':helm(a,t)
            elif slot=='top':torso(a,t)
            else:limbs(a,t,slot)
            ob=a.build(slot)
            if slot in base:
                lining=base[slot].copy();lining.data=base[slot].data.copy();c.COL.objects.link(lining)
                lining.hide_set(False);lining.hide_render=False
                att=lining.data.color_attributes['Tint']
                for f in lining.data.polygons:
                    col=c.srgb(pal[1 if slot=='gloves' and f.center.z>.75 else 0])
                    for l in f.loop_indices:att.data[l].color=col
                ob=c.join([ob,lining],slot)
            c.export(ob,slot,sid)
            group.append(ob)
        allsets.append(group)
    for ob in base.values():bpy.data.objects.remove(ob,do_unlink=True)
    for ob in bpy.data.objects:
        if ob.type=='MESH' and ob.name in bpy.context.view_layer.objects:ob.hide_render=True;ob.hide_set(True)
    mat=bpy.data.materials['Mat_Vest']
    mat.use_nodes=True
    node=mat.node_tree.nodes.new('ShaderNodeVertexColor');node.layer_name='Tint'
    bs=mat.node_tree.nodes.get('Principled BSDF')
    mat.node_tree.links.new(node.outputs[0],bs.inputs['Base Color'])
    bs.inputs['Metallic'].default_value=.37
    bs.inputs['Roughness'].default_value=.39
    sc.render.engine='BLENDER_WORKBENCH'
    sc.display.shading.light='STUDIO'
    sc.display.shading.color_type='VERTEX'
    sc.display.shading.show_cavity=True
    sc.display.shading.cavity_type='WORLD'
    sc.display.shading.curvature_ridge_factor=1.2
    sc.world=bpy.data.worlds.new('Noite');sc.world.color=(.015,.025,.043)
    sc.view_settings.view_transform='Standard'
    cam=bpy.data.objects.new('Mostruário',bpy.data.cameras.new('Foto'));c.COL.objects.link(cam)
    sc.camera=cam;cam.data.type='ORTHO'
    cam.location=(0,-6,1.04);cam.rotation_euler=(pi/2,0,0)
    cam.data.ortho_scale=2.26
    sc.render.resolution_x=560;sc.render.resolution_y=1050;sc.render.resolution_percentage=100
    bpy.context.preferences.filepaths.save_version=0
    c.rig.hide_set(True)
    for ob in bpy.data.objects:
        if ob.type=='MESH' and ob not in sum(allsets,[]) and ob.name in bpy.context.view_layer.objects:ob.hide_set(True)
    for area in bpy.context.screen.areas:
        if area.type=='VIEW_3D':
            v=area.spaces.active;v.overlay.show_overlays=False;v.shading.color_type='VERTEX'
            v.region_3d.view_rotation=cam.rotation_euler.to_quaternion()
            v.region_3d.view_location=(0,0,1);v.region_3d.view_distance=2;v.region_3d.view_perspective='ORTHO'
    for sid,group in zip(sets,allsets):
        for ob in group:ob.hide_render=False;ob.hide_set(False)
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(c.ROOT,'tools','blender','source','armor_'+sid+'.blend'))
        sc.render.filepath=os.path.join(out,sid+'.png');bpy.ops.render.render(write_still=True)
        for ob in group:ob.hide_render=True;ob.hide_set(True)
    for idx,group in enumerate(allsets):
        for ob in group:
            ob.hide_render=False;ob.hide_set(False);ob.modifiers.clear();ob.parent=None
            ob.location=((idx-1)*.994,0,0)
    sc.render.resolution_x=1590;sc.render.resolution_y=1120
    cam.data.ortho_scale=3.17
    for angle,tag in [(0,'frente'),(.50,'perspectiva'),(pi,'costas')]:
        for group in allsets:
            for ob in group:ob.rotation_euler.z=angle
        sc.render.filepath=os.path.join(out,tag+'.png');bpy.ops.render.render(write_still=True)




