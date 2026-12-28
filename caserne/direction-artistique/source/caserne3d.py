"""La Caserne : scène 3D originale (Blender/Cycles). python3 caserne3d.py VUE sortie.png largeur echantillons"""
import bpy, sys, math, random
from mathutils import Vector
VUE, OUT, W, S = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
JOUR = "jour" in VUE; OUVERT = "ouvert" in VUE; ETEINT = "eteint" in VUE
random.seed(7); bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene
def lin(h): 
    c=[int(h[i:i+2],16)/255 for i in (0,2,4)]; return tuple(x/12.92 if x<.04045 else ((x+.055)/1.055)**2.4 for x in c)+(1,)
M={}
def mat(n, col, rough=.5, metal=0, em=0, trans=0, bump=0, scale=8, var=0, coat=0, grain=None, ior=1.45):
    if n in M: return M[n]
    m=bpy.data.materials.new(n); m.use_nodes=True; nt=m.node_tree; b=nt.nodes["Principled BSDF"]; I=b.inputs
    I["Base Color"].default_value=lin(col); I["Roughness"].default_value=rough; I["Metallic"].default_value=metal; I["IOR"].default_value=ior
    if em: I["Emission Color"].default_value=lin(col); I["Emission Strength"].default_value=em
    if trans: I["Transmission Weight"].default_value=trans
    if coat: I["Coat Weight"].default_value=coat
    if bump or var or grain:
        tc=nt.nodes.new("ShaderNodeTexCoord"); mp=nt.nodes.new("ShaderNodeMapping"); mp.inputs["Scale"].default_value=grain or (1,1,1); nt.links.new(tc.outputs["Object"],mp.inputs[0])
        no=nt.nodes.new("ShaderNodeTexNoise"); no.inputs["Scale"].default_value=scale; no.inputs["Detail"].default_value=9; no.inputs["Roughness"].default_value=.62; nt.links.new(mp.outputs[0],no.inputs["Vector"])
        if var:
            r=nt.nodes.new("ShaderNodeValToRGB"); c=lin(col); r.color_ramp.elements[0].position=.3; r.color_ramp.elements[1].position=.72
            r.color_ramp.elements[0].color=tuple(x*(1-var) for x in c[:3])+(1,); r.color_ramp.elements[1].color=tuple(min(1,x*(1+var)) for x in c[:3])+(1,); nt.links.new(no.outputs[0],r.inputs[0]); nt.links.new(r.outputs[0],I["Base Color"])
        if bump:
            bp=nt.nodes.new("ShaderNodeBump"); bp.inputs["Strength"].default_value=bump; bp.inputs["Distance"].default_value=.02; nt.links.new(no.outputs[0],bp.inputs["Height"]); nt.links.new(bp.outputs[0],I["Normal"])
    M[n]=m; return m
def box(x,y,z,w,d,h,m,bev=.012,rot=0):  # x centre, y avant->arrière, z base
    bpy.ops.mesh.primitive_cube_add(size=1,location=(x,y+d/2,z+h/2),rotation=(0,0,rot)); o=bpy.context.object; o.scale=(w,d,h); bpy.ops.object.transform_apply(location=False,rotation=False,scale=True); o.data.materials.append(m)
    if bev: b=o.modifiers.new("b","BEVEL"); b.width=min(bev,w/3,d/3,h/3); b.segments=2
    return o
def cyl(x,y,z,r,h,m,r2=None,seg=40):
    bpy.ops.mesh.primitive_cone_add(vertices=seg,radius1=r,radius2=r if r2 is None else r2,depth=h,location=(x,y,z+h/2)); o=bpy.context.object; o.data.materials.append(m); bpy.ops.object.shade_smooth_by_angle(angle=.7); return o
def sph(x,y,z,r,m,sz=1): bpy.ops.mesh.primitive_uv_sphere_add(radius=r,location=(x,y,z),segments=40,ring_count=20); o=bpy.context.object; o.scale.z=sz; o.data.materials.append(m); bpy.ops.object.shade_smooth(); return o
def area(x,y,z,w,d,p,col,rot=(0,0,0)):
    l=bpy.data.lights.new("a","AREA"); l.shape="RECTANGLE"; l.size=w; l.size_y=d; l.energy=p; l.color=lin(col)[:3]; o=bpy.data.objects.new("a",l); o.location=(x,y,z); o.rotation_euler=rot; sc.collection.objects.link(o); return o
beton=mat("beton","8d8b87",.78,bump=.35,scale=5,var=.16); betonS=mat("betonS","4d5057",.7,bump=.3,scale=4,var=.18); anth=mat("anth","20242c",.42,metal=.75); alu=mat("alu","2b3039",.34,metal=.85)
bois=mat("bois","9a6a3f",.5,bump=.12,scale=6,var=.38,grain=(9,9,.55)); boisC=mat("boisC","c79d6b",.48,bump=.1,scale=6,var=.24,grain=(.6,9,9)); noyer=mat("noyer","4d2f1d",.4,bump=.1,scale=6,var=.4,grain=(9,9,.5)); noyerH=mat("noyerH","5a3822",.32,bump=.06,scale=6,var=.35,grain=(.5,9,9),coat=.25)
rouge=mat("rouge","b5121b",.35,coat=.4); blanc=mat("blanc","ddd8cf",.75); laiton=mat("laiton","b08a4f",.28,metal=1); cuir=mat("cuir","6b3a20",.45,bump=.15,scale=60); nuit=mat("nuit","16233f",.7,bump=.1,scale=90); petrole=mat("petrole","2f6b6c",.75); ocre=mat("ocre","b98436",.75); lin_=mat("lin","b9ad9a",.9,bump=.2,scale=120); vert=mat("vert","31502f",.6,var=.4,scale=20); noir=mat("noir","101216",.5); papier=mat("papier","e9e2d2",.8)
verre=mat("verre","eef4f6",.02,trans=1,ior=1.12)
K=0 if ETEINT else (.55 if JOUR else 1); amp=mat("amp","ffd9a0",.5,em=0.02 if ETEINT else 16); ledC=mat("led","ffcf8f",.5,em=.02 if ETEINT else 11); ledN=mat("ledn","ffe9cf",.5,em=.02 if ETEINT else 9)
def chaise(x,y,m,rot=0,h=.46):
    g=[box(0,-.22,h,.46,.46,.05,m,.03),box(0,.2,h+.05,.46,.05,.4,m,.03)]+[cyl(a,b,0,.014,h,noir,seg=10) for a in(-.2,.2) for b in(-.18,.2)]
    par=bpy.data.objects.new("c",None); sc.collection.objects.link(par); par.location=(x,y,0); par.rotation_euler=(0,0,rot)
    for o in g: o.parent=par
def tabouret(x,y,m): cyl(x,y,.72,.19,.06,m); cyl(x,y,.04,.02,.7,noir,seg=10); cyl(x,y,0,.2,.03,noir); cyl(x,y,.28,.15,.015,laiton)
def fauteuil(x,y,m,rot=0):
    g=[box(0,-.4,.16,.78,.76,.26,m,.08),box(0,.26,.16,.84,.2,.72,m,.09),box(-.42,-.4,.16,.15,.78,.46,m,.06),box(.42,-.4,.16,.15,.78,.46,m,.06)]+[cyl(a,b,0,.018,.17,noir,seg=10) for a in(-.34,.34) for b in(-.32,.34)]
    par=bpy.data.objects.new("f",None); sc.collection.objects.link(par); par.location=(x,y,0); par.rotation_euler=(0,0,rot)
    for o in g:o.parent=par
def suspension(x,y,z,m,r=.2,haut=4.2,boule=False):
    cyl(x,y,z+.1,.007,haut-z-.1,noir,seg=8)
    if boule: sph(x,y,z,r,amp)
    else: cyl(x,y,z-.02,r,.2,m,r2=r*.35); sph(x,y,z,.055,amp)
def plante(x,y,h=1.3,m=None):
    cyl(x,y,0,.2,.42,m or betonS,r2=.24)
    for i in range(26):
        a=random.random()*6.28; t=random.uniform(.25,.95); L=random.uniform(.5,1)*h*.6
        bpy.ops.mesh.primitive_uv_sphere_add(radius=.5,segments=12,ring_count=6,location=(x+math.cos(a)*t*L*.5,y+math.sin(a)*t*L*.5,.5+L*(1.05-t*.45))); o=bpy.context.object; o.scale=(L*.55,.09,.018); o.rotation_euler=(0,-1.25+t*.9,a); o.data.materials.append(vert)
def etagere(x,y,z,w,h,n,m,prof=.32,livres=True,cols=1):
    for i in range(n+1): box(x,y,z+h*i/n,w,prof,.035,m,.004)
    for i in range(cols+1): box(x-w/2+w*i/cols,y,z,.035,prof,h,m,.004)
    pal=["7a2a24","22304f","8a7a5c","d8cdb8","3c5a57","5b4636","b08a4f","2b2f38"]
    if livres:
        for i in range(n):
            p=x-w/2+.06
            while p<x+w/2-.1:
                if random.random()<.16: p+=random.uniform(.1,.35); continue
                e=random.uniform(.025,.055); q=random.uniform(.55,.86)*h/n; box(p+e/2,y+.05,z+h*i/n+.035,e,.2,q,mat("l"+(c:=random.choice(pal)),c,.7),.003); p+=e+.003
def cadre(x,y,z,w,h,c): box(x,y,z,w,.03,h,noyer,.004); box(x,y-.004,z+.04,w-.08,.03,h-.08,mat("cad"+c,c,.8),0)
def tasse(x,y,z,c="ddd8cf"): cyl(x,y,z,.04,.085,mat("t"+c,c,.3),r2=.045,seg=20)
H=4.1; EP=.62; PROF=7.5
BAIES=[("infirmiers",4.3),("medecins",4.3),("cafe",7.6),("autres",4.3),("formation",4.3)]
tot=sum(w for _,w in BAIES)+EP*6; x=-tot/2; POS={}
for n,w in BAIES: x+=EP; POS[n]=(x+w/2,w); x+=w
def coque(cx,w,mur,sol,plaf):
    box(cx,PROF,0,w+EP,.2,H+.5,mur,0); box(cx-w/2-.05,.35,0,.1,PROF,H+.4,mur,0); box(cx+w/2+.05,.35,0,.1,PROF,H+.4,mur,0); box(cx,0,-.06,w,PROF,.06,sol,0); box(cx,.35,H+.12,w,PROF,.1,plaf,0)
def casque(x,y,z,c="c9ccd0"):
    m=mat("casque"+c,c,.12,metal=1 if c=="c9ccd0" else .0,coat=.6); sph(x,y,z+.15,.145,m,1.02); bpy.context.object.scale.y=1.18; box(x,y-.19,z+.09,.27,.2,.02,m,.009); box(x,y-.165,z+.13,.2,.02,.07,mat("visiere","3a2c14",.06,metal=.6),.008); box(x,y-.02,z+.2,.035,.3,.115,rouge,.012)
def interieurs():
    # Le Café : comptoir, grande table, suspensions, mur de cadres
    cx,w=POS["cafe"]; mur=mat("murcafe","6f5138",.6,bump=.1,scale=6,var=.28,grain=(9,9,.5)); coque(cx,w,mur,mat("solcafe","7d5a3a",.38,bump=.05,scale=6,var=.3,grain=(.5,7,7)),mat("plafc","2a211b",.7))
    for i in range(24): box(cx-w/2+.16+i*(w-.3)/23,1,H-.02,.07,PROF-1.2,.12,bois,.004)
    box(cx-.2,5.2,0,5.4,.7,1.05,noyer,.02); box(cx-.2,5.08,1.05,5.7,.92,.06,mat("marbre","d9d4cb",.18,var=.12,scale=3),.01); box(cx-.2,5.17,.12,5.3,.03,.03,ledC,0)
    for i in range(6): tabouret(cx-2.5+i*.92,4.75,cuir)
    etagere(cx-.2,7.05,1.5,5.4,1.7,3,noyer,livres=False,cols=4); box(cx-.2,7.33,1.5,5.3,.02,1.7,mat("fondetag","7a4f2c",.6),0)
    for j in range(3):
        box(cx-.2,7.06,1.5+1.7*(j+1)/3-.03,5.2,.02,.02,ledC,0)
        for i in range(30):
            if random.random()<.8:
                px=cx-2.75+i*.178; pz=1.535+1.7*j/3
                (tasse(px,7.15,pz,random.choice(["ddd8cf","22304f","9c2a24","b9ad9a"])) if random.random()<.65 else cyl(px,7.18,pz,.038,random.uniform(.2,.32),mat("bout"+str(i%3),["3a2a18","25412f","6b4a22"][i%3],.12),seg=16))
    box(cx+1.5,5.3,1.11,.75,.45,.42,mat("inox","b9bcc0",.22,metal=1),.03); box(cx+1.5,5.28,1.2,.6,.03,.12,noir,.01); [tasse(cx+1.25+i*.1,5.45,1.53) for i in range(6)]
    box(cx-.1,2.0,.72,4.4,.95,.07,noyerH,.015); [box(cx-.1+a,2.15,0,.09,.65,.72,anth,.01) for a in(-1.8,1.8)]
    for i in range(5): chaise(cx-1.9+i*.9,1.72,cuir if i%2 else nuit,rot=math.pi+random.uniform(-.25,.25)); chaise(cx-1.9+i*.9,3.25,nuit if i%2 else cuir,rot=random.uniform(-.25,.25))
    for a,c in((-1.5,"ddd8cf"),(-.9,"9c2a24"),(.2,"22304f"),(.75,"ddd8cf"),(1.6,"b9ad9a")): tasse(cx+a,2.25+random.uniform(0,.45),.79,c)
    cyl(cx-.3,2.5,.79,.16,.05,boisC); [sph(cx-.36+i*.07,2.48+.05*(i%2),.87,.045,mat("croi","b9772f",.6),.7) for i in range(3)]
    for i in range(5): suspension(cx-1.9+i*.95,2.48,2.35,laiton,.2)
    for i in range(4): suspension(cx-2.3+i*1.4,5.5,2.55,None,.11,boule=True)
    # patères : vestes bleu nuit à bandes claires, casques
    for s in(-1,1): fauteuil(cx+s*3.1,4.0 if s>0 else 4.1,cuir,rot=s*-.9+math.pi)
    for i in range(5): casque(cx-1.7+i*.75,7.2,3.235,["c9ccd0","c9ccd0","d8d2c4","c9ccd0","c9ccd0"][i])
    for s in(-1,1): box(cx+s*3.35,7.28,.0,.95,.12,H,nuit,.0)
    for s in(-1,1): cadre(cx+s*3.35,7.24,1.95,.62,.8,["d8cdb8","9fb0c4"][s>0]); cadre(cx+s*3.35,7.24,1.25,.62,.5,["22304f","7a2a24"][s>0])
    for sx in(-1,1):
        for k in range(4): box(cx+sx*(w/2-.03),1.5+k*1.25,1.35+(.12 if k%2 else 0),.04,.78,.95-(.2 if k%2 else 0),noyer,.004); box(cx+sx*(w/2-.055),1.55+k*1.25,1.4+(.12 if k%2 else 0),.02,.68,.85-(.2 if k%2 else 0),mat("ph%d"%(k%4),["b9ad9a","22304f","8d9aa8","7a2a24"][k],.7,var=.25,scale=2),0)
    plante(cx-3.35,1.1,1.5); plante(cx+3.35,1.2,1.7)
    area(cx,3.0,3.95,5.5,3.5,215*K,"fff0dd"); area(cx,6.3,3.6,5,.6,40*K,"ffd9ac"); [area(cx-1.9+i*.95,2.48,2.3,.16,.16,9*K,"ffe2bd") for i in range(5)]
    # Médecins : noyer, bibliothèque, deux fauteuils, lampe
    cx,w=POS["medecins"]; coque(cx,w,mat("murmed","3a2a20",.5,bump=.08,scale=6,var=.35,grain=(9,9,.5)),mat("solmed","2f343c",.3,var=.2),mat("plafm","1b1e24",.7))
    etagere(cx,6.9,.2,3.7,3.2,6,noyer,cols=3); [box(cx,6.88,.2+3.2*(j+1)/6-.03,3.5,.02,.018,ledC,0) for j in range(6)]
    box(cx,2.2,.005,3.3,2.8,.02,mat("tapis","2a3650",.95,bump=.3,scale=150),0); fauteuil(cx-1.0,3.3,cuir,rot=.5+math.pi*0-.9); fauteuil(cx+1.0,3.3,cuir,rot=.9-.5); cyl(cx,2.9,.36,.42,.035,noyerH); cyl(cx,2.9,0,.03,.36,laiton); tasse(cx-.15,2.85,.395); box(cx+.12,2.85,.395,.2,.28,.03,mat("ca","22304f",.6),.004)
    cyl(cx+1.75,4.0,0,.16,.03,laiton); cyl(cx+1.75,4.0,0,.014,1.65,laiton,seg=12); cyl(cx+1.75,4.0,1.55,.24,.3,papier,r2=.16); sph(cx+1.75,4.0,1.66,.07,amp)
    box(cx,3.0,3.1,2.4,.06,.06,anth,.01); box(cx,3.01,3.085,2.3,.04,.02,ledN,0); [cyl(cx+a,3.03,3.15,.006,1,noir,seg=8) for a in(-1.1,1.1)]
    area(cx,2.6,3.9,2.6,2.6,120*K,"fff0dd"); area(cx,6.0,3.7,3,.5,30*K,"ffdcb0")
    # Infirmiers : bois clair, pétrole, tables rondes, anneaux lumineux
    cx,w=POS["infirmiers"]; coque(cx,w,petrole,mat("solinf","b89a72",.4,bump=.05,scale=6,var=.22,grain=(.5,7,7)),mat("plafi","d5cfc4",.8))
    for i in range(30): box(cx-w/2+.1+i*(w-.2)/29,7.3,0,.055,.12,H,boisC,.004)
    for a,b in((-1.0,2.2),(1.05,3.4),(-.7,5.2)):
        cyl(cx+a,b,.7,.5,.04,boisC); cyl(cx+a,b,0,.03,.7,blanc); cyl(cx+a,b,0,.26,.025,blanc); [chaise(cx+a+math.sin(t)*.78,b+math.cos(t)*.78,[petrole,lin_,ocre][i%3],rot=-t) for i,t in enumerate((.6,2.6,4.4))]; tasse(cx+a+.15,b+.1,.74); tasse(cx+a-.2,b-.12,.74,"2f6b6c")
    for a,b,r,z in((-.6,2.6,.75,3.0),(.8,4.2,.55,2.75)):
        bpy.ops.mesh.primitive_torus_add(major_radius=r,minor_radius=.028,location=(cx+a,b,z),major_segments=80); bpy.context.object.data.materials.append(ledN); [cyl(cx+a+math.cos(t)*r,b+math.sin(t)*r,z,.004,4.2-z,noir,seg=6) for t in(0,2.1,4.2)]
    plante(cx+1.75,1.2,1.6,blanc); plante(cx-1.75,6.4,1.5,blanc); box(cx+1.0,6.6,.0,1.9,.6,.45,boisC,.02); box(cx+1.0,6.6,.45,1.9,.6,.12,lin_,.05)
    area(cx,3.2,3.95,3,4,135*K,"fff6ea")
    # Autres professions : une grande table ronde pour tous, chaises dépareillées, mur ocre
    cx,w=POS["autres"]; coque(cx,w,mat("muraut","c9a469",.8,var=.06,scale=3),mat("solaut","8f8a80",.45,var=.14,scale=5),mat("plafa","3a342c",.8))
    cyl(cx,3.1,.72,1.15,.06,boisC); cyl(cx,3.1,0,.35,.72,noyer,r2=.16)
    for i in range(8): t=i*math.pi/4+.39; chaise(cx+math.sin(t)*1.5,3.1+math.cos(t)*1.5,[nuit,cuir,petrole,lin_,ocre,rouge,blanc,noyer][i],rot=-t)
    for i,c in enumerate(["ddd8cf","2f6b6c","22304f","b9ad9a","9c2a24"]): tasse(cx+math.cos(i*1.25)*.75,3.1+math.sin(i*1.25)*.75,.78,c)
    cyl(cx,3.1,2.75,1.0,.12,lin_); cyl(cx,3.1,2.74,.96,.02,ledN); [cyl(cx+math.cos(t)*.8,3.1+math.sin(t)*.8,2.87,.005,1.3,noir,seg=6) for t in(0,2.1,4.2)]
    for i,(a,z,q,h,c) in enumerate(((-1.3,1.5,.7,.95,"22304f"),(-.45,1.75,.6,.6,"d8cdb8"),(.35,1.4,.75,.75,"2f6b6c"),(1.25,1.6,.65,.9,"7a2a24"),(-.45,1.05,.6,.55,"b08a4f"))): cadre(cx+a,7.2,z,q,h,c)
    box(cx,6.7,0,3.6,.5,.45,boisC,.02); [box(cx-1.3+i*.65,6.68,.45,.5,.18,.42,[nuit,ocre,petrole,cuir,lin_][i],.07) for i in range(5)]
    plante(cx-1.8,1.3,1.4); area(cx,3.1,3.95,3,3.5,130*K,"fff0dc")
    # Formation : gradins, écran, bibliothèque, lumière de travail
    cx,w=POS["formation"]; coque(cx,w,mat("murfor","39435a",.7,var=.08,scale=3),mat("solfor","a88a63",.42,bump=.05,scale=6,var=.25,grain=(.5,7,7)),mat("plaff","23262e",.8))
    for i in range(4): box(cx-.3,3.6+i*.95,0,3.5,.95 if i<3 else 1.3,.42*(i+1),boisC,.015); [box(cx-1.5+j*.8+(.15 if i%2 else 0),3.72+i*.95,.42*(i+1),.44,.44,.09,[nuit,ocre,lin_,petrole][(i+j)%4],.04) for j in range(4) if (i*3+j)%5]
    box(cx-.3,7.25,2.15,2.7,.06,1.45,noir,.01); box(cx-.3,7.235,2.2,2.6,.02,1.35,mat("ecran","9fc3e6",.4,em=.02 if ETEINT else 1.3),0)
    [box(cx-1.15+i*.33,7.22,2.45,.2,.02,.15+.11*((i*3)%5),mat("ecr2","1d3a66",.5,em=.0 if ETEINT else .3),0) for i in range(6)]
    etagere(cx+1.85,5.0,.2,.5,3,6,noyer,prof=.35); box(cx-1.0,1.7,.72,1.7,.75,.05,boisC,.01); [box(cx-1.0+a,1.8,0,.05,.55,.72,anth,.006) for a in(-.75,.75)]; box(cx-1.2,1.85,.77,.34,.24,.02,alu,.004); box(cx-1.2,2.08,.78,.34,.015,.23,alu,.004); chaise(cx-1.1,1.3,nuit,rot=math.pi)
    box(cx+1.2,1.9,0,.05,.05,1.9,anth,.004); box(cx+1.2,1.88,1.0,1.1,.04,.85,mat("tableau","e6e6e2",.25),.006)
    for a in(-.9,.6): box(cx+a,1.6,3.3,.07,4.6,.06,anth,.004); box(cx+a,1.7,3.285,.045,4.4,.02,ledN,0)
    area(cx,3.2,3.95,3,4,125*K,"fff6ea")
def porte(cx,w,z0):  # porte sectionnelle vitrée : quatre panneaux, montants fins
    y=.16; n=4; h=H/n; mt=3 if w<5 else 5
    for i in range(n+1): box(cx,y,z0+h*i-(.03 if i else 0),w,.05,.07,alu,.006)
    for i in range(mt+1): box(cx-w/2+.03+(w-.06)*i/mt,y,z0,.055,.05,H,alu,.006)
    box(cx,y+.022,z0,w,.008,H,verre,0); box(cx,y-.03,z0+.62,.42,.03,.035,laiton,.008)
def batiment():
    L=tot; bx=-tot/2
    for i in range(6):
        px=bx+EP/2 if i==0 else (POS[BAIES[i-1][0]][0]+POS[BAIES[i-1][0]][1]/2+EP/2); box(px,-.12,0,EP,.6,H+.1,beton,.02)
        if i in(2,3): box(px,-.16,2.35,.1,.05,.5,laiton,.01); area(px,-.25,2.3,.1,.1,0 if ETEINT else 9,"ffbe78",(0,0,0))
    box(0,-.18,H,L+.02,.72,1.25,betonS,.02)                 # linteau porte-enseigne
    box(0,-.235,H-.005,L+.02,.06,.075,rouge,.008)            # unique ligne rouge
    box(0,-.1,H+1.25,L+.02,.5,.1,anth,.01)
    zz=H+1.35
    n=int(L/.17)
    for i in range(n): 
        px=-L/2+.08+i*(L-.16)/(n-1)
        if not(-L/2+3<px<L/2-3 and True) or True: box(px,.12,zz,.085,.09,2.35,bois,.006)
    box(0,.3,zz,L,.2,2.35,noir,0)
    # bandeau vitré de l'étage, derrière les lames
    FEN=[0,2,1,0, 2,2,0,1, 1,0,2,1, 0,0,2,1]
    if not JOUR: area(0,-.75,zz+2.28,L,.25,330 if not ETEINT else 120,"ffdcae"); area(0,-22,17,46,16,1500,"8fb0ff",(math.radians(52),0,0))
    for a,b in((-11.2,4.6),(-3.4,3.2),(3.6,3.0),(10.6,5.2)): box(a,.03,zz+.55,b,.12,1.25,anth,.01); [(box(a-b/2+.07+(b-.14)*(k+.5)/4,.0,zz+.62,(b-.14)/4,.1,1.11,mat("fen%d"%q,"ffd29a" if q else "141b2c",.12,em=0 if not q or ETEINT else (.08 if JOUR else .16*q),coat=1),0)) for k in range(4) for q in [FEN.pop(0)]]; [box(a-b/2+.07+(b-.14)*k/4,-.02,zz+.6,.045,.06,1.15,anth,0) for k in range(5)]
    box(0,-.75,zz+2.35,L+.7,9,.22,anth,.02); box(0,-.7,zz+2.32,L+.6,1.0,.03,bois,0)
    # tour de séchage
    tx=L/2+2.4; box(tx,.6,0,3.0,3.2,14.2,beton,.03); box(tx-.95,.52,0,.12,.1,14.2,rouge,.01); box(tx+.45,.54,1.2,.42,.12,8.4,mat("fen2","ffd29a",.2,em=.0 if ETEINT else (.1 if JOUR else .4),coat=1),.01); [box(tx+.45,.52,1.2+i*1.2,.46,.12,.05,anth,.004) for i in range(8)]
    lg=bpy.data.images.load("/tmp/logoG.png"); m=bpy.data.materials.new("logo"); m.use_nodes=True; nt=m.node_tree; t=nt.nodes.new("ShaderNodeTexImage"); t.image=lg; t.interpolation="Cubic"; b=nt.nodes["Principled BSDF"]; nt.links.new(t.outputs[0],b.inputs["Base Color"]); nt.links.new(t.outputs[0],b.inputs["Emission Color"]); nt.links.new(t.outputs[1],b.inputs["Alpha"]); b.inputs["Emission Strength"].default_value=.35 if JOUR else 1.0
    bpy.ops.mesh.primitive_plane_add(size=1.9,location=(tx+.45,.47,11.75),rotation=(math.pi/2,0,0)); bpy.context.object.data.materials.append(m)
    f=bpy.data.fonts.load("/tmp/f/enseigne.ttf"); let=mat("lettres","f4efe6",.5,em=.5 if JOUR else (1.0 if ETEINT else 2.2))
    for n_,t_ in (("infirmiers","Infirmiers"),("medecins","Médecins"),("cafe","Le Café du SSSM"),("autres","Autres professions"),("formation","Formation")):
        c_=bpy.data.curves.new("t","FONT"); c_.body=t_; c_.font=f; c_.size=.62 if n_!="cafe" else .78; c_.extrude=.03; c_.align_x="CENTER"; c_.align_y="CENTER"; o_=bpy.data.objects.new("t",c_); o_.location=(POS[n_][0],-.23,H+.66); o_.rotation_euler=(math.pi/2,0,0); o_.data.materials.append(let); sc.collection.objects.link(o_)
    for i in range(1,7): box(tx,.585,i*2.03,3.02,.03,.02,noir,0)
    box(-L/2-3.6,1.6,0,6.4,3,3.3,betonS,.02); 
    # parvis
    box(0,-40,-.12,140,46,.06,mat("sol","34373d",.3,bump=.16,scale=30,var=.25),0)
    for n_,(cx,w) in POS.items(): box(cx-w/2+.1,-9,-.058,.09,8.6,.004,mat("ligne","c9c5bb",.6),0); box(cx+w/2-.1,-9,-.058,.09,8.6,.004,M["ligne"],0)
    for sx in(-1,1):
        for k in range(2): px=sx*(L/2+6.5+k*4.5)+(3 if sx>0 else -3); cyl(px,2+k*3,0,.13,3.2,noyer,r2=.07); [sph(px+random.uniform(-1.1,1.1),2+k*3+random.uniform(-1,1),4.2+random.uniform(-.8,1.4),random.uniform(.7,1.15),vert) for _ in range(9)]
def monde(haut,bas,force):
    w=bpy.data.worlds.new("w"); sc.world=w; w.use_nodes=True; nt=w.node_tree; bg=nt.nodes["Background"]; tc=nt.nodes.new("ShaderNodeTexCoord"); sp=nt.nodes.new("ShaderNodeSeparateXYZ"); r=nt.nodes.new("ShaderNodeValToRGB"); nt.links.new(tc.outputs["Generated"],sp.inputs[0]); nt.links.new(sp.outputs[2],r.inputs[0]); nt.links.new(r.outputs[0],bg.inputs[0]); bg.inputs[1].default_value=force
    e=r.color_ramp.elements; e[0].position=0; e[0].color=lin(bas[0]); e[1].position=.6; e[1].color=lin(haut)
    for p,c in bas[1:]: q=e.new(p); q.color=lin(c)
def camera(loc,cible,lens,shift=0):
    c=bpy.data.cameras.new("c"); o=bpy.data.objects.new("c",c); sc.collection.objects.link(o); o.location=loc; o.rotation_euler=(Vector(cible)-Vector(loc)).to_track_quat("-Z","Y").to_euler(); c.lens=lens; c.shift_y=shift; sc.camera=o; return c
def foyer():
    sol=mat("pierre","b7b2a8",.22,bump=.02,scale=3,var=.1); mur=mat("murnuit","1c2a4d",.62,bump=.05,scale=140); box(0,-9,-.06,19,16.4,.06,sol,0)
    for i in range(-6,7): box(i*1.5,-9,-.001,.008,16.3,.002,mat("joint","7d786f",.7),0)
    for i in range(11): box(0,-9+i*1.5,-.001,19,.008,.002,M["joint"],0)
    ouv=[(-6.6,1.9),(-3.75,1.9),(0,3.5),(3.75,1.9),(6.6,1.9)]; hp=3.05; ht=4.6; x0=-9.5
    for c_,l_ in ouv: box((x0+c_-l_/2)/2,7,0,c_-l_/2-x0,.35,ht,mur,0); x0=c_+l_/2; box(c_,7,hp,l_,.35,ht-hp,mur,0)
    box((x0+9.5)/2,7,0,9.5-x0,.35,ht,mur,0)
    box(0,6.93,0,19,.07,.16,noyer,.006); box(0,6.94,3.62,19,.05,.05,laiton,.006)
    for sx in(-1,1): box(sx*9.5,-9,0,.2,16.3,ht,mur if sx>0 else blanc,0)
    # plafond et trémie ronde de la perche
    bpy.ops.mesh.primitive_cylinder_add(radius=1.25,depth=2,location=(-2.05,3.6,ht),vertices=96); cut=bpy.context.object; cut.hide_render=True; pl=box(0,-9,ht,19,16.4,.4,mat("plafoy","e4dfd5",.85),0); b_=pl.modifiers.new("b","BOOLEAN"); b_.object=cut; b_.operation="DIFFERENCE"
    bpy.ops.mesh.primitive_torus_add(major_radius=1.26,minor_radius=.05,location=(-2.05,3.6,ht),major_segments=96); bpy.context.object.data.materials.append(laiton); cyl(-2.05,3.6,ht+.4,1.26,2.2,mat("puits","efe9dd",.8),seg=96); area(-2.05,3.6,ht+2.3,2,2,260,"fff3e2")
    cyl(-2.05,3.6,0,.045,7,mat("perche","d3ad68",.1,metal=1),seg=48); cyl(-2.05,3.6,0,.55,.05,cuir,seg=64); cyl(-2.05,3.6,0,.6,.03,laiton,seg=64)
    # portes en noyer à oculus vitré, plaques de laiton ; le café a deux battants ouverts
    teintes=["2f6b6c","6b3a20","","b98436","51658f"]; f=bpy.data.fonts.load("/tmp/f/enseigne.ttf")
    for i,(c_,l_) in enumerate(ouv):
        [box(c_+s_*(l_/2-.05),6.9,0,.1,.5,hp,noyerH,.01) for s_ in(-1,1)]; box(c_,6.9,hp-.1,l_,.5,.1,noyerH,.01)
        nm=["Infirmiers","Médecins","Le Café du SSSM","Autres professions","Formation"][i]
        if i!=2:
            lp=l_-.2; m_=noyer; vx=c_+.32; vw=.62
            box(c_-lp/2+(vx-vw/2-(c_-lp/2))/2,7.05,0,vx-vw/2-(c_-lp/2),.07,hp-.1,m_,.006); box((vx+vw/2+c_+lp/2)/2,7.05,0,c_+lp/2-vx-vw/2,.07,hp-.1,m_,.006); box(vx,7.05,0,vw,.07,.35,m_,.006); box(vx,7.05,hp-.45,vw,.07,.35,m_,.006)
            box(vx,7.08,.35,vw,.015,hp-.8,mat("depoli","f3efe6",.45,trans=.9,ior=1.1),0); cyl(c_-lp/2+.2,6.97,.8,.016,1.1,laiton,seg=20)
            box(c_,9.6,0,l_+.6,.1,hp+.4,mat("tein"+str(i),teintes[i],.8),0); area(c_,8.4,2.95,1.6,1.4,70,"ffe9cd")
        else:
            for s_ in(-1,1):
                g=[box(0,-.035,0,1.55,.07,hp-.12,noyer,.008)]; 
                for o_ in g: o_.location.x+=s_*-.775; o_.data.transform(__import__("mathutils").Matrix.Identity(4))
                p_=bpy.data.objects.new("p",None); sc.collection.objects.link(p_); p_.location=(c_+s_*1.62,7.3,0); p_.rotation_euler=(0,0,s_*-math.radians(97)); [setattr(o_,"parent",p_) for o_ in g]
            box(0,13.2,0,8,.1,4.2,mat("fondc","6f5138",.6,bump=.1,scale=6,var=.28,grain=(9,9,.5)),0); box(0,7.35,-.05,8,6,.05,mat("solc2","7d5a3a",.38,var=.3,scale=6,grain=(.5,7,7)),0); box(0,7.35,3.6,8,6,.1,mat("pc","2a211b",.7),0)
            etagere(0,12.85,1.4,4.4,1.5,3,noyer,livres=False,cols=4); [box(0,12.83,1.4+1.5*(j+1)/3-.03,4.3,.02,.02,ledC,0) for j in range(3)]; [tasse(-2+i*.21,12.95,1.435+.5*(i%3),["ddd8cf","22304f","9c2a24"][i%3]) for i in range(20)]
            box(0,11.6,0,4.6,.6,1.05,noyer,.02); box(0,11.5,1.05,4.8,.8,.05,mat("marbre","d9d4cb",.18,var=.12,scale=3),.01); box(0,9.0,.72,2.8,.9,.06,noyerH,.015); [box(a,9.2,0,.08,.6,.72,anth,.01) for a in(-1.2,1.2)]; [chaise(-1+i*1.0,8.75,cuir if i%2 else nuit,rot=math.pi+.1*i) for i in range(3)]; [chaise(-1+i*1.0,10.2,nuit if i%2 else cuir,rot=.1) for i in range(3)]
            [suspension(-.95+i*.95,9.4,2.15,laiton,.19,haut=3.6) for i in range(3)]; area(0,9.6,3.5,5,3,230,"ffeed8"); [tasse(-.7+i*.5,9.3+.1*(i%2),.78) for i in range(4)]
        c2=bpy.data.curves.new("t","FONT"); c2.body=nm; c2.font=f; c2.size=.2 if i!=2 else .3; c2.extrude=.012; c2.align_x="CENTER"; o2=bpy.data.objects.new("t",c2); o2.location=(c_,6.985,hp+.2); o2.rotation_euler=(math.pi/2,0,0); o2.data.materials.append(mat("plaque","d8b678",.35,metal=.6,em=.35)); sc.collection.objects.link(o2)
        if i!=2: box(c_+0,6.985,hp+.13,.5,.02,.012,laiton,0)
    for px in(-5.17,5.17): cyl(px,6.86,1.75,.05,.42,laiton,seg=24); sph(px,6.86,2.24,.09,amp)
    # banquettes, tapis, plantes
    box(6.9,3.0,.0,2.9,.8,.16,noyer,.02); box(6.9,2.98,.16,2.9,.84,.3,cuir,.07); box(6.9,3.66,.3,2.9,.2,.62,cuir,.08); cyl(4.6,2.6,.42,.38,.035,noyerH); cyl(4.6,2.6,0,.025,.42,laiton); tasse(4.55,2.55,.455); plante(8.75,4.9,2.2,laiton); plante(-8.7,5.6,2.3,laiton)
    # baies vitrées à gauche : lumière du matin
    for i in range(4): area(-9.2,-5+i*3.1,2.5,3.6,2.4,240,"fff4e2",(0,math.radians(-90),0))
    area(0,-3,4.4,14,6,230,"fff1de"); area(0,5.4,4.45,17,.5,170,"ffe9cb")
if VUE=="foyer": foyer()
else: interieurs(); batiment()
r=sc.render; r.engine="CYCLES"; r.resolution_x=W; r.resolution_percentage=100
if VUE.startswith("facade"):
    if not OUVERT: [porte(cx,w,0) for cx,w in POS.values()]
    else: [box(cx,.2,H-.12,w,.3,.12,alu,.01) for cx,w in POS.values()]
    if JOUR: monde("7fa6cf",("f3e3cd",(.08,"e6dccd"),(.25,"b3c9de")),.95); l=bpy.data.lights.new("s","SUN"); l.energy=3.1; l.angle=.02; l.color=(1,.86,.68); o=bpy.data.objects.new("s",l); o.rotation_euler=(math.radians(52),0,math.radians(-38)); sc.collection.objects.link(o)
    else: monde("060b1a",("e08a58",(.035,"9a6a72"),(.12,"33497a"),(.3,"14234a")),.42)
    r.resolution_y=int(W*.6); camera((0,-46,1.75),(0,0,1.75),44,.188)
elif VUE=="foyer": monde("c9d4e2",("e9e2d4",(.3,"d5dce6")),.5); r.resolution_y=int(W*.5); camera((.9,-5.4,1.6),(.35,7,1.6),25,.045); sc.view_settings.exposure=-.35
else:  # vue d'une salle, porte levée
    n=VUE.split("_")[1]; cx,w=POS[n]; monde("0a1226",("2a3a63",(.3,"14234a")),.35)
    r.resolution_y=int(W*.5); camera((cx+(.5 if n!="cafe" else .9),-2.6 if n!="cafe" else -3.4,1.62),(cx-.1,5,1.5),27 if n!="cafe" else 31)
c=sc.cycles; c.device="CPU"; c.samples=S; c.use_adaptive_sampling=True; c.adaptive_threshold=.03; c.use_denoising=True; c.max_bounces=7; c.transmission_bounces=6; c.caustics_reflective=False; c.caustics_refractive=False; c.sample_clamp_indirect=4
sc.view_settings.view_transform="AgX"; 
try: sc.view_settings.look="AgX - Medium High Contrast"
except Exception as e: print(e)
sc.view_settings.exposure=.25 if VUE=="foyer" else .1 if JOUR else .55 if VUE.startswith("facade") else .8
if len(sys.argv)>5: a,b_=map(float,sys.argv[5].split(",")); r.use_border=True; r.use_crop_to_border=False; r.border_min_x=0; r.border_max_x=1; r.border_min_y=a; r.border_max_y=b_
r.filepath=OUT; r.image_settings.file_format="PNG"; bpy.ops.render.render(write_still=True)
