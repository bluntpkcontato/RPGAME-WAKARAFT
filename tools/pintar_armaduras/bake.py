import sys
from lib import *
from scipy.spatial import cKDTree
from scipy import ndimage
def pt(img,px,mode=1):
    n=len(px); k=2048; m=int(np.ceil(n/k)); q=np.zeros((m*k,2),"f4"); q[:n]=px-.5; q=q.reshape(m,k,2)
    o=cv2.remap(img.astype("f4"),q[...,0],q[...,1],[cv2.INTER_NEAREST,cv2.INTER_LINEAR,cv2.INTER_CUBIC][mode]); return o.reshape((m*k,)+img.shape[2:])[:n]
def refmask(n,r):
    im=(r*255).astype("u1").copy()
    if n in("dragao","ferro"):
        im=cv2.bilateralFilter(im,5,12,3)
        m=np.zeros((H+2,W+2),"u1")
        for s in [(5,5),(W-6,5),(5,H-6),(W-6,H-6),(W//2,H-120),(5,500),(W-6,500),(W//2,800)]:
            cv2.floodFill(im,m,s,0,(3,)*3,(3,)*3,4|cv2.FLOODFILL_MASK_ONLY|(255<<8))
        fg=(m[1:-1,1:-1]==0).astype("u1")
        fg=cv2.morphologyEx(fg,cv2.MORPH_OPEN,np.ones((5,5)))
        l,k=ndimage.label(fg); sz=ndimage.sum(fg,l,range(1,k+1)); return l==np.argmax(sz)+1
    bg=np.median(np.concatenate([im[:,:15].reshape(-1,3),im[:,-15:].reshape(-1,3)]),0)
    d=np.abs(cv2.GaussianBlur(im,(0,0),2).astype("f4")-bg).sum(2)
    fg=cv2.morphologyEx((d>16).astype("u1"),cv2.MORPH_CLOSE,np.ones((15,15)))
    fg=ndimage.binary_fill_holes(fg); l,k=ndimage.label(fg); sz=ndimage.sum(fg,l,range(1,k+1)); return l==np.argmax(sz)+1
def feat(im,m):
    g=im.mean(2); mu=cv2.GaussianBlur(g*m,(0,0),25)/(cv2.GaussianBlur(m.astype("f4"),(0,0),25)+1e-3)
    d=(g-mu)*m; sd=np.sqrt(cv2.GaussianBlur(d*d,(0,0),25)+1e-4)
    f=.35+.35*m+.12*np.clip(d/sd,-2,2)*m
    return (np.clip(f*m,0,1)*255).astype("u1")
def align(mod,mm,r,rm,lum=True):
    """fluxo modelo->referÃªncia; primeiro largura linha a linha, depois DIS suave"""
    yy,xx=np.mgrid[0:H,0:W].astype("f4")
    a=[];
    for y in range(H):
        p=np.nonzero(mm[y])[0];q=np.nonzero(rm[y])[0]
        a.append((q[0],q[-1],p[0],p[-1]) if len(p)>20 and len(q)>20 else (np.nan,)*4)
    a=np.array(a,"f4"); ix=np.arange(H)
    for k in range(4):
        ok=~np.isnan(a[:,k]); a[:,k]=np.interp(ix,ix[ok],a[ok,k])
    s=cv2.GaussianBlur(((a[:,1]-a[:,0])/(a[:,3]-a[:,2])).reshape(-1,1),(1,0) if 0 else (1,81),20)
    c0=cv2.GaussianBlur(((a[:,1]+a[:,0])/2).reshape(-1,1),(1,121),35);c1=cv2.GaussianBlur(((a[:,3]+a[:,2])/2).reshape(-1,1),(1,121),35)
    s=np.clip(s,.85,1.15)
    mx=c0+(xx-c1)*s; my=yy.copy()
    for it in range(3):
        F_=(lambda im,m:feat(im,m) if lum else feat(np.zeros_like(im),m))
        rw=cv2.remap(r,mx.astype("f4"),my,cv2.INTER_LINEAR);rmw=cv2.remap(rm.astype("f4"),mx.astype("f4"),my,cv2.INTER_LINEAR)
        dis=cv2.DISOpticalFlow_create(cv2.DISOPTICAL_FLOW_PRESET_MEDIUM); dis.setFinestScale(2); dis.setVariationalRefinementAlpha(60)
        f=dis.calc(cv2.GaussianBlur(F_(mod,mm),(0,0),3),cv2.GaussianBlur(F_(rw,rmw>.5),(0,0),3),None)
        w=cv2.GaussianBlur(mm.astype("f4"),(0,0),14)+1e-3
        f=np.dstack([cv2.GaussianBlur(f[...,k]*mm,(0,0),14)/w for k in(0,1)]); f=np.clip(f,-25,25)
        mx2=cv2.remap(mx.astype("f4"),xx+f[...,0],yy+f[...,1],cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE)
        my=cv2.remap(my,xx+f[...,0],yy+f[...,1],cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE); mx=mx2
    return mx.astype("f4"),my
def bake(n,size):
    P,uv,c=load(n); N=np.cross(P[:,1]-P[:,0],P[:,2]-P[:,0]); N/=np.linalg.norm(N,axis=1)[:,None]+1e-12
    # orientaÃ§Ã£o: malha fechada pode vir invertida
    vol=np.einsum("ij,ij->i",P[:,0],np.cross(P[:,1],P[:,2])).sum()
    if vol<0: N=-N
    A=np.concatenate([P,np.repeat(N[:,None],3,1)]+([c.astype("f8")] if c.ndim==3 else []),2)
    q,z,t=rast(np.stack([uv[...,0]*size,(1-uv[...,1])*size],-1),np.zeros(uv.shape[:2]),A,size,size)
    ys,xs=np.nonzero(t>=0); q=q[ys,xs]; p=q[:,:3]; nn=q[:,3:6]
    if c.ndim==3: o=srgb(q[:,6:9])
    else: o=cv2.resize(atlas(),(size,size),interpolation=cv2.INTER_CUBIC)[ys,xs]
    col=np.zeros((len(p),3),"f4"); score=np.zeros(len(p))
    for side in ("f","b"):
        mod,zb,ti=view(n,side); mm=ti>=0; r=ref(n,side); rm=refmask(n,r)
        if n=="dragao" and side=="f": bx=(395,505,190,300)
        elif n=="ferro" and side=="f": bx=(405,495,110,262)
        else: bx=None
        if bx is not None:
            hole=np.zeros_like(rm); hole[bx[2]:bx[3],bx[0]:bx[1]]=1; hole&=~rm; hole=cv2.dilate(hole.astype("u1"),np.ones((5,5)))>0
            hole&=np.abs(r-r.mean(2,keepdims=True)).max(2)<.05
            r[hole]=(.09,.065,.06) ; rm=rm|hole
        mx,my=align(mod,mm,r,rm,n not in('ferro','dragao','real','noturno') and not(side=='b' and n in NINE))
        rw=cv2.remap(r,mx,my,cv2.INTER_CUBIC); rmw=cv2.remap(cv2.erode(rm.astype("u1"),np.ones((7,7))).astype("f4"),mx,my,cv2.INTER_LINEAR)
        if side=="f" or 1: save(S+f"src/al_{n}_{side}.png",np.hstack([mod,np.where(rmw[...,None]>.5,rw,rw*.3)]))
        px=proj(p,side).astype("f4"); d=depth(p,side)
        # visÃ­vel: compara com o menor z numa vizinhanÃ§a 3x3 mais frouxo
        zz=pt(cv2.dilate(np.where(zb>1e8,-9,zb).astype("f4"),np.ones((3,3))),px,0)
        f=-nn[:,1] if side=="f" else nn[:,1]
        ok=(d<zz+.004)&(f>.22)&(pt(rmw,px)>.9)&(f>score)
        cc=pt(rw,px,2)
        col[ok]=cc[ok]; score[ok]=f[ok]
    good=score>0; print(n,"texels",len(p),"pintados",round(good.mean(),2),"altura em px",int(np.sqrt(len(p)/ (np.linalg.norm(np.cross(P[:,1]-P[:,0],P[:,2]-P[:,0]),axis=1).sum()/2))),flush=True)
    gi=np.nonzero(good)[0]; bi=np.nonzero(~good)[0]; rng=np.random.default_rng(1); s=rng.choice(gi,min(len(gi),120000),replace=False)
    lum=lambda x:x@np.array([.3,.59,.11])
    F=np.hstack([p,o*.08 if n not in NINE else o*.04]); s=s[score[s]>.35][:60000]; K_=160 if n not in NINE else 60
    dd,ii=cKDTree(F[s]).query(F[bi],k=K_,workers=2); cs=col[s]; L0=lum(cs)
    for a in range(0,len(bi),40000):
        j=ii[a:a+40000]; m=np.argsort(L0[j],1)[:,int(K_*.42):int(K_*.62)]; col[bi[a:a+40000]]=np.median(cs[np.take_along_axis(j,m,1)],1)
    return ys,xs,col,good
def dilate_fill(img,m):
    i=ndimage.distance_transform_edt(~m,return_distances=False,return_indices=True); return img[i[0],i[1]]
if __name__=="__main__":
    for n in sys.argv[2:]:
        ys,xs,col,good=bake(n,int(sys.argv[1])); np.savez(S+f"src/bk_{n}.npz",ys=ys.astype("i2"),xs=xs.astype("i2"),col=np.clip(col,0,1).astype("f4"),good=good)
