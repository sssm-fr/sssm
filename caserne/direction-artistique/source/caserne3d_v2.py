"""La Caserne, version 2 : portes rouges, nuit. python3 caserne3d_v2.py VUE sortie.png largeur echantillons [bas,haut]
VUES : facade_presence, facade_ouvert, porte_fermee, porte_ouverte, salle_<nom>"""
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
def casque(x,y,z,c="c9ccd0"):
    m=mat("casque"+c,c,.12,metal=1 if c=="c9ccd0" else .0,coat=.6); sph(x,y,z+.15,.145,m,1.02); bpy.context.object.scale.y=1.18; box(x,y-.19,z+.09,.27,.2,.02,m,.009); box(x,y-.165,z+.13,.2,.02,.07,mat("visiere","3a2c14",.06,metal=.6),.008); box(x,y-.02,z+.2,.035,.3,.115,rouge,.012)
H=5.0; EP=.55; PROF=8.0
BAIES=[("infirmiers",4.0),("medecins",4.0),("cafe",6.4),("autres",4.0),("formation",4.0)]
OUVRE={"infirmiers":.58,"medecins":.5,"cafe":.76,"autres":.5,"formation":.035}   # part levée = présence
tot=sum(w for _,w in BAIES)+EP*6; x=-tot/2; POS={}
for n,w in BAIES: x+=EP; POS[n]=(x+w/2,w); x+=w
crepi=mat("crepi","6b717d",.85,bump=.55,scale=42,var=.12); crepiF=mat("crepiF","4b515d",.85,bump=.5,scale=42,var=.12); platre=mat("platre","a3988a",.85,bump=.15,scale=30,var=.06); sol=mat("solg","77706a",.24,bump=.05,scale=3,var=.18); acier=mat("acier","3a3f49",.45,metal=.6); galva=mat("galva","9aa0a6",.38,metal=1); jaune=mat("jaune","d9a92e",.5); blancp=mat("blancp","e8e4da",.5); porteR=mat("porteR","b3161d",.36,coat=.25,bump=.04,scale=40); joint=mat("jointc","0c0d10",.8); bande=mat("bande","d9d6c4",.3)
def texte(t,x,y,z,sz,m,ex=.02,al="CENTER",ry=0):
    global F
    try: F
    except NameError: F=bpy.data.fonts.load("/tmp/f/titre.ttf")
    c=bpy.data.curves.new("t","FONT"); c.body=t; c.font=F; c.size=sz; c.extrude=ex; c.align_x=al; c.align_y="CENTER"; o=bpy.data.objects.new("t",c); o.location=(x,y,z); o.rotation_euler=(math.pi/2,0,ry); o.data.materials.append(m); sc.collection.objects.link(o); return o
def groupe(g,x,y,rot):
    p=bpy.data.objects.new("g",None); sc.collection.objects.link(p); p.location=(x,y,0); p.rotation_euler=(0,0,rot)
    for o in g: o.parent=p
def veste(x,y,z,rot=0):
    g=[]; bm=mat("vestem","18213a",.8,bump=.25,scale=25)
    def seg(px,pz,w,d,h,m,b): o=box(px,-d/2,pz,w,d,h,m,b); g.append(o); return o
    t=seg(0,z,.5,.2,.78,bm,.08); [seg(s*.31,z+.12,.14,.15,.64,bm,.06) for s in(-1,1)]; seg(0,z+.74,.26,.16,.12,bm,.05)
    seg(0,z+.5,.515,.215,.07,mat("rgb","c3151e",.6),.02); [seg(s*.31,z+.5,.155,.165,.07,M["rgb"],.02) for s in(-1,1)]; seg(0,z+.14,.515,.215,.05,bande,.02); [seg(s*.31,z+.2,.155,.165,.045,bande,.02) for s in(-1,1)]
    groupe(g,x,y,rot)
def vestiaire(x,y,rot,n,pas=.72):   # patères, vestes et casques : le mur de toutes les casernes
    g=[box((n-1)*pas/2,-.05,1.98,n*pas+.1,.06,.09,noyer,.01),box((n-1)*pas/2,-.3,2.32,n*pas+.1,.32,.04,noyer,.008)]; groupe(g,x,y,rot)
    c,s_=math.cos(rot),math.sin(rot)
    for i in range(n):
        dx=i*pas; veste(x+c*dx+s_*.06,y+s_*dx-c*.06,1.05,rot); casque(x+c*dx+s_*.17,y+s_*dx-c*.17,2.36,["c9ccd0","c9ccd0","d8d2c4"][i%3])
def tuyau(x,y,z,rot=0,m=None):   # tuyau roulé sur son support
    for i in range(6):
        bpy.ops.mesh.primitive_torus_add(major_radius=.1+i*.052,minor_radius=.026,location=(x,y,z),rotation=(math.pi/2,0,rot),major_segments=64,minor_segments=10); bpy.context.object.data.materials.append(m or mat("tuy","b9a57a",.75,bump=.2,scale=80)); bpy.ops.object.shade_smooth()
def extincteur(x,y): cyl(x,y,.12,.085,.5,rouge,seg=28); sph(x,y,.62,.085,rouge,.6); cyl(x,y,.64,.03,.1,noir,seg=14); box(x,y-.06,.72,.05,.14,.03,noir,.006)
def sac(x,y,z,c="b5121b"): box(x,y,z,.42,.26,.4,mat("sac"+c,c,.7,bump=.2,scale=60),.07); box(x,y-.012,z+.17,.425,.27,.045,bande,.012); box(x,y-.03,z+.02,.3,.06,.13,mat("sac"+c,c,.7),.03)
def lampe_ind(x,y,z,m=None,r=.27): cyl(x,y,z+.2,.008,H-z,noir,seg=8); cyl(x,y,z,r,.2,m or acier,r2=r*.28); cyl(x,y,z-.004,r*.86,.006,amp); 
def coque(cx,w,bas,haut=None):
    haut=haut or platre
    box(cx,PROF,0,w+EP,.2,H+.5,haut,0); box(cx,PROF-.03,0,w,.04,1.3,bas,0)
    for s in(-1,1): box(cx+s*(w/2+.06),.35,0,.12,PROF,H+.5,haut,0); box(cx+s*(w/2-.015),.4,0,.03,PROF-.4,1.3,bas,0); box(cx+s*(w/2-.02),.4,1.3,.035,PROF-.4,.05,noyer,0); box(cx+s*(w/2-.05),.32,0,.09,.12,H,galva,.004)
    box(cx,PROF-.045,1.3,w,.05,.05,noyer,0); box(cx,0,-.06,w,PROF,.06,sol,0); box(cx,.35,H+.35,w,PROF,.1,mat("plaf","2a2826",.8),0)
    for i in range(4): yy=1.6+i*1.9; box(cx,yy,H-.02,w,.16,.03,acier,.004); box(cx,yy+.065,H,w,.03,.22,acier,.002); box(cx,yy,H+.2,w,.16,.03,acier,.004)
    for s in(-1,1): box(cx+s*(w/2-.45),.5,.001,.09,PROF-1.6,.002,jaune,0)
    cyl2=cyl(cx-w/2+.55,0,H-.5,.17,1,galva); cyl2.scale=(1,1,PROF-.8); cyl2.rotation_euler=(math.pi/2,0,0); cyl2.location=(cx-w/2+.55,PROF/2+.4,H-.42)
def table(x,y,l,p,m): box(x,y-p/2,.72,l,p,.07,m,.015); [box(x+a,y-p*.32,0,.09,p*.64,.72,anth,.01) for a in(-l*.41,l*.41)]
C1="ffe3c2"; C2="ffd3a0"
def interieurs(seul=None):
    def oui(n): return seul in(None,n)
    if oui("cafe"):
        cx,w=POS["cafe"]; coque(cx,w,mat("bas_cafe","5a1318",.4,coat=.3),mat("briq","8d7460",.85,bump=.3,scale=26,var=.12))
        box(cx-.3,5.6,0,4.7,.7,1.08,noyer,.02); box(cx-.3,5.48,1.08,4.95,.94,.06,noyerH,.012); box(cx-.3,5.57,.12,4.6,.03,.03,ledC,0); [tabouret(cx-2.3+i*.8,5.1,cuir) for i in range(6)]
        etagere(cx-.3,7.55,1.55,4.7,1.65,3,noyer,livres=False,cols=4)
        for j in range(3):
            box(cx-.3,7.56,1.55+.55*(j+1)-.03,4.5,.02,.02,ledC,0)
            for i in range(26):
                if random.random()<.8:
                    px=cx-2.52+i*.178; pz=1.585+.55*j; (tasse(px,7.65,pz,random.choice(["ddd8cf","22304f","9c2a24","b9ad9a"])) if random.random()<.75 else cyl(px,7.68,pz,.038,random.uniform(.2,.32),mat("bout"+str(i%3),["3a2a18","25412f","6b4a22"][i%3],.12),seg=16))
        [casque(cx-2.1+i*.9,7.7,3.24,["c9ccd0","d8d2c4"][i%2]) for i in range(5)]; box(cx+1.3,5.7,1.14,.75,.45,.42,mat("inox","b9bcc0",.22,metal=1),.03); box(cx+1.3,5.68,1.24,.6,.03,.12,noir,.01)
        table(cx-.35,2.9,4.0,1.0,noyerH); [(chaise(cx-1.85+i*1.0,2.05,cuir if i%2 else nuit,rot=math.pi+random.uniform(-.3,.3)),chaise(cx-1.85+i*1.0,3.75,nuit if i%2 else cuir,rot=random.uniform(-.3,.3))) for i in range(4)]
        for a,c in((-1.6,"ddd8cf"),(-.9,"9c2a24"),(-.2,"22304f"),(.5,"ddd8cf"),(1.1,"b9ad9a")): tasse(cx+a,2.75+random.uniform(0,.35),.79,c)
        cyl(cx-.5,2.9,.79,.17,.05,boisC); [sph(cx-.57+i*.07,2.88+.05*(i%2),.87,.045,mat("croi","b9772f",.6),.7) for i in range(3)]
        for i in range(4): lampe_ind(cx-1.8+i*.97,2.9,2.55,laiton if i%2 else acier)
        for i in range(3): suspension(cx-1.6+i*1.3,5.75,2.7,None,.11,haut=H,boule=True)
        px=cx+2.35; cyl(px,4.2,0,.048,H+.4,mat("perche","d3ad68",.1,metal=1),seg=48); cyl(px,4.2,0,.5,.05,cuir,seg=56); bpy.ops.mesh.primitive_torus_add(major_radius=.62,minor_radius=.04,location=(px,4.2,H-.04),major_segments=80); bpy.context.object.data.materials.append(laiton); cyl(px,4.2,H-.03,.6,.02,ledC,seg=60)
        vestiaire(cx-w/2+.04,5.0,-math.pi/2,5); tuyau(cx+w/2-.05,2.4,2.1,math.pi/2); extincteur(cx+w/2-.2,3.0); [cadre(cx+2.55,7.92,1.7+i*.8,.55,.65,["d8cdb8","9fb0c4"][i]) for i in range(2)]
        area(cx,3.2,4.7,4.6,3.6,330*K,C1); area(cx,6.6,4.2,4.4,.6,95*K,C2); [area(cx-1.8+i*.97,2.9,2.5,.2,.2,16*K,"ffd49a") for i in range(4)]
    def salon(n,bas,haut,fond):
        cx,w=POS[n]; coque(cx,w,bas,haut); fond(cx,w); area(cx,3.0,4.7,2.8,3.4,215*K,C1); area(cx,6.6,4.3,3,.6,60*K,C2); return cx,w
    # Médecins et Infirmiers : même mobilier, même dignité ; la lumière et le fond changent
    def duo(cx): 
        box(cx,2.3,.002,3.0,2.7,.02,mat("tapis","24304e",.95,bump=.3,scale=150),0); fauteuil(cx-.95,3.6,cuir,rot=-.45); fauteuil(cx+.95,3.6,cuir,rot=.45); cyl(cx,2.95,.38,.42,.04,noyerH); cyl(cx,2.95,0,.03,.38,laiton); tasse(cx-.14,2.9,.42); tasse(cx+.16,3.02,.42,"9c2a24")
        [lampe_ind(cx+a,3.0,2.6) for a in(-.6,.6)]
    if oui("medecins"):
        def f(cx,w): etagere(cx-.45,7.4,.15,2.9,3.3,6,noyer,cols=2); [box(cx-.45,7.38,.15+.55*(j+1)-.03,2.75,.02,.018,ledC,0) for j in range(6)]; [sac(cx+1.5,7.3,z) for z in(.75,)]; box(cx+1.5,7.2,.0,.6,.6,.72,noyer,.01)
        cx,w=salon("medecins",mat("bas_med","1d2b4c",.4,coat=.3),mat("ht_med","6d5a48",.85,bump=.15,scale=30),f); duo(cx); vestiaire(cx-w/2+.04,6.3,-math.pi/2,4)
    if oui("infirmiers"):
        def f(cx,w):
            for i in range(24): box(cx-w/2+.1+i*(w-.2)/23,7.86,1.35,.06,.1,2.6,boisC,.004)
            box(cx,7.35,0,3.4,.5,1.0,noyer,.02); box(cx,7.3,1.0,3.5,.6,.05,boisC,.01); [sac(cx-1.25+i*.62,7.4,1.05,["b5121b","1d3a66","b5121b","2f6b6c","1d3a66"][i]) for i in range(5)]; box(cx,7.8,3.95,3.6,.03,.03,ledC,0)
        cx,w=salon("infirmiers",mat("bas_inf","1f5557",.4,coat=.3),mat("ht_inf","9b9484",.85,bump=.15,scale=30),f); duo(cx); vestiaire(cx-w/2+.04,6.3,-math.pi/2,4)
    if oui("autres"):
        def f(cx,w):
            for i,(a,z,q,h,c) in enumerate(((-1.15,1.75,.7,.95,"22304f"),(-.3,2.1,.6,.6,"d8cdb8"),(.45,1.75,.75,.75,"2f6b6c"),(1.3,1.9,.6,.9,"7a2a24"),(-.3,1.45,.6,.55,"b08a4f"))): cadre(cx+a,7.92,z,q,h,c)
            box(cx,7.3,0,3.4,.5,.45,noyer,.02); [box(cx-1.3+i*.65,7.28,.45,.5,.18,.42,[nuit,ocre,petrole,cuir,lin_][i],.07) for i in range(5)]
        cx,w=salon("autres",mat("bas_aut","8a5a1c",.4,coat=.3),mat("ht_aut","b29a72",.85,bump=.15,scale=30),f)
        cyl(cx,3.3,.72,1.1,.06,noyerH); cyl(cx,3.3,0,.35,.72,noyer,r2=.16)
        for i in range(7): t=i*2*math.pi/7+.45; chaise(cx+math.sin(t)*1.42,3.3+math.cos(t)*1.42,[nuit,cuir,petrole,ocre,cuir,nuit,noyer][i],rot=-t)
        for i,c in enumerate(["ddd8cf","2f6b6c","22304f","b9ad9a","9c2a24"]): tasse(cx+math.cos(i*1.25)*.7,3.3+math.sin(i*1.25)*.7,.78,c)
        lampe_ind(cx,3.3,2.45,laiton,.5); area(cx,3.3,2.4,.5,.5,40*K,"ffd49a"); vestiaire(cx-w/2+.04,6.3,-math.pi/2,4)
    if oui("formation"):
        def f(cx,w):
            for i in range(4): box(cx-.1,4.2+i*.95,0,3.3,.95 if i<3 else 1.1,.42*(i+1),boisC,.015); [box(cx-1.35+j*.8+(.12 if i%2 else 0),4.32+i*.95,.42*(i+1),.44,.44,.09,[nuit,ocre,cuir,petrole][(i+j)%4],.04) for j in range(4) if (i*3+j)%5]
            box(cx-.1,7.85,2.35,2.7,.06,1.45,noir,.01); box(cx-.1,7.835,2.4,2.6,.02,1.35,mat("ecran","e8c795",.4,em=1.0),0); [box(cx-1.0+i*.33,7.82,2.62,.2,.02,.15+.11*((i*3)%5),mat("ecr2","5a1a14",.5,em=.15),0) for i in range(6)]
        cx,w=salon("formation",mat("bas_for","2b3447",.4,coat=.3),mat("ht_for","8b8375",.85,bump=.15,scale=30),f); table(cx-.75,2.1,1.7,.7,noyerH); box(cx-.95,2.05,.79,.34,.24,.02,alu,.004); box(cx-.95,2.28,.8,.34,.015,.23,alu,.004); chaise(cx-.85,1.45,nuit,rot=math.pi); [lampe_ind(cx+a,2.6,2.7) for a in(-.75,.75)]
        # mannequin de secourisme posé sur son tapis
        box(cx+.95,1.7,.0,1.0,1.9,.05,mat("tapisb","24477c",.8),.02); box(cx+.95,2.0,.05,.44,.62,.2,mat("manq","d7a98a",.6),.09); sph(cx+.95,2.82,.17,.12,M["manq"]); vestiaire(cx-w/2+.04,6.3,-math.pi/2,3)
def lame_porte(cx,w,part):   # rideau rouge à lames, comme sur l'affiche ; « part » = portion levée
    pas=.155; z0=part*H; n=int((H-z0)/pas)+1; y=.2
    box(cx,y+.05,z0+.03,w,.03,H-z0,porteR,0)
    for i in range(n):
        z=z0+.05+i*pas
        if z+pas<=H+.1:
            o=cyl(cx,0,0,.5,1,porteR,seg=24); o.scale=(.036,.158,w); o.rotation_euler=(0,math.pi/2,0); o.location=(cx,y+.05,z+pas/2); 
    box(cx,y-.01,z0,w,.09,.06,joint,.01)
def applique(x,z):   # la lampe de l'affiche
    box(x,-.42,z,.42,.3,.13,noir,.02); box(x,-.4,z-.012,.36,.24,.02,amp,0); box(x,-.14,z+.03,.1,.14,.08,noir,.01); area(x,-.62,z-.06,.7,.3,165,"ffb566",(math.radians(20),0,0)); area(x,-.3,z-.05,.34,.2,45,"ffb566")
def fenetre(x,z,w,h,mx=2,em=.5):
    box(x,-.03,z,w+.16,.1,h+.16,noir,.01); f=mat("vit%.2f"%em,"ffb765",.08,em=em*.55,var=.6,scale=.7,coat=1); box(x,-.045,z+.08,w,.06,h,f,0); [box(x-w/2+w*i/mx,-.07,z+.08,.05,.05,h,noir,0) for i in range(1,mx)]; box(x,-.07,z+.08+h*.62,w,.05,.05,noir,0)
def batiment(parts):
    L=tot; e=x=-L/2
    for i in range(6):
        px=-L/2+EP/2 if i==0 else POS[BAIES[i-1][0]][0]+POS[BAIES[i-1][0]][1]/2+EP/2; box(px,-.14,0,EP,.6,H+.1,crepi,.02); box(px,-.16,0,EP+.03,.63,.35,crepiF,.02)
    box(0,-.14,H,L+6,.6,1.75,crepi,.02); box(0,-.17,H+.0,L,.05,.07,rouge,.008)
    for s in(-1,1): box(s*(L/2+2.2),-.14,0,4.4,.6,H+.1,crepi,.02); fenetre(s*(L/2+1.25),1.35,1.5,2.1); 
    for n_,(cx,w) in POS.items(): lame_porte(cx,w,parts[n_]); applique(cx,H+.42 if n_!="cafe" else H+.36); box(cx,-.02,-.02,w,.22,.025,galva,.003); parts[n_]<.1 and (box(cx,.75,0,w-.1,.03,.3,mat("rai","ff9f45",.5,em=2.6),0),area(cx,.6,.12,w-.3,.16,(34 if VUE.startswith("porte") else 15)*w/4,"ffa24a",(math.radians(-90),0,0)))
    for i,(n_,(cx,w)) in enumerate(POS.items()): texte(str(i+1),cx-w/2-EP/2,-.165,1.75,.42,blancp,.004)
    texte("LA CASERNE",.45,-.17,H+1.17,.74,mat("lettres","fff1d8",.5,em=1.5),.05)
    lg=bpy.data.images.load("/tmp/logoG.png"); m=bpy.data.materials.new("logo"); m.use_nodes=True; nt=m.node_tree; t=nt.nodes.new("ShaderNodeTexImage"); t.image=lg; t.interpolation="Cubic"; b=nt.nodes["Principled BSDF"]; nt.links.new(t.outputs[0],b.inputs["Base Color"]); nt.links.new(t.outputs[0],b.inputs["Emission Color"]); nt.links.new(t.outputs[1],b.inputs["Alpha"]); b.inputs["Emission Strength"].default_value=.9
    bpy.ops.mesh.primitive_plane_add(size=1.15,location=(-3.05,-.17,H+1.17),rotation=(math.pi/2,0,0)); bpy.context.object.data.materials.append(m)
    zz=H+1.75; nn=int((L+6)/.17)
    for i in range(nn): box(-(L+6)/2+i*.17,.02,zz,.085,.09,1.75,bois,.006)
    box(0,.2,zz,L+6,.2,1.75,noir,0); [fenetre(a,zz+.28,2.2,1.05,3,.42 if k%2 else .3) for k,a in enumerate((-10.6,-5.3,5.3,10.6))]
    box(0,-.6,zz+1.75,L+6.6,9,.2,anth,.02); area(0,-.45,zz+1.7,L,.2,170,"ffcf95")
    tx=-8.2; box(tx,5,0,2.6,2.8,14.5,crepi,.03); box(tx-.8,4.95,8,.12,.1,6.4,rouge,.01); box(tx+.5,4.95,9.2,.4,.12,3.6,mat("vit0.42","ffb765"),.01)
    sx=8.6; cyl(sx,1,zz+1.95,.05,.9,galva); [cyl(sx,1,zz+2.75+i*.17,.34,.07,galva,r2=.3) for i in range(3)]; cyl(sx,1,zz+3.25,.36,.14,galva,r2=.05)   # sirène de toit
    box(0,-42,-.12,150,48.2,.06,mat("asph","1c2027",.16,bump=.3,scale=9,var=.35),0)
    for n_,(cx,w) in POS.items(): [box(cx+s*(w/2-.25),-7,-.058,.1,6.8,.004,mat("ligne","b9b19c",.55),0) for s in(-1,1)]
def monde(haut,bas,force):
    w=bpy.data.worlds.new("w"); sc.world=w; w.use_nodes=True; nt=w.node_tree; bg=nt.nodes["Background"]; tc=nt.nodes.new("ShaderNodeTexCoord"); sp=nt.nodes.new("ShaderNodeSeparateXYZ"); r=nt.nodes.new("ShaderNodeValToRGB"); nt.links.new(tc.outputs["Generated"],sp.inputs[0]); nt.links.new(sp.outputs[2],r.inputs[0]); nt.links.new(r.outputs[0],bg.inputs[0]); bg.inputs[1].default_value=force
    e=r.color_ramp.elements; e[0].position=0; e[0].color=lin(bas[0]); e[1].position=.6; e[1].color=lin(haut)
    for p,c in bas[1:]: q=e.new(p); q.color=lin(c)
def camera(loc,cible,lens,shift=0):
    c=bpy.data.cameras.new("c"); o=bpy.data.objects.new("c",c); sc.collection.objects.link(o); o.location=loc; o.rotation_euler=(Vector(cible)-Vector(loc)).to_track_quat("-Z","Y").to_euler(); c.lens=lens; c.shift_y=shift; sc.camera=o; return c

r=sc.render; r.engine="CYCLES"; r.resolution_percentage=100
nuit_ciel=lambda f: monde("040916",("16305f",(.06,"10244a"),(.25,"091734")),f)
if VUE.startswith("facade"):
    interieurs(); batiment({n:(.985 if OUVERT else OUVRE[n]) for n in POS}); nuit_ciel(.55); area(0,-20,15,40,14,1500,"7f9fe8",(math.radians(50),0,0))
    r.resolution_x=W; r.resolution_y=int(W*.625); camera((0,-40,1.75),(0,0,1.75),36*40/(tot+.7),.088)
elif VUE.startswith("porte"):
    interieurs("cafe"); batiment({**{n:.02 for n in POS},"cafe":.985 if "ouverte" in VUE else .04}); nuit_ciel(.55); area(0,-20,15,40,14,1500,"7f9fe8",(math.radians(50),0,0))
    if "mobile" in VUE: r.resolution_x=W; r.resolution_y=int(W*2.164); c=camera((0,-19,1.7),(0,0,1.7),36*19/7.5,.0); c.sensor_fit="HORIZONTAL"; c.shift_y=.17
    else: r.resolution_x=W; r.resolution_y=int(W*.625); c=camera((0,-17,1.7),(0,0,1.7),36*17/14.0,.084); c.shift_x=.17
else:
    n=VUE.split("_")[1]; interieurs(n); cx,w=POS[n]; nuit_ciel(.4); r.resolution_x=W; r.resolution_y=int(W*.5); camera((cx+(.35 if n!="cafe" else .5),-.2 if n!="cafe" else -.75,1.62),(cx+(.0 if n!="cafe" else -.05),6,1.5),20 if n!="cafe" else 23)
c=sc.cycles; c.device="CPU"; c.samples=S; c.use_adaptive_sampling=True; c.adaptive_threshold=.03; c.use_denoising=True; c.max_bounces=7; c.transmission_bounces=2; c.caustics_reflective=False; c.caustics_refractive=False; c.sample_clamp_indirect=4
sc.view_settings.view_transform="AgX"
try: sc.view_settings.look="AgX - Medium High Contrast"
except Exception as e: print(e)
sc.view_settings.exposure=.5
if len(sys.argv)>5: a,b_=map(float,sys.argv[5].split(",")); r.use_border=True; r.use_crop_to_border=False; r.border_min_x=0; r.border_max_x=1; r.border_min_y=a; r.border_max_y=b_
r.filepath=OUT; r.image_settings.file_format="PNG"; bpy.ops.render.render(write_still=True)
