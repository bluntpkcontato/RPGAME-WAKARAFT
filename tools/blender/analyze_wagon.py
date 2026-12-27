import bpy, glob, os, bmesh
path=glob.glob(os.path.join(os.getcwd(),'docs','art','incoming_tripo','unknown','*.fbx'))[0]
bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
bpy.ops.import_scene.fbx(filepath=path)
obj=next(o for o in bpy.context.scene.objects if o.type=='MESH')
b=bmesh.new(); b.from_mesh(obj.data)
b.verts.ensure_lookup_table(); b.verts.index_update()
seen=set(); comps=[]
for v in b.verts:
    if v.index in seen: continue
    queue=[v]; seen.add(v.index); group=[]
    while queue:
        cur=queue.pop(); group.append(cur)
        for e in cur.link_edges:
            other=e.other_vert(cur)
            if other.index not in seen: seen.add(other.index); queue.append(other)
    if len(group)>=4:
        lo=[round(min(p.co[i] for p in group),3) for i in range(3)]
        hi=[round(max(p.co[i] for p in group),3) for i in range(3)]
        comps.append((len(group),lo,hi))
print('COMPONENTS',len(comps))
for c in sorted(comps,reverse=True)[:45]: print(c)
