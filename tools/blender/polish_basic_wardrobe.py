"""Generate a separate polished wardrobe for the existing hero rig.
Run: blender -b --python tools/blender/polish_basic_wardrobe.py
Keeps the original hero GLB, save IDs, skinning and blend-shape names intact.
"""
from pathlib import Path
import bpy
import bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = Path(__file__).resolve().parents[2]
HERO = ROOT / "assets/characters/hero"
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(HERO/"SK_Hero_Modular.glb"))
body = bpy.data.objects["Body"]
rig = next(o for o in bpy.data.objects if o.type=="ARMATURE")
DEFAULT={"body_masculine":1.0,"body_muscular":0.3,"shoulders_wide":0.8}
PARTS=["top__camisa","top__colete","top__tunica","bottom__bermuda","bottom__calca"]

def evaluated_points(obj):
    keys=obj.data.shape_keys.key_blocks
    base=keys[0]
    return [v.co+sum(((keys[k].data[i].co-v.co)*w for k,w in DEFAULT.items() if k in keys),Vector())
            for i,v in enumerate(base.data)]

body_coords=evaluated_points(body)
bvh=BVHTree.FromPolygons(body_coords,[tuple(p.vertices) for p in body.data.polygons],all_triangles=True)

def bounded(p,n,min_offset):
    hit,nor,i,d=bvh.find_nearest(p)
    if hit is None:return Vector()
    gap=(p-hit).dot(nor)
    # Limit to local smooth corrections; do not jump across armpits or limbs.
    if gap>=min_offset:return Vector()
    return nor*min(.04,min_offset-gap)

def trim_material(name,original):
    m=bpy.data.materials.get(name)
    if not m:
        m=original.copy();m.name=name
    return m

def polish(ob):
    mesh=ob.data
    base_material=mesh.materials[0]
    trim=trim_material("Mat_ClothTrim" if ob.name.startswith("top") else "Mat_PantsTrim",base_material)
    mesh.materials.append(trim)
    bm=bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.00002)
    bm.normal_update()
    layers={l.name:l for l in bm.verts.layers.shape.values()}
    deform=bm.verts.layers.deform.active
    base_layer=layers.get("Basis")
    def translate(v,d):
        v.co+=d
        for layer in layers.values():v[layer]=v[layer]+d
    def default_at(v):
        return v.co+sum(((v[layers[k]]-v[base_layer])*w for k,w in DEFAULT.items() if k in layers),Vector()) if base_layer else v.co
    boundary={v for v in bm.verts if v.is_boundary}
    # Relax the garment surface; retain the broad silhouette, remove tiny
    # irregularities inherited from the sculpted skin under the cloth.
    def relax(iterations, interior, rim):
        for _ in range(iterations):
            moves={}
            for v in bm.verts:
                neighbors=[e.other_vert(v) for e in v.link_edges]
                if v in boundary:
                    neighbors=[e.other_vert(v) for e in v.link_edges if e.is_boundary]
                if neighbors:
                    avg=sum((n.co for n in neighbors),Vector())/len(neighbors)
                    moves[v]=(avg-v.co)*(rim if v in boundary else interior)
            for v,d in moves.items():translate(v,d)
        bm.normal_update()
    relax(24,.25,.45)
    # Smooth the fitting displacement itself over the garment, rather than
    # copying each tiny bump or scan crease from the naked body.
    gap=.015 if ob.name.startswith("top") else .010
    corrections={v:bounded(default_at(v),v.normal,gap) for v in bm.verts}
    for _ in range(9):
        next_step={}
        for v,d in corrections.items():
            ns=[e.other_vert(v) for e in v.link_edges]
            avg=sum((corrections[n] for n in ns),Vector())/len(ns) if ns else d
            next_step[v]=d.lerp(avg,.65)
        corrections=next_step
    for v,d in corrections.items():
        translate(v,d+v.normal*(.009 if ob.name.startswith("top") else .006))
    relax(20,.24,.40)
    # Relax each target's deformation as well as the neutral geometry.
    # Otherwise sharp morph deltas reintroduce the original scan creases.
    if base_layer:
        for name,layer in layers.items():
            if name=="Basis":continue
            delta={v:v[layer]-v[base_layer] for v in bm.verts}
            for _ in range(22):
                smoothed={}
                for v,d in delta.items():
                    ns=[e.other_vert(v) for e in v.link_edges]
                    average=sum((delta[n] for n in ns),Vector())/len(ns) if ns else d
                    smoothed[v]=d.lerp(average,.58)
                delta=smoothed
            for v,d in delta.items():v[layer]=v[base_layer]+d
    # Sculpted double-fold seam: a rounded ring around the original collar,
    # cuffs, waist and hems. Each new vertex inherits all original skin/morphs.
    old_edges=[e for e in bm.edges if e.is_boundary]
    outward={}
    for v in boundary:
        fs=list(v.link_faces)
        if not fs:continue
        inward=sum((f.calc_center_median()-v.co for f in fs),Vector())/len(fs)
        inward-=v.normal*inward.dot(v.normal)
        if inward.length<.00001:continue
        ns=[e.other_vert(v) for e in v.link_edges if e.is_boundary]
        if len(ns)==2:
            tangent=(ns[1].co-ns[0].co).normalized()
            side=tangent.cross(v.normal).normalized()
            if side.dot(inward)>0:side=-side
            outward[v]=side
        else:
            outward[v]=-inward.normalized()
    for _ in range(5):
        smooth={}
        for v,d in outward.items():
            ns=[e.other_vert(v) for e in v.link_edges if e.is_boundary and e.other_vert(v) in outward]
            smooth[v]=(d+sum((outward[n] for n in ns),Vector())).normalized()
        outward=smooth
    strips=[{} for _ in range(3)]
    for v,side in outward.items():
        n=v.normal.normalized()
        # gentle roll over the cut edge, not a wide band that hides skin
        for i,(edge_dist,height) in enumerate(((.002,.0025),(.004,.002),(.004,-.002))):
            offset=side*edge_dist+n*height
            nv=bm.verts.new(v.co+offset)
            if deform is not None:
                for g,w in v[deform].items():nv[deform][g]=w
            for layer in layers.values():nv[layer]=v[layer]+offset
            strips[i][v]=nv
    for e in old_edges:
        a,b=e.verts
        if a not in outward or b not in outward:continue
        # Adjacent face winding dictates the reversed shared edge.
        loop=next((l for l in e.link_loops if l.vert==a),None)
        if loop is not None:a,b=b,a
        last_a,last_b=a,b
        for strip in strips:
            na,nb=strip[a],strip[b]
            f=bm.faces.new((last_a,last_b,nb,na))
            f.material_index=1;f.smooth=True
            last_a,last_b=na,nb
    for f in bm.faces:f.smooth=True
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    # Imported glTF split normals describe the old irregular surface. Remove
    # them so Blender calculates smooth normals from the fitted geometry.
    if mesh.has_custom_normals:
        bpy.context.view_layer.objects.active=ob
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    # Cloth does not need facial expressions or unused micro morphs.
    # Preserve all meaningful body/neck deformation, reducing import/RAM.
    keys=mesh.shape_keys.key_blocks
    start=keys[0]
    essential={"body_masculine","body_feminine","body_muscular","body_thin","body_heavy","shoulders_wide"}
    for k in reversed(list(keys)[1:]):
        if k.name not in essential and max((v.co-start.data[i].co).length for i,v in enumerate(k.data))<.001:
            ob.shape_key_remove(k)
    ob.name += "_polished"
    print("POLISHED",ob.name,len(mesh.vertices),len(mesh.polygons))

objects=[]
for name in PARTS:
    ob=bpy.data.objects[name]
    polish(ob)
    objects.append(ob)
bpy.ops.object.select_all(action="DESELECT")
for ob in objects:ob.select_set(True)
rig.select_set(True)
bpy.context.view_layer.objects.active=rig
bpy.ops.export_scene.gltf(filepath=str(HERO/"polished_wardrobe.glb"),use_selection=True,export_animations=False,export_skins=True,export_morph=True)
