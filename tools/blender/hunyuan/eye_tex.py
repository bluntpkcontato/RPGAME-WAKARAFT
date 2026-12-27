import sys, glob, os, numpy as np
from PIL import Image
src, out = sys.argv[1], sys.argv[2]; os.makedirs(out, exist_ok=True)
S=512; IRIS=0.285  # raio da íris / meio lado da textura (textura cobre ±r da esfera)
yy,xx=np.mgrid[0:S,0:S]; d=np.hypot(xx-S/2+0.5,yy-S/2+0.5)/(S/2)
sclera=np.zeros((S,S,3)); base=np.array([0.95,0.93,0.90])
edge=np.array([0.85,0.70,0.68])
t=np.clip((d-0.55)/0.45,0,1)[...,None]
sclera=(base*(1-t)+edge*t)*255
for f in sorted(glob.glob(os.path.join(src,"T_Iris_*.png"))):
    ir=Image.open(f).convert("RGBA"); n=int(S*IRIS*2)
    ir=ir.resize((n,n),Image.LANCZOS)
    canvas=Image.fromarray(sclera.astype(np.uint8)).convert("RGBA")
    canvas.alpha_composite(ir,((S-n)//2,(S-n)//2))
    canvas.convert("RGB").save(os.path.join(out,os.path.basename(f).replace("T_Iris_","T_Olho_")))
print("ok")
