from lib import *
from bake import dilate_fill
from scipy import ndimage
import json,struct,glob,shutil,sys
sys.path.insert(0,R+'tools/pintar_armaduras'); import elmo_aberto
D=R+"assets/characters/hero/outfits/"; os.makedirs(D+"tex",exist_ok=True)
BK=R+"../backups/armaduras-20261222/outfits/"
def tex(ns,size):
    im=np.zeros((size,size,3),"f4");m=np.zeros((size,size),bool)
    for n in ns:
        d=np.load(S+f"src/bk_{n}.npz"); c=d["col"].copy()
        if n=="real":   # safira: a folha da frente tem o aco acinzentado e a das costas azul; aproxima a frente
            h=hsv(c[None])[0]; w=(1-ss(.40,.56,h[:,2]))*ss(.10,.20,h[:,2])*(1-ss(.30,.45,np.where((h[:,0]<70)|(h[:,0]>330),h[:,1],0)))*.55
            l=c.mean(1,keepdims=True); c=c*(1-w[:,None])+l*np.array([.70,.88,1.34],"f4")*w[:,None]
        im[d["ys"],d["xs"]]=c; m[d["ys"],d["xs"]]=1
    return dilate_fill(im,m),m
def ss(a,b,x): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
def hsv(a): return cv2.cvtColor(a.astype("f4"),cv2.COLOR_RGB2HSV)
def rgb(a): return cv2.cvtColor(a.astype("f4"),cv2.COLOR_HSV2RGB)
def out(n,a): cv2.imwrite(D+"tex/"+n+".jpg",(np.clip(a,0,1)*255+.5).astype("u1")[:,:,::-1],[cv2.IMWRITE_JPEG_QUALITY,94])
dr,md=tex(["dragao"],2048); fe,mf=tex(["ferro"],2048)
near=ndimage.distance_transform_edt(~md)<ndimage.distance_transform_edt(~mf)
A=np.where(near[...,None],dr,fe); out("placas_vermelho_aco",A)
# vermelho -> verde-agua (so a placa; dourado, couro e malha ficam)
h=hsv(dr); hue=np.where(h[...,0]>180,h[...,0]-360,h[...,0]); w=(1-ss(14,22,hue))*ss(.24,.42,h[...,1])*ss(.06,.14,h[...,2])
t=h.copy(); t[...,0]=170+np.clip(hue,-12,18)*.5; t[...,1]=np.clip(h[...,1]*.80-.02,0,1); t[...,2]=np.clip(h[...,2]*.92+.02,0,1)
aq=dr*(1-w[...,None])+rgb(t)*w[...,None]
# aco -> azulado
h=hsv(fe); w=(1-ss(.18,.32,h[...,1]))*ss(.10,.22,h[...,2]); l=fe.mean(2,keepdims=True); bl=l*np.array([.80,.92,1.09],"f4")+np.array([0,.01,.03],"f4")
fb=fe*(1-w[...,None])+bl*w[...,None]
out("placas_agua_azulado",np.where(near[...,None],aq,fb))
# nove sets; uma manchinha lisa por set para a gola interna
G={"sombrio":"#231e22","carmesim":"#2a2020","safira":"#29262b","musgo":"#3c3a20","violeta":"#2b2138","pelagem":"#33231c","real":"#23253a","noturno":"#272024","andarilho":"#4a3426"}
N,m=tex(NINE,4096); N=np.clip(N,0,1)**.86*1.12
free=ndimage.distance_transform_cdt(np.pad(~m,1))[1:-1,1:-1]; spot={}
for n in NINE:
    y,x=np.unravel_index(np.argmax(free),free.shape); rr=free[y,x]; print(n,"gola",x,y,rr); r=min(20,rr-2)
    N[y-r:y+r+1,x-r:x+r+1]=[int(G[n][i:i+2],16)/255 for i in(1,3,5)]; spot[n]=((x+.5)/4096,(y+.5)/4096); free[max(0,y-50):y+50,max(0,x-50):x+50]=0
out("nove_sets",N)
def rd(p):
    b=open(p,"rb").read(); n=struct.unpack("<I",b[12:16])[0]; return json.loads(b[20:20+n]),bytearray(b[28+n:28+n+struct.unpack("<I",b[20+n:24+n])[0]])
def wr(p,j,b):
    s=json.dumps(j,separators=(",",":"),ensure_ascii=False).encode(); s+=b" "*(-len(s)%4); b=bytes(b)+b"\0"*(-len(b)%4)
    open(p,"wb").write(struct.pack("<III",0x46546C67,2,28+len(s)+len(b))+struct.pack("<II",len(s),0x4E4F534A)+s+struct.pack("<II",len(b),0x004E4942)+b)
def strip(j,b):   # tira a textura embutida (fica no fim do binario ou no meio: refaz os views)
    im={i["bufferView"] for i in j.pop("images",[])}; j.pop("textures",0); j.pop("samplers",0)
    for m in j["materials"]: m.get("pbrMetallicRoughness",{}).pop("baseColorTexture",0)
    nb=bytearray(); mp={}; nv=[]
    for i,v in enumerate(j["bufferViews"]):
        if i in im: continue
        o=v.get("byteOffset",0); d=b[o:o+v["byteLength"]]; nb+=b"\0"*(-len(nb)%4); v=dict(v,byteOffset=len(nb)); nb+=d; mp[i]=len(nv); nv.append(v)
    j["bufferViews"]=nv; j["buffers"][0]["byteLength"]=len(nb)
    for a in j["accessors"]: a["bufferView"]=mp[a["bufferView"]]
    return nb
for slot in("helm","top","bottom","gloves","feet"):
    for src,dst in(("dragao_espiritual","dragao_espiritual"),("dragao_espiritual","dragao"),("ferro","ferro"),("ferro","cavaleiro")):
        j,b=rd(BK+f"{slot}__{src}.glb"); b=strip(j,b)
        if src!=dst:
            j=json.loads(json.dumps(j).replace(src,dst).replace("Mat_ArmorSpirit","Mat_ArmorTex"))
        if slot=="helm": elmo_aberto.aplica(j,b,"dragao" if "dragao" in dst else "ferro")   # rosto a mostra
        wr(D+f"{slot}__{dst}.glb",j,b)
CT={5121:("u1",255),5123:("<u2",65535),5126:("<f4",1)}; NC={"VEC2":2,"VEC3":3,"VEC4":4}
def dados(j,b,p,k):
    a=j["accessors"][p["attributes"][k]]; v=j["bufferViews"][a["bufferView"]]; dt,mx=CT[a["componentType"]]
    assert "byteStride" not in v or v["byteStride"]==np.dtype(dt).itemsize*NC[a["type"]]
    return np.frombuffer(b,dt,a["count"]*NC[a["type"]],v.get("byteOffset",0)+a.get("byteOffset",0)).reshape(-1,NC[a["type"]]),mx
def juntas(j): return [j["nodes"][q]["name"] for q in j["skins"][0]["joints"]]
from scipy.spatial import cKDTree
pz=np.load(S+'src/pescoco.npz'); PP,PN=pz['p'],pz['n']; KD=cKDTree(PP)
# gola interna (gorjal): a malha vem do modelo antigo, o encaixe novo nao tem gola e a pele aparecia
for n in NINE:
    j0,b0=rd(BK+f"top__{n}.glb"); j,b=rd(D+f"top__{n}.glb"); assert juntas(j0)==juntas(j)
    pr=j["meshes"][0]["primitives"]
    if len(pr)==1:
        g=json.load(open(R+f"docs/art/hero_creator/roupas/{n}/set.json",encoding="utf8"))["gorjal"]; s=np.array([int(g[i:i+2],16)/255 for i in(1,3,5)]); lin=np.where(s<=.04045,s/12.92,((s+.055)/1.055)**2.4)
        p=next(p for me in j0["meshes"] for p in me["primitives"] if "COLOR_0" in p["attributes"])
        c,mx=dados(j0,b0,p,"COLOR_0"); ok=np.abs(c[:,:3]/mx-lin).max(1)<.0006
        a=j0["accessors"][p["indices"]]; v=j0["bufferViews"][a["bufferView"]]
        t=np.frombuffer(b0,{5123:"<u2",5125:"<u4"}[a["componentType"]],a["count"],v.get("byteOffset",0)+a.get("byteOffset",0)).reshape(-1,3); t=t[ok[t].all(1)]
        ids,inv=np.unique(t,return_inverse=True); at={}
        def add(x,ct,ty,alvo,**kw):
            b.extend(b"\0"*(-len(b)%4)); j["bufferViews"].append({"buffer":0,"byteOffset":len(b),"byteLength":x.nbytes,"target":alvo}); b.extend(x.tobytes())
            j["accessors"].append(dict(bufferView=len(j["bufferViews"])-1,componentType=ct,count=len(x),type=ty,**kw)); return len(j["accessors"])-1
        for k,ty in(("POSITION","VEC3"),("NORMAL","VEC3"),("TEXCOORD_0","VEC2"),("JOINTS_0","VEC4"),("WEIGHTS_0","VEC4")):
            x=dados(j0,b0,p,k)[0][ids].copy(); a=j0["accessors"][p["attributes"][k]]
            if k=="TEXCOORD_0": x[:]=spot[n]
            kw={"min":x.min(0).tolist(),"max":x.max(0).tolist()} if k=="POSITION" else {}
            if a.get("normalized"): kw["normalized"]=True
            at[k]=add(x,a["componentType"],ty,34962,**kw)
        pr.append({"attributes":at,"indices":add(inv.reshape(-1).astype("<u4"),5125,"SCALAR",34963),"material":pr[0].get("material",0)})
        j["buffers"][0]["byteLength"]=len(b); print(n,"gola",len(t),"faces")
    else: dados(j,b,pr[1],"TEXCOORD_0")[0][:]=spot[n]
    # ponta de mao que sobrou na altura do cinto: apaga (triangulo sem area)
    P,_=dados(j,b,pr[0],"POSITION"); a=j["accessors"][pr[0]["indices"]]; v=j["bufferViews"][a["bufferView"]]
    T=np.frombuffer(b,{5123:"<u2",5125:"<u4"}[a["componentType"]],a["count"],v.get("byteOffset",0)+a.get("byteOffset",0)).reshape(-1,3)
    bad=((np.abs(P[T][:,:,0])>.315)&(P[T][:,:,1]<1.0)).any(1); T[bad]=T[bad][:,:1]; print(n,"pontas",int(bad.sum()))
    # pele do pescoco nao fura a gola: empurra para fora quem ficou por dentro
    for q,marg in((0,.042),(1,.020)):
        P,_=dados(j,b,pr[q],"POSITION"); sel=np.where((P[:,1]>1.36)&(np.abs(P[:,0])<.14))[0]
        _,ix=KD.query(P[sel],k=6); nn=PN[ix].mean(1); nn[:,1]=0; nn/=np.maximum(np.linalg.norm(nn,axis=1,keepdims=True),1e-6)
        dist=((P[sel]-PP[ix].mean(1))*nn).sum(1); P[sel]+=nn*np.clip(marg-dist,0,.09)[:,None]
        a=j["accessors"][pr[q]["attributes"]["POSITION"]]; a["min"]=P.min(0).tolist(); a["max"]=P.max(0).tolist()
    wr(D+f"top__{n}.glb",j,b)

# laminas: lateral do tronco presa ao braco esticava ate o quadril no pulo. Volta para o tronco; o que sobrar ligando os dois sai
VOLTAS=5
def solta_braco(p_):
    j,b=rd(p_); N=juntas(j); braco=np.array([("arm" in n or "hand" in n) for n in N]); tronco=np.array([n in("hips","spine","chest") or "leg" in n for n in N])
    p=j["meshes"][0]["primitives"][0]; P,_=dados(j,b,p,"POSITION"); W_,wm=dados(j,b,p,"WEIGHTS_0"); J_,_=dados(j,b,p,"JOINTS_0")
    a=j["accessors"][p["indices"]]; v=j["bufferViews"][a["bufferView"]]
    T=np.frombuffer(b,{5123:"<u2",5125:"<u4"}[a["componentType"]],a["count"],v.get("byteOffset",0)+a.get("byteOffset",0)).reshape(-1,3)
    A=lambda:(W_*braco[J_]).sum(1)/wm; B=lambda:(W_*tronco[J_]).sum(1)/wm
    baixo=P[:,1]<1.20; ruim=np.where(baixo&(np.abs(P[:,0])<np.where(P[:,1]<1.13,.245,.225))&(A()>.2))[0]; bom=np.where((A()<.05)&(B()>.9))[0]
    if len(ruim): _,ix=cKDTree(P[bom]).query(P[ruim]); W_[ruim]=W_[bom[ix]]; J_[ruim]=J_[bom[ix]]
    x=A()[T]; y=B()[T]; corta=(x.max(1)>.5)&(y.max(1)>.5)&(P[T][:,:,1].mean(1)<1.13)&(np.abs(P[T][:,:,0].mean(1))>.21)
    # farpa: triangulo comprido e fino solto na manga
    E3=np.linalg.norm(P[T]-P[T][:,[1,2,0]],axis=2).max(1); ar=np.linalg.norm(np.cross(P[T][:,1]-P[T][:,0],P[T][:,2]-P[T][:,0]),axis=1)
    corta|=(E3>.06)&(ar/np.maximum(E3,1e-6)<.012)&(np.abs(P[T][:,:,0]).max(1)>.30)&(P[T][:,:,1].mean(1)<1.27)
    T[corta]=T[corta][:,:1]
    # passagem braco/tronco gradual: media dos pesos com os vizinhos na faixa da axila (cada volta espalha o esticao)
    _,wid=np.unique(np.round(P,3),axis=0,return_inverse=True); wid=wid.reshape(-1); m=wid.max()+1
    D_=np.zeros((m,len(N)),"f4"); c_=np.zeros(m,"f4"); np.add.at(c_,wid,1)
    for k in range(W_.shape[1]): np.add.at(D_,(wid,J_[:,k]),W_[:,k]/wm)
    D_/=c_[:,None]; Q=np.zeros((m,3),"f4"); Q[wid]=P
    t=wid[T]; e=np.unique(np.sort(np.vstack([t[:,[0,1]],t[:,[1,2]],t[:,[2,0]]]),1),axis=0); e=e[e[:,0]!=e[:,1]]
    faixa=((np.abs(Q[:,0])>.10)&(np.abs(Q[:,0])<.29)&(Q[:,1]>.98)&(Q[:,1]<1.34))[:,None]
    for _ in range(VOLTAS):
        g=np.zeros_like(D_); c_=np.zeros((m,1),"f4")
        for a_,b_ in((0,1),(1,0)): np.add.at(g,e[:,a_],D_[e[:,b_]]); np.add.at(c_,e[:,a_],1)
        D_=np.where(faixa,D_*.4+g/np.maximum(c_,1)*.6,D_)
    # barra do peitoral presa a coxa levantava como uma aba preta na corrida: segue o quadril
    pernas=[q for q,n in enumerate(N) if "leg" in n or "foot" in n or "toe" in n]; D_[:,N.index("hips")]+=D_[:,pernas].sum(1); D_[:,pernas]=0
    # manga que passa do cotovelo segue o antebraco (presa so ao braco ficava espetada para tras ao dobrar)
    ai=j["accessors"][j["skins"][0]["inverseBindMatrices"]]; vi=j["bufferViews"][ai["bufferView"]]
    IB=np.frombuffer(bytes(b),"<f4",ai["count"]*16,vi.get("byteOffset",0)+ai.get("byteOffset",0)).reshape(-1,4,4).transpose(0,2,1)
    org=np.linalg.inv(IB)[:,:3,3]
    for lado in(".l",".r"):
        iu,il,ih=(next(q for q,n in enumerate(N) if n.startswith(z) and n.endswith(lado)) for z in("upperarm","lowerarm","hand"))
        eixo=org[ih]-org[il]; eixo=eixo/np.linalg.norm(eixo); u=np.clip(((Q-org[il])@eixo+.045)/.07,0,1); u=u*u*(3-2*u)
        soma=D_[:,iu]+D_[:,il]; D_[:,iu]=soma*(1-u); D_[:,il]=soma*u
        # a manga do modelo fica ate 20 cm atras do osso: aperta o raio perto do cotovelo, sem mexer na ombreira
        e2=org[il]-org[iu]; L_=np.linalg.norm(e2); e2=e2/L_; t1=np.clip((Q-org[iu])@e2,0,L_)[:,None]; t2=np.clip((Q-org[il])@eixo,0,None)[:,None]
        c1=org[iu]+t1*e2; c2_=org[il]+t2*eixo; r1=np.linalg.norm(Q-c1,axis=1); r2=np.linalg.norm(Q-c2_,axis=1)
        c_o=np.where((r1<r2)[:,None],c1,c2_); r=np.minimum(r1,r2); novo=np.where(r>.105,.105+(r-.105)*.45,r)
        f_=np.clip((1.24-Q[:,1])/.08,0,1)*np.clip((soma-.5)/.3,0,1)
        Q=(Q+(c_o+(Q-c_o)*(novo/np.maximum(r,1e-5))[:,None]-Q)*f_[:,None]).astype("f4")
    # pontas laterais da barra, soltas atras do corpo, encostam no tronco
    tr=np.clip((D_[:,tronco].sum(1)-.4)/.3,0,1)*np.clip((np.abs(Q[:,0])-.12)/.05,0,1)*np.clip((1.22-Q[:,1])/.06,0,1)
    Q[:,2]+=(np.maximum(Q[:,2],-.14+(Q[:,2]+.14)*.2)-Q[:,2])*tr
    P[:]=Q[wid]
    o=np.argsort(-D_,1)[:,:4]; w4=np.take_along_axis(D_,o,1); w4/=w4.sum(1,keepdims=True); J_[:]=o[wid]; W_[:]=(w4[wid]*wm) if wm==1 else np.round(w4[wid]*wm)
    print(os.path.basename(p_),"soltos",len(ruim),"cortados",int(corta.sum())); wr(p_,j,b)
for n in ["ferro","cavaleiro","dragao","dragao_espiritual"]+list(NINE): solta_braco(D+f"top__{n}.glb")


# boca da manopla larga demais mostrava o avesso preto no cotovelo: fecha em volta do braco
def fecha_manopla(p_):
    j,b=rd(p_); N=juntas(j); p=j["meshes"][0]["primitives"][0]; P,_=dados(j,b,p,"POSITION")
    ai=j["accessors"][j["skins"][0]["inverseBindMatrices"]]; vi=j["bufferViews"][ai["bufferView"]]
    IB=np.frombuffer(bytes(b),"<f4",ai["count"]*16,vi.get("byteOffset",0)+ai.get("byteOffset",0)).reshape(-1,4,4).transpose(0,2,1); org=np.linalg.inv(IB)[:,:3,3]
    for lado,sg in((".l",1),(".r",-1)):
        iu,il,ih=(next(q for q,n in enumerate(N) if n.startswith(z) and n.endswith(lado)) for z in("upperarm","lowerarm","hand"))
        L=np.linalg.norm(org[ih]-org[il]); e=(org[ih]-org[il])/L; t=(P-org[il])@e; c=org[il]+t[:,None]*e; r=np.linalg.norm(P-c,axis=1)
        f=np.clip((.17-t)/.12,0,1)*(np.sign(P[:,0])==sg); novo=np.where(r>.075,.075+(r-.075)*.35,r)
        P+=((P-c)*(novo/np.maximum(r,1e-5)-1)[:,None]*f[:,None]).astype("f4")
    a=j["accessors"][p["attributes"]["POSITION"]]; a["min"]=P.min(0).tolist(); a["max"]=P.max(0).tolist(); wr(p_,j,b)
for n in NINE: fecha_manopla(D+f"gloves__{n}.glb")


# calca: perna colada no corpo (estava inflada), barra dentro do cano da bota, cinto por cima da barra do peitoral
CORPO=elmo_aberto._corpo()
def junto_da_pele(P,sel,m,k):
    """distancia ate a pele: ate m fica igual, o que passa e multiplicado por k"""
    out=P.copy(); i=np.where(sel)[0]
    for sg in(1,-1):
        q=CORPO[(CORPO[:,0]*sg>.015)&(CORPO[:,1]<1.0)&(np.abs(CORPO[:,0])<.42)]; t=i[P[i,0]*sg>0]
        if not len(t): continue
        d,ix=cKDTree(q).query(P[t],k=8); w=1/np.maximum(d,1e-3)**2; c=(q[ix]*w[...,None]).sum(1)/w.sum(1)[:,None]
        v=P[t]-c; v[:,1]=0; r=np.linalg.norm(v,axis=1); novo=np.where(r>m[t],m[t]+(r-m[t])*k[t],r); out[t]=P[t]+v*(novo/np.maximum(r,1e-5)-1)[:,None]
    return out
def grava(p_,j,b,P,novo):
    P[:]=novo; a=j["accessors"][j["meshes"][0]["primitives"][0]["attributes"]["POSITION"]]; a["min"]=P.min(0).tolist(); a["max"]=P.max(0).tolist(); wr(p_,j,b)
def ajusta_calca(n):
    f=D+f"feet__{n}.glb"; j,b=rd(f); P,_=dados(j,b,j["meshes"][0]["primitives"][0],"POSITION"); topo=P[:,1].max()
    # boca da bota: um anel folgado em volta da canela
    Q=P.astype("f8").copy(); u=ss(topo-.07,topo-.01,Q[:,1])
    for sg in(1,-1):
        s=Q[:,0]*sg>0; pe=CORPO[(CORPO[:,0]*sg>0)&(np.abs(CORPO[:,1]-topo)<.025)&(np.abs(CORPO[:,0])<.42)]; c=(pe.min(0)+pe.max(0))/2; rx,_y,rz=(pe.max(0)-pe.min(0))/2+.021
        e=np.hypot((Q[:,0]-c[0])/rx,(Q[:,2]-c[2])/rz); g=np.where(s,1+(1/np.maximum(e,1e-3)-1)*u,1); g=np.clip(g,.5,2)
        Q[:,0]=np.where(s,c[0]+(Q[:,0]-c[0])*g,Q[:,0]); Q[:,2]=np.where(s,c[2]+(Q[:,2]-c[2])*g,Q[:,2])
    grava(f,j,b,P,Q)
    f=D+f"bottom__{n}.glb"; j,b=rd(f); P,_=dados(j,b,j["meshes"][0]["primitives"][0],"POSITION"); Q=P.astype("f8").copy(); y=Q[:,1]
    N=juntas(j); W_,wm=dados(j,b,j["meshes"][0]["primitives"][0],"WEIGHTS_0"); J_,_=dados(j,b,j["meshes"][0]["primitives"][0],"JOINTS_0")
    # tabardo (preso ao quadril e as duas coxas) nao encosta na perna
    lado=np.array([1 if n_.endswith(".l") else -1 if n_.endswith(".r") else 0 for n_ in N]); quad=np.array([n_=="hips" for n_ in N])
    pano=(np.abs(Q[:,0])<.075)&((W_*quad[J_]).sum(1)/wm>.3)&(y<.85)
    h=1-ss(topo-.01,topo+.10,y)                      # 1 na barra
    coxa=ss(.45,.60,y)
    m=(.024+.010*coxa)*(1-h)+.012*h; k=(.45+.20*coxa)*(1-h)+.10*h
    Q=junto_da_pele(Q,(y<.88)&~pano,m,k)
    alto=ss(y.max()-.075,y.max()-.045,y); c=np.array([0,0,Q[alto>.5][:,2].mean()]); v=Q-c; v[:,1]=0; r=np.linalg.norm(v,axis=1); Q+=v/np.maximum(r,1e-4)[:,None]*(.010*alto)[:,None]
    print(n,"calca: bota ate",round(float(topo),3),"barra",round(float(y.min()),3)); grava(f,j,b,P,Q)
for n in NINE: ajusta_calca(n)
