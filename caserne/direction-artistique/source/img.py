from PIL import Image, ImageFilter
import os
R="/tmp/r/"; O="/tmp/da/img/"; os.makedirs(O,exist_ok=True)
import numpy as np
from PIL import ImageEnhance
def jour(i):
    a=np.asarray(ImageEnhance.Color(ImageEnhance.Brightness(i.convert("RGB")).enhance(1.13)).enhance(1.22)).astype("float32"); H,W=a.shape[:2]; y=np.linspace(0,1,H)[:,None]; x=np.linspace(0,1,W)[None,:]
    f=np.clip((.60-y)/.60,0,1)**.8*.78*(1-(x>.8725)*(y>.2685+.037*np.clip((.8965-x)/.024,0,1))); f=f[...,None]*np.ones(1); t=np.array([118,172,222],"float32"); s_=np.where(a.min(2,keepdims=True)>120,1,.12) # le ciel, pas le bâtiment
    return Image.fromarray(np.clip(a*(1-f*s_)+t*f*s_,0,255).astype("uint8"))
def sv(i,n,q=82): i.convert("RGB").save(O+n+".webp",quality=q,method=6)
if os.path.exists((R+"foyer2.png" if os.path.exists(R+"foyer2.png") else R+"foyer.png")):
    f=Image.open((R+"foyer2.png" if os.path.exists(R+"foyer2.png") else R+"foyer.png")); sv(f,"foyer"); sv(f.crop((152,372,190,600)).rotate(90,expand=True).resize((480,84)),"bois")
for n in("cafe","medecins","infirmiers","autres","formation"):
    if os.path.exists(R+f"s_{n}.png"): i=Image.open(R+f"s_{n}.png"); sv(i if n=="cafe" else i.crop((0,0,int(i.width*.965),i.height)),"s_"+n)
for j in("nuit","jour"):
    b=R+j+"_ouvert.png"
    if not os.path.exists(b): continue
    a=jour(Image.open(b)) if j=="jour" else Image.open(b).convert("RGB"); sv(a,j+"_ouvert")
    for k in("ferme","eteint"):
        q=R+f"{j}_{k}.png"
        if os.path.exists(q):
            c=jour(Image.open(q)) if j=="jour" else Image.open(q).convert("RGB"); y=int(a.height*.63)+2; m=a.copy(); m.paste(c.crop((0,y,a.width,a.height)),(0,y)); sv(m,f"{j}_{k}")
Image.open("/tmp/logo.png").save(O+"logo.webp",lossless=True)
