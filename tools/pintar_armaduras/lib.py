import numpy as np, cv2, os
from numba import njit
from PIL import Image
S=os.path.dirname(os.path.abspath(__file__))+"/"; os.makedirs(S+("src" if S[-5:]!="/src/" else ""),exist_ok=True)
R=os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)),"..",".."))+"/"
W,H,K,PAD=900,1060,1000,30
NINE="sombrio carmesim safira musgo violeta pelagem real noturno andarilho".split()
@njit(cache=True)
def rast(P2,Z,A,w,h):
    """P2 (n,3,2) px; Z (n,3) menor=perto; A (n,3,c) -> imagem, z, tri"""
    c=A.shape[2]; im=np.zeros((h,w,c),np.float32); zb=np.full((h,w),1e9,np.float32); ti=np.full((h,w),-1,np.int32)
    for t in range(P2.shape[0]):
        x0,y0=P2[t,0];x1,y1=P2[t,1];x2,y2=P2[t,2]
        d=(x1-x0)*(y2-y0)-(x2-x0)*(y1-y0)
        if abs(d)<1e-9: continue
        for y in range(max(0,int(np.floor(min(y0,y1,y2)-.5))),min(h,int(np.ceil(max(y0,y1,y2)+.5)))):
            for x in range(max(0,int(np.floor(min(x0,x1,x2)-.5))),min(w,int(np.ceil(max(x0,x1,x2)+.5)))):
                px=x+.5;py=y+.5
                b=((px-x0)*(y2-y0)-(x2-x0)*(py-y0))/d
                g=((x1-x0)*(py-y0)-(px-x0)*(y1-y0))/d
                a=1-b-g
                if a<-1e-4 or b<-1e-4 or g<-1e-4: continue
                z=a*Z[t,0]+b*Z[t,1]+g*Z[t,2]
                if z<zb[y,x]:
                    zb[y,x]=z;ti[y,x]=t
                    for k in range(c): im[y,x,k]=a*A[t,0,k]+b*A[t,1,k]+g*A[t,2,k]
    return im,zb,ti
def proj(P,side):
    s=1 if side=="f" else -1
    return np.stack([W/2+s*P[...,0]*K,PAD+(1-P[...,2])*K],-1).astype(np.float64)
def depth(P,side): return (P[...,1] if side=="f" else -P[...,1]).astype(np.float64)
_atlas=None
def atlas():
    global _atlas
    if _atlas is None: _atlas=cv2.imread(R+"assets/characters/hero/outfits/top__ferro_armored_knight_3d_model_basecolor.jpg")[:,:,::-1].astype(np.float32)/255
    return _atlas
def samp(img,uv):
    h,w=img.shape[:2]
    return cv2.remap(img,(uv[...,0]*w-.5).astype("f4"),(( 1-uv[...,1])*h-.5).astype("f4"),cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE)
def srgb(l): l=np.clip(l,0,1); return np.where(l<=.0031308,l*12.92,1.055*l**(1/2.4)-.055)
def load(n): d=np.load(S+"src/"+n+".npz"); return d["P"].astype("f8"),d["uv"].astype("f8"),d["c"]
def view(n,side):
    P,uv,c=load(n)
    if c.ndim==3: im,z,t=rast(proj(P,side),depth(P,side),c.astype("f8"),W,H); im=srgb(im)
    else:
        q,z,t=rast(proj(P,side),depth(P,side),uv,W,H); im=samp(atlas(),q); im[t<0]=0
    return im.astype("f4"),z,t
REF1={("dragao","f"):(384,40,958),("dragao","b"):(1121,40,958),("ferro","f"):(384,1050,1957),("ferro","b"):(1120,1050,1957)}
def ref(n,side):
    """imagem de referência já no quadro (W,H)"""
    if n in("dragao","ferro"):
        im=np.array(Image.open(S+"ref1.webp").convert("RGB")); cx,y0,y1=REF1[n,side]
    else:
        i=NINE.index(n)
        if side=="b":   # folha das costas, enviada pelo usuario (832 de altura; mesma ordem)
            im=np.array(Image.open(S+"ref_costas.webp").convert("RGB")); cx=[262,634,1007][i%3]; y0,y1=[(13,266.5),(290,543),(562,821)][i//3]
            s=K/(y1-y0); M=np.array([[s,0,W/2-cx*s],[0,s,PAD-y0*s]])
            q=cv2.warpAffine(im,M,(W,H),flags=cv2.INTER_LANCZOS4,borderMode=cv2.BORDER_REPLICATE).astype("f4")/255
            return np.clip(q+.55*(q-cv2.GaussianBlur(q,(0,0),3.5)),0,1)
        im=np.array(Image.open(S+"ref2.webp").convert("RGB"))
        cx=[323,781,1240][i%3]; y0,y1=[(16,327),(356,667),(692,1009)][i//3]
    s=K/(y1-y0); M=np.array([[s,0,W/2-cx*s],[0,s,PAD-y0*s]])
    return cv2.warpAffine(im,M,(W,H),flags=cv2.INTER_CUBIC,borderMode=cv2.BORDER_REPLICATE).astype("f4")/255
def save(p,im): cv2.imwrite(p,(np.clip(im,0,1)*255).astype("u1")[:,:,::-1])
