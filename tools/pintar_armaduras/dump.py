import bpy,sys,os,glob
import numpy as np
R=os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)),"..",".."))+"/"
S=os.path.dirname(os.path.abspath(__file__))+"/src/"; os.makedirs(S+("src" if S[-5:]!="/src/" else ""),exist_ok=True)
def dump(ob,sel=None,flip=False,name="",colors=False):
    me=ob.data; me.calc_loop_triangles()
    co=np.array([ob.matrix_world@v.co for v in me.vertices])
    lt=np.array([t.loops[:] for t in me.loop_triangles]); lv=np.array([l.vertex_index for l in me.loops])
    uv=np.array([u.uv[:] for u in me.uv_layers[0].data])
    tv=lv[lt]
    if sel is not None:
        k=sel[tv[:,0]]; lt=lt[k]; tv=tv[k]
    P=co[tv]; 
    c=None
    if colors:
        a=me.color_attributes[0]; ca=np.array([d.color[:3] for d in a.data]); c=ca[tv] if a.domain=="POINT" else ca[lt]
    if flip: P=P*np.array([-1,-1,1])
    lo=P.reshape(-1,3).min(0);hi=P.reshape(-1,3).max(0)
    P=(P-np.array([(lo[0]+hi[0])/2,(lo[1]+hi[1])/2,lo[2]]))/(hi[2]-lo[2])
    np.savez(S+name+".npz",P=P.astype("f4"),uv=uv[lt].astype("f4"),c=np.zeros(1) if c is None else c.astype("f4"))
    print("DUMP",name,P.shape,(hi-lo)/(hi[2]-lo[2]),flush=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=glob.glob(R+"tools/blender/source/armored_knight/*.fbx")[0])
o=[o for o in bpy.data.objects if o.type=="MESH"][0]
x=np.array([(o.matrix_world@v.co).x for v in o.data.vertices])
dump(o,x<0,False,"dragao"); dump(o,x>0,True,"ferro")
for n in "sombrio carmesim safira musgo violeta pelagem real noturno andarilho".split():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=R+f"docs/art/hero_creator/roupas/{n}/tripo_figura.glb")
    dump([o for o in bpy.data.objects if o.type=="MESH"][0],None,False,n,True)
