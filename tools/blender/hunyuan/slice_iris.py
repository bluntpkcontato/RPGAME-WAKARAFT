import sys, numpy as np
from PIL import Image
src, out = sys.argv[1], sys.argv[2]
im = Image.open(src).convert("RGB"); a = np.asarray(im).astype(int)
fg = (a.min(2) < 225)  # não-branco
names = ["castanho","avela","azul_gelo","cinza","ambar","escuro","violeta","teal_fenda"]
H, W = fg.shape
def runs(mask1d):
    r=[]; on=False
    for i,v in enumerate(mask1d):
        if v and not on: s=i; on=True
        if not v and on: r.append((s,i)); on=False
    if on: r.append((s,len(mask1d)))
    return [x for x in r if x[1]-x[0]>40]
rows = runs(fg.sum(1) > 5)
print("linhas", rows)
k = 0
for (y0,y1) in rows:
    cols = runs(fg[y0:y1].sum(0) > 5)
    print(" colunas", cols)
    for (x0,x1) in cols:
        cx,cy=(x0+x1)/2,(y0+y1)/2; r=max(x1-x0,y1-y0)/2
        S=512; crop=im.crop((int(cx-r),int(cy-r),int(cx+r),int(cy+r))).resize((S,S),Image.LANCZOS)
        yy,xx=np.mgrid[0:S,0:S]; d=np.hypot(xx-S/2+0.5,yy-S/2+0.5)/(S/2)
        alpha=np.clip((0.985-d)/0.02,0,1)*255
        rgba=np.dstack([np.asarray(crop),alpha.astype(np.uint8)])
        Image.fromarray(rgba,"RGBA").save(f"{out}/T_Iris_{k+1:02d}_{names[k]}.png"); k+=1
print("total", k)
