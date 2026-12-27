"""Bichinhos (pets e montarias) a partir da folha do Tripo sem textura.

    blender -b --factory-startup -P tools/blender/creature_prep.py -- umbralisk

Lê docs/art/creatures/<nome>.npz (malha crua separada), tira o disco da base, vira o bicho
para -Y, põe em metros (tamanho de montaria), reduz a malha e grava <nome>_limpo.npz.
"""
import bpy, bmesh, math, sys, pathlib
import numpy as np

ROOT = pathlib.Path(__file__).resolve().parents[2]
DIR = ROOT / "docs/art/creatures"
# disc: altura do topo do disco (unidades do arquivo); front/back: meio das patas em (x, y)
SPEC = {
    "umbralisk": dict(disc=.0086, front=(-.1945, -.040), back=(-.0825, .024), height=2.15, tris=9000),
    "vulpixor": dict(disc=.0112, front=(-.4585, -.057), back=(-.382, .010), height=2.2, tris=10000),
    "aeralon": dict(disc=0., front=(-.105, -.050), back=(-.125, -.005), height=2.5, tris=10000),
    "terragorn": dict(disc=.002, front=(.160, -.030), back=(.134, .035), height=2.3, tris=9000),
    "aquorim": dict(disc=.002, front=(.355, -.035), back=(.400, .015), height=1.75, tris=9000),
    "lumira": dict(disc=.0088, front=(-.460, -.0425), back=(-.393, .013), height=2.5, tris=9000),
    "floragon": dict(disc=.0080, front=(.188, -.018), back=(.1155, .0285), height=2.7, tris=10000),
    "voltzir": dict(disc=.0072, front=(.3765, -.016), back=(.443, .051), height=2.1, tris=9000),
}


def mirror_axis(v, a, mid, z0):
    """Afina giro e centro: o plano que melhor espelha tronco e patas (sem orelha, chifre e cauda)."""
    from mathutils.kdtree import KDTree
    H = v[:, 2].max() - z0
    q = v[(v[:, 2] > z0 + .06 * H)][::60].copy()
    best = None
    for span, step, off in ((.35, .07, .012), (.06, .015, .004), (.012, .004, .0012)):
        base = best or (0, a, 0.)
        tests = [(base[1] + i * step, base[2] + j * off) for i in range(-5, 6) for j in range(-4, 5)]
        for ang, dx in tests:
            c, s = math.cos(ang), math.sin(ang)
            x = (q[:, 0] - mid[0]) * c - (q[:, 1] - mid[1]) * s - dx
            y = (q[:, 0] - mid[0]) * s + (q[:, 1] - mid[1]) * c
            r = np.c_[x, y, q[:, 2]]
            kd = KDTree(len(r))
            for i, p in enumerate(r):
                kd.insert(p, i)
            kd.balance()
            d = np.sort([kd.find((-p[0], p[1], p[2]))[2] for p in r[::4]])
            err = d[:int(len(d) * .75)].mean()               # o quarto pior é o que não tem par
            if best is None or err < best[0]:
                best = (err, ang, dx)
    err, ang, dx = best
    print("## eixo: girou %.1f graus, andou %.4f, erro %.4f" % (math.degrees(ang - a), dx, err))
    c, s = math.cos(ang), math.sin(ang)
    return ang, (mid[0] + dx * c, mid[1] - dx * s)


def main(name):
    s = SPEC[name]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    d = np.load(DIR / f"{name}.npz")
    v = d["v"].astype(np.float64)
    z0 = v[:, 2].min() + s["disc"]
    f, b = np.array(s["front"]), np.array(s["back"])
    way = (f - b) / np.linalg.norm(f - b)
    a = -math.pi / 2 - math.atan2(way[1], way[0])          # frente -> -Y
    R = np.array([[math.cos(a), -math.sin(a)], [math.sin(a), math.cos(a)]])
    if name != "umbralisk":                                # o já pronto fica como está
        a, m = mirror_axis(v, a, (f + b) / 2, z0)
        f = b = np.array(m)
        R = np.array([[math.cos(a), -math.sin(a)], [math.sin(a), math.cos(a)]])
    k = s["height"] / (v[:, 2].max() - z0)
    v[:, :2] = (v[:, :2] - (f + b) / 2) @ R.T
    v[:, 2] -= z0
    v *= k
    me = bpy.data.meshes.new(name)
    me.from_pydata(v.tolist(), [], d["t"].tolist())
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-6, plane_co=(0, 0, 0), plane_no=(0, 0, 1), clear_inner=True)
    edge = [e for e in bm.edges if e.is_boundary]
    fill = bmesh.ops.holes_fill(bm, edges=edge, sides=0)["faces"]
    bmesh.ops.triangulate(bm, faces=fill)
    # restos soltos da borda do disco
    bm.verts.ensure_lookup_table()
    seen, isles = set(), []
    for vt in bm.verts:
        if vt.index in seen:
            continue
        stack, mem = [vt], []
        seen.add(vt.index)
        while stack:
            q = stack.pop()
            mem.append(q)
            for e in q.link_edges:
                o = e.other_vert(q)
                if o.index not in seen:
                    seen.add(o.index)
                    stack.append(o)
        isles.append(mem)
    isles.sort(key=len, reverse=True)
    print("## ilhas", [len(i) for i in isles[:8]])
    bmesh.ops.delete(bm, geom=[q for i in isles[1:] for q in i], context="VERTS")
    # degraus do voxel nas quinas
    for _ in range(3):
        bmesh.ops.smooth_vert(bm, verts=[q for q in bm.verts if q.co.z > .01], factor=.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.to_mesh(me)
    bm.free()
    mod = ob.modifiers.new("d", "DECIMATE")
    mod.ratio = s["tris"] / len(me.polygons)
    bpy.ops.object.modifier_apply(modifier="d")
    me = ob.data
    out_v = np.array([q.co for q in me.vertices], np.float32)
    out_t = np.array([p.vertices for p in me.polygons], np.int32)
    np.savez_compressed(DIR / f"{name}_limpo.npz", v=out_v, t=out_t, rot=a, scale=k, mid=(f + b) / 2, z0=z0)
    print("## OK", name, len(out_v), len(out_t), out_v.min(0).round(2), out_v.max(0).round(2))


main(sys.argv[sys.argv.index("--") + 1])
