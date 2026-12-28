import sys; from PIL import Image; import os, re
g=open("/tmp/v2/gen2.py").read(); ns={}; exec(g[g.index("W_,TOT="):g.index('F="family')],ns)
R="/tmp/r/w_"; O="/tmp/v2/img/"; L=lambda n:Image.open(R+n+".png").convert("RGB"); ex=lambda n:os.path.exists(R+n+".png")
def sv(i,n,q=80): i.save(O+n+".webp",quality=q,method=6)
def comp(b,h,y): m=b.copy(); m.paste(h.crop((0,y,b.width,b.height)),(0,y)); return m
def trou(i,r): a=i.convert("RGBA"); x,y,w,h=r; a.paste((0,0,0,0),tuple(round(v) for v in(x,y,x+w,y+h*.962))); return a
if ex("ferme"):
    f=L("ferme"); sv(f,"w_ferme"); r=ns["rect_porte"](); sv(trou(f,r),"w_trou"); x,y,w,h=r; sv(f.crop((round(x+4),round(y+6),round(x+w-4),round(y+h*.95))),"lames")
    if ex("ouverte"): sv(comp(f,L("ouverte"),int(1000*.14)+2),"w_ouverte")
if ex("presence"):
    f=L("presence"); sv(f,"w_presence",82)
    if ex("ouvert"): sv(comp(f,L("ouvert"),int(1000*.38)+2),"w_ouvert",82)
if ex("mferme"): f=L("mferme"); sv(f,"w_mferme"); sv(trou(f,ns["rect_mob"]()),"w_mtrou")
if ex("mouverte"): sv(L("mouverte"),"w_mouverte")
for n in("cafe","infirmiers","medecins","autres","formation"):
    if ex(n): sv(L(n),"w_"+n)
Image.open("/tmp/logo.png").save(O+"logo.webp",lossless=True)
