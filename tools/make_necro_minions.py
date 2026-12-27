"""Rebuild the three rigged summons. Run with Python 3 + NumPy, then import in Godot.
Art coordinates: centimetres, Y up, +Z towards viewer. One rigid skin per model.
UV.x encodes spirit light, UV.y encodes metal (see minion_rig.gd).
"""
import json
import struct
from math import cos, sin, tau, pi
from pathlib import Path
import numpy as np

OUT = Path(__file__).resolve().parents[1] / 'assets/creatures/undead'
V = np.asarray
ivory, bone, shade, joint = 'fff0c4', 'e6c997', 'a18159', '675044'
pit, hide, leather, stitch = '201925', '513338', '8b5639', 'ce9460'
iron, steel, edge, brass = '313047', '666981', 'a8b7c5', 'deb16e'
cloth, teal, violet, plum = '203947', '34616a', '64436c', '372840'
soul, mint, fire = '23ffe5', 'caffff', '0aabac'


def occlusion(triangles, normals):
    # Sample the surface, then test sky visibility on a Fibonacci sphere.
    rng = np.random.default_rng(11)
    a,b,c = triangles.transpose(1,0,2)
    areas = np.linalg.norm(np.cross(b-a,c-a), axis=1)
    indices = rng.choice(len(a), 180000, p=areas/areas.sum())
    weights = rng.dirichlet([1,1,1], len(indices))
    sample = (triangles[indices] * weights[:,:,None]).sum(axis=1)
    vertices = triangles.reshape(-1,3)
    points = np.vstack([vertices, sample])
    dark = np.zeros(len(vertices))
    for i in range(40):
        y = (i+.5)/20-1
        x,z = sin(i*2.4),cos(i*2.4)
        r = (1-y*y)**.5
        direction = V([x*r,y,z*r])
        right = V([z,0,-x])
        up = np.cross(direction,right)
        u,v,d = (points @ V([right,up,direction]).T).T
        idx = ((u+2.6)*100).astype(int)*512 + ((v+2.6)*100).astype(int)
        depth = np.full(512*512,-10.)
        np.maximum.at(depth,idx,d)
        blocked = (depth[idx[:len(vertices)]]-d[:len(vertices)]) > .016
        facing = np.maximum(0,normals @ direction).repeat(3)
        dark += blocked*facing
    return np.clip(1-dark*.064,.44,1)


class Skin:
    def __init__(self):
        self.joints, self.faces, self.names = [], [], {}

    def pivot(self, name, parent, at):
        self.active = len(self.joints)
        self.names[name] = self.active
        self.joints.append((name, self.names.get(parent), V(at) * .01))

    def face(self, col, *points):
        self.faces.append((self.active, col, *points[:3]))
        if len(points) == 4:
            self.faces.append((self.active, col, points[0], *points[2:]))

    def export(self, name):
        # Bake flat normals and a small amount of cavity shading into the vertex palette.
        ids, colors, *corners = zip(*self.faces)
        p = np.stack(corners, axis=1) * .01
        normal = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
        length = np.linalg.norm(normal, axis=1)
        valid = length > 1e-9
        normal = normal[valid] / length[valid, None]
        positions = p[valid].reshape(-1, 3)
        colors = V(colors)[valid]
        light = np.array([1. if c in (soul, mint) else .48 if c == fire else 0. for c in colors])
        metal = np.isin(colors, [iron, steel, edge, brass])
        rgb = np.array([list(bytes.fromhex(c)) for c in colors]) / 255.
        factor = np.random.default_rng(42).uniform(.94, 1.04, len(rgb))
        factor *= .90 + .12 * normal[:, 1]
        rgb *= np.where(light > 0, 1, factor)[:, None]
        ao = occlusion(p[valid],normal)
        ao[light.repeat(3) > 0] = 1
        palette = (np.clip(rgb.repeat(3,0)*ao[:,None], 0, 1) ** 2.2 * 255).round()
        nodes, views, accessors, buf, bind = [], [], [], bytearray(), []
        for i, (label, parent, at) in enumerate(self.joints):
            local = at.copy()
            if parent is not None:
                nodes[parent].setdefault('children', []).append(i)
                local -= self.joints[parent][2]
            nodes.append(dict(name=label, translation=list(local)))
            matrix = np.eye(4)
            matrix[3, :3] = -at
            bind.append(matrix)

        def chunk(values, fmt='VEC3', byte=False, normalized=False, bounds=False):
            data = V(values, dtype='u1' if byte else '<f4')
            index = len(views)
            views.append(dict(buffer=0, byteOffset=len(buf), byteLength=data.nbytes))
            item = dict(bufferView=index, componentType=5121 if byte else 5126,
                        count=len(data), type=fmt)
            if normalized:
                item['normalized'] = True
            if bounds:
                item.update(min=data.min(0).tolist(), max=data.max(0).tolist())
            accessors.append(item)
            buf.extend(data.tobytes())
            buf.extend(bytes(-len(buf) % 4))
            return index

        joints = np.zeros((len(positions), 4))
        joints[:, 0] = V(ids)[valid].repeat(3)
        attrs = dict(POSITION=chunk(positions, bounds=True), NORMAL=chunk(normal.repeat(3, 0)),
                     COLOR_0=chunk(np.c_[palette, np.full(len(palette), 255)], 'VEC4', True, True),
                     TEXCOORD_0=chunk(np.c_[light, metal].repeat(3, 0), 'VEC2'),
                     JOINTS_0=chunk(joints, 'VEC4', True),
                     WEIGHTS_0=chunk(np.tile([255, 0, 0, 0], (len(positions), 1)), 'VEC4', True, True))
        skin = dict(joints=list(range(len(nodes))), inverseBindMatrices=chunk(bind, 'MAT4'))
        nodes.append(dict(name='Undead', mesh=0, skin=0))
        doc = dict(asset=dict(version='2.0'), scene=0, scenes=[dict(nodes=[0, len(nodes)-1])],
                   nodes=nodes, skins=[skin], meshes=[dict(primitives=[dict(attributes=attrs)])],
                   buffers=[dict(byteLength=len(buf))], bufferViews=views, accessors=accessors)
        meta = json.dumps(doc, separators=(',', ':')).encode()
        meta += b' ' * (-len(meta) % 4)
        OUT.mkdir(exist_ok=True)
        with (OUT / (name + '.glb')).open('wb') as f:
            f.write(struct.pack('<4s4I', b'glTF', 2, 28+len(meta)+len(buf), len(meta), 0x4e4f534a))
            f.write(meta)
            f.write(struct.pack('<I4s', len(buf), b'BIN\0'))
            f.write(buf)
        print(name, len(positions)//3, 'triangles')


def band(a, b, color):
    for j in range(len(a)):
        mesh.face(color, a[j-1], a[j], b[j], b[j-1])


def loft(rows, color, n=8, phase=0):
    # Each section is (y, width radius, depth radius, x, z).
    rings = [np.array([(x+w*sin(i*tau/n+phase), y, z+d*cos(i*tau/n+phase))
                       for i in range(n)]) for y, w, d, x, z in rows]
    for j, (a, b) in enumerate(zip(rings, rings[1:])):
        band(a, b, color[j] if isinstance(color, list) else color)
    for ring, col in [(rings[0][::-1], color[0] if isinstance(color, list) else color),
                      (rings[-1], color[-1] if isinstance(color, list) else color)]:
        for i in range(2, n):
            mesh.face(col, ring[0], ring[i-1], ring[i])


def gem(at, radii, c, n=7):
    x, y, z = at
    w, h, d = radii
    loft([(y+h*v, w*r, d*r, x, z) for v, r in [(-1,.36),(-.22,1),(.56,.87),(1,.38)]], c, n)


def rod(a, b, r, t, col, n=6):
    a, b = V(a), V(b)
    axis = (b-a) / np.linalg.norm(b-a)
    u = np.cross(axis, [0, 0, 1] if abs(axis[2]) < .9 else [0, 1, 0])
    u /= np.linalg.norm(u)
    v = np.cross(axis, u)
    ring = V([u*cos(i*tau/n)+v*sin(i*tau/n) for i in range(n)])
    base, tip = a+ring*r, b+ring*t
    band(base, tip, col)
    for i in range(2, n):
        mesh.face(col, base[0], base[i], base[i-1])
        mesh.face(col, tip[0], tip[i-1], tip[i])


def line(points, radius, color, n=4):
    for a, b in zip(points, points[1:]):
        rod(a, b, radius, radius, color, n)


def plate(points, depth, col, bevel=None, peak=0):
    # Convex polygon, points in XY with optional Z slope.
    front = V(points, float)
    if np.cross(front[1]-front[0], front[2]-front[1])[2] < 0:
        front = front[::-1]
    middle = front.mean(axis=0)
    back = front - [0, 0, depth]
    band(back, front, col)
    if bevel:
        inset = .83*front + .17*middle + [0, 0, 1]
        band(front, inset, bevel)
        front = inset
    for i in range(len(front)):
        mesh.face(col, middle+[0, 0, peak], front[i-1], front[i])
        mesh.face(col, back.mean(axis=0), back[i], back[i-1])


def rune(x, y, z, s):
    line([(x+s*u,y+s*v,z) for u,v in [(0,-1),(0,.12),(-.45,.55),(0,1),(.45,.55),(0,.12)]], .086*s, soul)


def skull(at, size=1., lit=True, yaw=0, monster=False):
    # Work in local skull coordinates so the trophy skulls can face outwards.
    start = len(mesh.faces)
    loft([(-9,7,7,0,1),(-5,10,10,0,0),(3,12,12,0,-1),(10,10,10,0,-1),
          (14,6.6,7,0,-1),(15,3,4,0,-1)], [shade,bone,bone,ivory,ivory], 10)
    loft([(-15,4.5,4,0,6),(-13,7,5,0,6),(-9,7.5,5,0,5)], [bone,shade])
    gem((0,-9,9),(7,3.3,3.4),pit)
    for s in (-1,1):
        gem((8*s,-4,7.2),(3.4,3,3.5),bone,5)
        gem((5.7*s,.4,9),(5.25,4.8,3),pit,8)
        if lit:
            gem((5.6*s,.1,11.5),(3.05,2.55,1.3),fire,7)
            gem((5.6*s,.1,12.3),(2.15,1.93,1.4),soul,6)
            gem((5.5*s,.3,13.3),(1.1,1.2,.55),mint,5)
        plate([(s*x,y,z) for x,y,z in [(1,2.4,12),(1.8,6,11),(10,8,6.5),(10.7,5,8)]], 4, ivory, None, 2)
        rod((s*9,-5,5),(s*6,-13,7),2,1.1,bone)
        if monster:
            rod((s*8,6,2),(s*10,17,2),3.8,.2,bone)
    plate([(-6,-7,12),(-8,-4,10),(0,1,11.5),(8,-4,10),(6,-7,12)],4,bone,None,1)
    plate([(-2.1,-5.3,13),(0,.1,13),(2.1,-5.3,13)],2,pit)
    for i in range(-3,4):
        z = 12.35-.16*i*i
        rod((1.7*i,-6.25,z),(1.7*i,-9.1+.12*abs(i),z+.15),1.04,.6,ivory,5)
        rod((1.68*i,-12.3,z-.5),(1.68*i,-9.65,z),.95,.58,bone,5)
    mat = size * V([[cos(yaw),0,sin(yaw)],[0,1,0],[-sin(yaw),0,cos(yaw)]])
    for i in range(start,len(mesh.faces)):
        j,c,*ps = mesh.faces[i]
        mesh.faces[i] = (j,c,*(V(ps) @ mat.T + at))


def ribs():
    k = 1.54 if brute else 1
    rod((0,91,-2),(0,121,-9*k),4*k,4*k,shade)
    if brute:
        for s in [-1,1]:
            rod((0,139,0),(s*40,146,0),14,12,cloth,9)
            rod((0,150,-5),(s*39,153,-3),10,6,shade)
            rod((s*8,144,14),(s*35,152,9),3.4,2.6,bone)
            rod((s*13,148,9),(s*34,156,4),1.35,1.15,fire)
            rod((s*22,150,-7),(s*26,169,-8),6,.25,ivory)
            rod((s*17,152,-8),(s*13,163,-10),4,.25,bone)
    for i in range(10):
        y = 100+i*6
        gem((0,y,-3 if i<3 else -10*k),(5*k,3.7,5*k),bone if i%2 else shade,6)
        if brute:
            rod((0,y,-17),(0,y+4,-26),4,.3,bone)
    gem((0,132,0),(16*k,21,10*k),cloth,10)
    gem((0,130,1),(15*k,17,10*k),fire,10)
    gem((0,131,3),(8*k,15,10*k),soul)
    if brute:
        gem((0,110,0),(11,14,9),fire)
        gem((0,111,4),(6,12,6),soul)
        for y in [103,109,115]:
            gem((0,y,11),(4,2.6,2),teal,6)
    for i in range(5):
        y = 147 - i*6.4
        w = [16,19.5,20,19,16][i]*k
        for s in [-1,1]:
            path = [(s*x*w, y+h, z*k) for x,h,z in
                    [(.06,-1,12),(.68,-6,9.2),(.97,-4,4),(.98,0,-4),(.6,1,-10),(.07,0,-12)]]
            r = 2.05 if not brute else 2.65
            for j,(a,b) in enumerate(zip(path,path[1:])):
                rod(a,b,r,r,[bone,ivory,shade,bone,bone][j],5)
            if i == 0:
                rod((0,y,8),(s*25*k,y+3,2),3.4,2.4,bone)
    plate([(0,149,14*k),(-4*k,145,14*k),(-2.8*k,124,14*k),(0,117,14*k),
           (2.8*k,124,14*k),(4*k,145,14*k)],6,bone,ivory,2.3)
    rod((0,148,0),(0,168,11 if brute else 0),6*k,5*k,shade)
    for i in range(3):
        gem((0,151+5*i,3*i if brute else 0),(6*k,2.2,6*k),bone,6)
    if warrior:
        line([(-20,119,5),(-15,123,12),(3,134,18),(21,147,10),(25,150,0),
              (17,146,-12),(-12,123,-15),(-20,119,5)],3.2,hide,6)
        rod((7,137,17),(11,140,15),4,4,edge,6)
    if brute:
        for s in [-1,1]:
            skull((s*21,137,16),.54,False,s*.45)


def skirt():
    w = 25 if brute else 19
    gem((0,94,0),(w,10,11),shade)
    for s in (-1,1):
        rod((s*10,90,5),(s*w,102,1),6,3,bone)
    for y in (93,99):
        loft([(y-3,w+1,13.5,0,0),(y+2,w,13,0,0)],hide,12)
    plate([(-6,90,14),(6,90,14),(6,99,14),(-6,99,14)],4,hide,brass)
    if brute:
        for s in (-1,1):
            for i in range(6):
                x,y = s*(3+i*3.1),90+i*1.5
                link = [(x+2.6*cos(j*pi/3), y+1.65*sin(j*pi/3), 15-.15*i*i+(-1)**i*sin(j*pi/3)) for j in range(7)]
                line(link,.82,iron if i%2 else steel)
    mesh.pivot('Mantle','Pelvis',(0,92,0))
    n = 16
    for i in range(n):
        a = i*tau/n
        if brute and i not in [0,1,15,7,8,9]:
            continue
        drop = (32 if warrior else 68 if mage else 26) + (9 if i%2==0 else -2)
        if mage and min(i,n-i) <= 2:
            drop = [54,28,31][min(i,n-i)]
        c = ([teal,cloth,plum,cloth] if warrior else [violet,plum,'503353',plum])[i%4]
        if brute:
            c = hide if i%2 else pit
        def point(offset, h, swell=0):
            ang = a+offset*tau/n
            return ((w+2+.23*h+swell)*sin(ang),93-h,(14+.15*h+swell)*cos(ang)-.055*h)
        plate([point(-.57,0),point(.57,0),point(.64,drop*.64),point(.08,drop),
               point(-.57,drop*.72)],1,c,None,.8)
        if mage and i == 0:
            x,y,z = point(0,14,1.4)
            rune(x,y,z,5)
    if mage:
        plate([(16,96,15),(31,99,15),(35,78,15),(20,75,15)],10,leather,brass)
        line([(21,97,17),(25,77,17)],1,stitch)
        rune(27,87,17,4.6)


def leg(s,label):
    x = (19 if brute else 13)*s
    t = 1.83 if brute else 1
    mesh.pivot('Thigh'+label,'Pelvis',(x,90,0))
    rod((x,90,0),(x+s*3,51,2),5*t,3*t,bone,7)
    gem((x+s*3,52,2),(6*t,6*t,5*t),bone)
    if brute or warrior:
        plate([(x+s*u,y,z) for u,y,z in [(-2,95,11),(9,99,7),(16,74,9),(1,79,13)]],
              14,bone if brute else steel,ivory if brute else edge,2)
    x += s*3
    mesh.pivot('Shin'+label,'Thigh'+label,(x,49,2))
    rod((x,49,2),(x+s*2,9,0),4.5*t,2.6*t,bone)
    rod((x+s*4,45,0),(x+s*3,10,-1),1.7*t,1.5*t,shade,5)
    gem((x,48,6),(4*t,4.8*t,3.6*t),ivory if not warrior else edge,6)
    if not mage:
        for y in (16,36):
            rod((x+s,y,1),(x+s,y+4,1),6*t,6*t,hide,8)
        plate([(x+s*u*t,y,z*t) for u,y,z in [(-6,41,6),(0,45,9),(8,40,6),
              (5,14,6),(1,10,9),(-3,14,6)]],8,bone if brute else steel,shade if brute else edge,2)
        if warrior:
            rune(x+s,31,11.7,6)
    mesh.pivot('Foot'+label,'Shin'+label,(x+s*2,9,0))
    gem((x+s*2,6,1),(6*t,5,7*t),bone)
    for j in range(-2,3):
        a = (x+s*2+j*t*2,6,3)
        b = (x+s*4+j*t*2.8,3,14+t*3-abs(j)*1.6)
        rod(a,b,1.6*t,1.23*t,bone,5)
        rod(b,(b[0]+s,1.6,b[2]+4),1.65*t,.9 if brute else 1.23,ivory,5)


def hood():
    gem((0,174,4),(15.6,18,6),pit,10)
    # Pointed opening surrounds the skull, with a separate folded lip.
    def rim(z,w,h,off=0):
        return V([(x*w,174+y*h+off,z) for x,y in
                  [(0,1),(.65,.67),(.88,.26),(1,-.5),(.72,-.83),(0,-1),
                   (-.72,-.83),(-1,-.5),(-.88,.26),(-.65,.67)]])
    rings = [rim(-19,6,9),rim(-9,16,20,2),rim(6,18,23,1),rim(15,18,22),
             rim(16,15.7,19,-1),rim(8,15,18,-1)]
    for a,b,c in zip(rings,rings[1:],[plum,violet,plum,violet,pit]):
        band(b,a,c)
    band(rings[0],rim(-20,0,0),plum)
    band(rings[-1],rim(7,0,0),pit)
    for s in [-1,1]:
        line([(0,196,15),(s*11.6,189,15),(s*15.8,180,15),(s*18,163,15)],.82,teal)
    for y,w,c in [(151,23,plum),(155,20,violet),(159,18,plum)]:
        loft([(y-6,w-2,14,0,0),(y,w+1,17,0,0),(y+2,w,16,0,0)],c,10)
        plate([(-w,y+2,6),(0,y-10,18),(w,y+2,6),(0,y-4,18)],3,c)


def shoulder(s,x):
    if brute:
        gem((x,147,0),(19,17,18),shade)
        for dx,dy,dz in [(13,23,0),(25,11,-3),(-5,23,-6),(8,15,-20)]:
            a = V((x,151,0))
            step = V((dx*s,dy,dz))
            b = a+.64*step
            rod(a,b,8,3.3,bone)
            rod(b,a+step+[0,3,0],3.3,.1,ivory)
        skull((x+s*2,146,10),1.01,False,s*.8)
        return
    for y,w,c in [(137,13,iron),(141,15,steel)]:
        loft([(y,w,15,x,0),(y+2,w,15,x,0),(y+10,w*.75,11,x-s*2,0),
              (y+14,4,5,x-s*4,0)], [brass if mage else edge,c,steel],8)
    plate([(x+s*u,y,z) for u,y,z in [(-11,145,10),(-7,158,6),(3,155,10),
           (14,143,9),(1,140,15)]],6,steel,brass if mage else edge,3)
    if mage or s>0:
        rune(x,148,16,5)
    if mage:
        rod((x,149,0),(x+s*12,158,0),5,2.4,bone)
        rod((x+s*12,158,0),(x+s*15,166,0),2.5,.1,ivory)
        for i in [-1,0,1]:
            plate([(x-9,143,i*5),(x+11,143,i*5),(x+13*s,123+i*6,i*6)],3,plum)


def sword():
    grip = V((-43,86,17))
    axis = V((-.53,-.67,.52))
    side = V((-.78,.62,0))
    cross = np.cross(axis,side)
    rod(grip-axis*17,grip+axis*10,2.1,2.1,hide)
    gem(grip-axis*16,(3.5,3.5,3.5),brass)
    a = grip+axis*10
    for s in [-1,1]:
        rod(a,a+side*s*10+axis*1.4,3,1.7,brass)
    def ring(at,w,d):
        return V([a+axis*at+v*r for v,r in [(side,w),(cross,d),(-side,w),(-cross,d)]])
    sections = [ring(0,5,2),ring(11,5,2),ring(12,4,1.6),ring(49,3.6,1.6),ring(63,0,0)]
    for lo,hi in zip(sections,sections[1:]):
        for i in range(4):
            mesh.face([edge,steel,'e1f0f2',steel][i],lo[i-1],lo[i],hi[i],hi[i-1])


def shield():
    start = len(mesh.faces)
    contour = V([(0,37),(-22,26),(-25,4),(-20,-16),(0,-39),(20,-16),(25,4),(22,26)])
    def panel(k,z):
        return V([(x*k,y*k,z-abs(x)*.19) for x,y in contour])
    plate(panel(1,0),5,iron,edge,2)
    plate(panel(.84,2),1,leather,hide,2)
    for s in (-1,1):
        for y in (-15,16):
            gem((s*19,y,-1),(1.5,1.5,1.5),brass,5)
        rune(14*s,0,2.5,6)
    for y in (-19,19):
        rune(0,y,5.3,6)
    gem((0,0,5),(11,12,4),iron,8)
    gem((0,0,7),(9,10,5),edge,8)
    gem((0,0,11),(5,6,2),teal,6)
    rune(0,0,13,4)
    for i in range(start,len(mesh.faces)):
        j,c,*ps = mesh.faces[i]
        mesh.faces[i] = (j,c,*[(46+.8*x+.6*z,100+y,27-.6*x+.8*z) for x,y,z in ps])


def staff():
    line([(-52,6,24),(-50,57,24),(-54,80,24),(-52,141,24)],2.5,bone,7)
    rod((-52,1,24),(-52,13,24),1,4,brass)
    rod((-52.9,99,24),(-52.4,132,24),3.1,3.1,hide,7)
    rune(-52,95,27,6)
    for s in (-1,1):
        line([(-52,128,24),(-52+s*5,144,24),(-52-s*4,158,24),(-52-s*12,166,24)],2.45,bone,6)
        rod((-52-s*12,166,24),(-52-s*11,177,24),2.6,0,ivory)
    mesh.pivot('Wisp','HandL',(-52,175,24))
    for x,h in [(-7,19),(6,15),(-1,24)]:
        loft([(171,5,5,-52,22),(180,4,5,-52+x,22),(171+h*.8,2,2,-48+x,22),
              (171+h,.1,.1,-51+x,22)], [fire,soul,mint],5)
    skull((-52,175,25),.56,True)


def arm(s,label):
    x = s*(43 if brute else 26)
    elbow = V((s*(54 if brute else 36),117,0))
    hand = V((s*(57 if brute else 43),84 if brute else 86,17))
    if mage and s<0:
        hand = V((-52,112,24))
    if warrior and s>0:
        hand = V((43,99,20))
    # Keep the shoulder caps over the joint when the weapon swings overhead.
    mesh.active = mesh.names['Spine']
    shoulder(s,x)
    mesh.pivot('Arm'+label,'Spine',(x,147,0))
    t = 2.5 if brute else 1
    rod((x,147,0),elbow,4.6*t,3*t,bone,7)
    gem(elbow,(4.5*t,4.5*t,4*t),bone)
    if brute:
        rod((x+6*s,134,0),(x+8*s,128,0),12,11,hide,8)
    mesh.pivot('Forearm'+label,'Arm'+label,elbow)
    axis = hand-elbow
    rod(elbow,hand,3.6*t,2.6*t,bone)
    for a,b,c in [(.12,.22,hide),(.22,.72,bone if brute else iron),(.72,.85,hide)]:
        rod(elbow+a*axis,elbow+b*axis,5.4*t,5*t,c,7)
    center = elbow+axis*.48+[0,0,5*t]
    xx,y,z = center
    plate([(xx+s*u*t,y+v,z-v*.43) for u,v in [(-4,9),(3,15),(6,7),(4,-10),(-3,-12)]],
          5*t,bone if brute else steel,ivory if brute else edge,2)
    if brute or s<0 or mage:
        rune(xx,y,z+4,6 if not brute else 9)
    if brute:
        for q in (.25,.56):
            a = elbow+axis*q+[s*8,0,0]
            rod(a,a+[s*11,14,0],6,.1,bone)
            if s>0:
                rod(elbow+axis*q,elbow+axis*(q+.1),15,15,iron,10)
    mesh.pivot('Hand'+label,'Forearm'+label,hand)
    gem(hand,(5*t,5*t,4*t),shade,6)
    if brute or (mage and s>0):
        for i in range(4):
            a = hand + [(i-1.5)*3.1*t,-3,1]
            b = a + [(i-1.5)*.7*t,-6.6*t,2*t]
            rod(a,b,1.7*t,1.45*t,bone,5)
            tip = b+[-s*1.4*t,-2*t,3*t]
            rod(b,tip,1.52*t,1.16*t,bone,5)
            rod(tip,tip+[-s*1.8*t,1.6*t,1.2*t],1.23*t,.1,ivory,5)
        rod(hand,hand+[-7*s*t,-6*t,3*t],2*t,.7*t,bone)
    else:
        for i in range(4):
            a = hand + [-5,(i-1.5)*2.4,4]
            rod(a,a+[10,0,0],1.31,1.1,ivory,5)
        if mage:
            staff()
        elif s<0:
            sword()
        else:
            shield()


for kind in ['warrior','mage','abomination']:
    warrior, mage, brute = (kind == t for t in ('warrior','mage','abomination'))
    mesh = Skin()
    mesh.pivot('Pelvis',None,(0,92,0))
    skirt()
    mesh.pivot('Spine','Pelvis',(0,102,0))
    ribs()
    mesh.pivot('Skull','Spine',(0,158,0))
    if brute:
        skull((0,165,22),1.22,monster=True)
    else:
        skull((0,173,3))
    if mage:
        hood()
    for side,label in [(-1,'L'),(1,'R')]:
        leg(side,label)
        arm(side,label)
    mesh.export(kind)

