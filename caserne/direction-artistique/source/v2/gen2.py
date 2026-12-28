"""Maquettes, version 2 : les portes. Données fictives."""
import sys; sys.argv=["x"]
import re, json, os
src=open("/home/claude/planche/gen.py").read(); exec(src[:src.index("# ================================================================= 1. IMMERSIVE")].replace('OUT="/tmp/da/project"','OUT="/tmp/v2/project"'))
W_,TOT=1600,25.7; H=5.0
BA={"infirmiers":(4.0,.58),"medecins":(4.0,.5),"cafe":(6.4,.76),"autres":(4.0,.5),"formation":(4.0,.035)}
FO=36*40/(TOT+.7)/36*W_; 
def bx(k):  # rectangle d'une baie dans l'image 1600x1000 (rideau à y=.2)
    x=-TOT/2
    for n,(w,_) in BA.items():
        x+=.55
        if n==k: break
        x+=w
    w=BA[k][0]; q=FO/40.2; X=lambda m:800+m*q; hz=500+.088*W_; Y=lambda z:hz-(z-1.75)*q; return X(x),Y(H),w*q,H*q
def rect_porte(): q=36*17/14.0/36*W_/17.2; cx=800-.17*W_; hz=500+.084*W_; return cx-3.2*q,hz-(H-1.7)*q,6.4*q,H*q
def rect_mob(): q=36*19/7.5/36*780/19.2; h=int(780*2.164); return 390-3.2*q,h/2+.17*780-(H-1.7)*q,6.4*q,H*q
F="family=Figtree:wght@400..900"
def coul(j): return dict(f="#EDF0F4",p="#FFFFFF",q="#E9EDF3",t="#0B1730",d="#4C5A75",l="#D2D9E4",a="#D9791A",c="#F4F6F9") if j else dict(f="#071126",p="#0C1933",q="#152547",t="#F6F1E6",d="#A9B5CC",l="#22345A",a="#FFB866",c="#11203F")
def base(j):
    v=coul(j); return VH+f'''.r{{background:{v["f"]};color:{v["t"]};font:400 16px/1.5 Figtree,sans-serif}}h1,h2{{font-weight:800;line-height:1.08;letter-spacing:-.01em}}.maj{{text-transform:uppercase;font-weight:800;letter-spacing:.01em;line-height:1.08}}
.btn{{background:#B5161E;color:#fff;border-radius:5px;padding:14px 20px;font-weight:700;text-align:center;min-height:52px;font-size:17px}}.sec{{border:1.5px solid #FBE0A0;color:#FBE0A0;border-radius:5px;padding:13px 18px;font-weight:700;min-height:52px;text-align:center}}
.lum{{width:9px;height:9px;border-radius:50%;background:{v["a"]};box-shadow:0 0 10px 3px {v["a"]}70;flex:none;display:inline-block}}.lum.non{{background:none;box-shadow:none;border:1.5px solid currentColor}}.ok{{color:{"#7FB2FF" if not j else "#1F5FBF"};vertical-align:-2px;margin-left:5px}}
.av{{width:38px;height:38px;border-radius:50%;display:grid;place-items:center;font-size:13.5px;font-weight:700;color:#fff;flex:none}}.av.m{{background:#7C3A30}}.av.i{{background:#2C6A6B}}.av.p{{background:#5D5A2C}}.av.v{{background:#44608C}}.av.y{{background:#74508A}}
.msg{{display:flex;gap:13px}}.ent{{display:flex;align-items:baseline;flex-wrap:wrap;gap:0 9px;font-size:14px;color:{v["d"]}}}.ent b{{color:{v["t"]};font-size:16.5px;font-weight:700}}.ent .ok{{margin:0 -2px 0 -4px;align-self:center}}.txt{{font-size:16.5px;line-height:1.48}}
.compo{{display:flex;background:{v["c"]};border:1px solid {v["l"]};border-radius:9px;padding:6px 6px 6px 17px;align-items:center}}.compo input{{flex:1;background:none;border:0;height:46px;font-size:16.5px;min-width:0}}.compo input::placeholder{{color:{v["d"]};opacity:1}}.env{{width:46px;height:46px;border-radius:6px;background:#B5161E;color:#fff;display:grid;place-items:center}}
.scene{{position:absolute;inset:0;transition:transform .95s cubic-bezier(.5,0,.3,1),opacity .5s .5s}}.ecran{{position:absolute;inset:0;animation:entre .55s ease-out}}@keyframes entre{{from{{opacity:0}}}}
.rideau{{position:absolute;left:0;right:0;top:0;transition:transform 1.25s cubic-bezier(.35,.05,.25,1)}}.monte{{transform:translateY(-101%)}}.lames{{background-image:url({{IMG:lames}});background-size:100% auto;background-position:50% 0}}'''
def pr(n): return "Personne" if not n else f"{n} présent"+("s" if n>1 else "")
COURT={"cafe":"Le Café du SSSM","infirmiers":"Infirmiers","medecins":"Médecins","autres":"Autres professions","formation":"Formation"}
RAIL=["cafe","infirmiers","medecins","autres","formation"]
def logique(init):
    return '''class Component extends DCLogic {
constructor(p){super(p);this.state={e:"%s",m:"",z:"",s:"cafe"}}
calme(){return typeof matchMedia!=="undefined"&&matchMedia("(prefers-reduced-motion: reduce)").matches}
componentWillUnmount(){clearTimeout(this.t);clearTimeout(this.u)}
va(e,s){clearTimeout(this.t);clearTimeout(this.u);this.setState({e:e,m:"",z:"",s:s||this.state.s})}
entrer(){if(this.calme())return this.va("portes");this.setState({m:"hall"});this.t=setTimeout(()=>this.setState({z:"hall"}),1050);this.u=setTimeout(()=>this.va("portes"),1950)}
ouvrir(s){if(this.calme())return this.va("salon",s);this.setState({m:s});this.t=setTimeout(()=>this.setState({z:s}),850);this.u=setTimeout(()=>this.va("salon",s),1750)}
renderVals(){const S=this.state,o={accueil:S.e==="accueil",portes:S.e==="portes",salon:S.e==="salon",entrer:()=>this.entrer(),retour:()=>this.va("portes"),sortir:()=>this.va("accueil"),m_hall:S.m==="hall"?"monte":"",f_hall:S.m==="hall"?"fond":"",z_hall:S.z==="hall"?"z-hall":"",zoom:S.z?"z-"+S.z:""};
for(const k of ["cafe","infirmiers","medecins","autres","formation"]){o["o_"+k]=()=>this.ouvrir(k);o["s_"+k]=()=>this.va("salon",k);o["m_"+k]=S.m===k?"monte":"";o["ici_"+k]=S.s===k;o["on_"+k]=S.s===k?"on":""}return o}
}''' % init
def page2(f,titre,w,h,css,html,init):
    B.clear() if False else None
    page(f,titre,w,h,css,html,F); q=f"{OUT}/{f}.dc.html"; s=open(q).read(); i=s.index("class Component extends DCLogic"); j=s.index("</script>",i); open(q,"w").write(s[:i]+logique(init)+"\n"+s[j:])
SI=lambda c,x:f'<sc-if value="{{{{ {c} }}}}" hint-placeholder-val="{{{{ true }}}}">{x}</sc-if>'
CONV={"cafe":MSG,"infirmiers":[("Luciole","20:48","Quelqu’un a déjà réorganisé son sac de l’avant par ordre d’utilisation ?"),("Pimprenelle","20:52","Oui, et je ne reviendrais pas en arrière. Je vous montre la liste demain.")],"medecins":[("Docteur Sirocco","20:31","Qui participe au congrès de printemps ?"),("Grand Duc","20:40","J’y serai. On se retrouve au café après la première session.")],"autres":[("Galénique","19:58","Bienvenue aux nouveaux. Ici, tout le monde a sa place à la table."),("Tisane","20:03","Merci ! Je m’installe.")],"formation":[("Véto des cimes","18:20","Je cherche un bon support sur le travail en équipe pluriprofessionnelle.")]}
def filde(k): return "".join(f'<div class="msg">{av(n)}<div><p class="ent"><b>{n}</b>{OK}<span>{GD[n][1]}</span><time>{t}</time></p><p class="txt">{x}</p></div></div>' for n,t,x in CONV[k])
def style_fond(cls,im,ech,w=1600,x=0,y=0): return f".{cls}{{background-image:url({{IMG:{im}}});background-size:{w*ech:.1f}px auto;background-position:{-x*ech:.1f}px {-y*ech:.1f}px}}"
# ------------------------------------------------------------------ Ordinateur
def ordi(f,titre,init,j=0):
    e=.9; v=coul(j); css=base(j); px,py,pw,ph=rect_porte()
    css+=f'''.hall{{position:absolute;inset:0;overflow:hidden;background:#050C1E}}.fd{{position:absolute;inset:0;background-size:1440px 900px}}.o0{{background-image:url({{IMG:w_ouverte}})}}.o1{{background-image:url({{IMG:w_trou}});transition:opacity 1.2s}}.fond{{opacity:0}}.cadre{{position:absolute;overflow:hidden}}
.sur{{position:absolute;left:0;right:0;top:27%;text-align:center;color:#fff;text-shadow:0 2px 14px rgba(30,0,0,.6)}}.sur .maj{{font-size:58px;display:block}}.sur em{{display:block;font-style:normal;color:#FBE0A0;font-weight:800;font-size:29px;margin-top:20px}}
.pan{{position:absolute;right:0;top:0;bottom:0;width:496px;background:#071126;padding:58px 56px 0;display:flex;flex-direction:column;color:#F6F1E6}}.pan h1{{font-size:46px;margin:62px 0 14px}}.pan .p{{font-size:19px;line-height:1.42;color:#D3DAE8}}.pan img{{width:78px;margin-bottom:20px}}.form{{display:grid;gap:14px;margin-top:30px}}.form h2{{display:none}}.form label{{display:grid;gap:6px;font-weight:700;font-size:15px}}.form input{{height:50px;border-radius:5px;border:1px solid #6B7BA0;background:#0F1D3B;padding:0 14px;font-size:16.5px;font-weight:400}}.sous{{display:flex;justify-content:space-between;font-size:15.5px}}.pan .av2{{margin-top:auto;padding-bottom:26px;font-size:14px;color:#A9B5CC}}
.haut{{position:absolute;left:0;right:0;top:0;height:76px;background:#071126;display:flex;align-items:center;gap:14px;padding:0 40px;color:#F6F1E6;font-size:17px}}.haut b{{font-size:20px;font-weight:800}}.haut span.x{{color:#D3DAE8}}.haut button{{margin-left:auto;min-height:44px;font-weight:700;text-decoration:underline}}
.baie{{position:absolute;overflow:hidden;padding:0;display:block;color:#fff}}.baie .nm{{position:absolute;left:8px;right:8px;text-align:center;text-shadow:0 1px 8px rgba(30,0,0,.75);line-height:1.25}}.nm .maj{{display:block;font-size:21px}}.nm span.q{{font-size:15px;font-weight:600;display:inline-flex;gap:8px;align-items:center;margin-top:4px}}.nm em{{display:block;font-style:normal;font-weight:700;font-size:14.5px;color:#FBE0A0}}.b-cafe .maj{{font-size:27px}}.baie:focus-visible{{outline:4px solid #FBE0A0;outline-offset:-4px}}.baie:hover .rideau{{transform:translateY(-7%)}}.baie:hover .rideau.monte{{transform:translateY(-101%)}}
.z-hall{{transform:scale(2.6);opacity:0;transform-origin:{(px+pw/2)*e:.0f}px {(py+ph*.6)*e:.0f}px}}'''
    css+=style_fond("d-hall","w_ferme",e,1600,px,py)
    hall=f'''<div class="ecran"><div class="hall"><div class="scene {{{{z_hall}}}}"><div class="fd o0"></div><div class="fd o1 {{{{f_hall}}}}"></div><div class="cadre" style="left:{px*e:.1f}px;top:{py*e:.1f}px;width:{pw*e:.1f}px;height:{ph*.962*e:.1f}px"><div class="rideau d-hall {{{{m_hall}}}}" style="height:{ph*.962*e:.1f}px"><p class="sur"><span class="maj">Vos collègues<br>sont là.</span><em>23 en ce moment</em></p></div></div></div><section class="pan"><h1>Connexion</h1><p class="p">La Caserne est la communauté privée des personnels de santé des sapeurs-pompiers. Chaque membre est vérifié.</p>{formulaire().replace('<button type="button" class="btn">','<button type="button" class="btn" onClick="{{entrer}}">')}<p class="av2">Communauté indépendante, animée par SSSM.FR. Ce n’est pas un service des SDIS.</p></section></div></div>'''
    bs=""
    for k in BA:
        x,y,w,h=bx(k); part=BA[k][1]; hr=h*(1 if k=="formation" else 1-part)*e; n=D[k][4]; css+=style_fond("i-"+k,"w_ouvert",e,1600,x,y)+style_fond("d-"+k,"w_presence",e,1600,x,y)+f".z-{k}{{transform:scale({2.5 if k=='cafe' else 3.4});opacity:0;transform-origin:{(x+w/2)*e:.0f}px {(y+h*.62)*e:.0f}px}}"
        haut={"cafe":6,"formation":84}.get(k,hr/2-42)
        nom=COURT[k].replace("Autres professions","Autres<br>professions") if k=="autres" else COURT[k]
        if k=="autres": haut-=12
        bs+=f'<button type="button" class="baie b-{k} i-{k}" style="left:{x*e:.1f}px;top:{y*e:.1f}px;width:{w*e:.1f}px;height:{h*e:.1f}px" aria-label="{D[k][1]}, {pr(n)}{f", {NL[k]} non lus" if k in NL else ""}" onClick="{{{{o_{k}}}}}"><span class="rideau d-{k} {{{{m_{k}}}}}" style="height:{hr:.1f}px"><span class="nm" style="top:{haut:.0f}px"><span class="maj">{nom}</span><span class="q"><span class="lum{"" if n else " non"}"></span>{pr(n)}</span>{f"<em>{NL[k]} non lus</em>" if k in NL else ""}</span></span></button>'
    css+=".f0{background-image:url({IMG:w_presence})}"
    portes=f'''<div class="ecran"><div class="hall"><div class="scene {{{{zoom}}}}"><div class="fd f0"></div>{bs}</div><header class="haut"><img src="{img("logo")}" alt="SSSM.fr" style="width:50px"><b>Bonsoir, Noctambule</b><span class="x">18 collègues derrière les portes</span><button type="button">Mon compte</button></header></div></div>'''
    # Salon
    css+=f'''.rail{{position:absolute;inset:0 auto 0 0;width:300px;background:{v["p"]};border-right:1px solid {v["l"]};padding:18px 14px;display:flex;flex-direction:column;gap:3px}}.fac{{display:flex;gap:12px;align-items:center;padding:4px 8px 14px;font-weight:800;font-size:19px;width:100%}}.fac img{{width:44px}}.fac small{{display:block;font-size:14px;font-weight:600;color:{v["d"]};text-decoration:underline}}
.sal{{display:grid;grid-template-columns:74px 1fr auto;gap:14px;align-items:center;width:100%;padding:8px;border-radius:8px;min-height:86px}}.sal.on{{background:{v["q"]}}}.vig{{width:74px;height:70px;border-radius:4px}}.sal b{{display:block;font-weight:700;font-size:16.5px;line-height:1.25}}.sal .e{{font-size:14.5px;color:{v["d"]};display:flex;gap:8px;align-items:center;margin-top:3px}}.nl{{background:#B5161E;color:#fff;border-radius:99px;font-size:13px;font-weight:700;min-width:26px;text-align:center;padding:2px 7px}}.moi{{margin-top:auto;border-top:1px solid {v["l"]};padding:14px 8px 0;display:flex;gap:11px;align-items:center;font-size:15px;line-height:1.3}}.moi span.e{{display:block;color:{v["d"]};font-size:14px}}.moi button{{margin-left:auto;text-decoration:underline;min-height:44px}}
.co{{position:absolute;inset:0 276px 0 300px;display:flex;flex-direction:column}}.lev{{height:74px;flex:none;display:flex;align-items:center;justify-content:space-between;padding:0 32px;color:#fff;box-shadow:0 7px 0 #14060A,0 14px 26px rgba(0,0,0,.55);position:relative;z-index:2;background-position:50% 14%}}.lev h1{{font-size:29px;text-shadow:0 1px 9px rgba(30,0,0,.8)}}.lev p{{font-size:16px;font-weight:600;text-shadow:0 1px 8px rgba(30,0,0,.9)}}.vue{{height:226px;flex:none;background-size:cover;background-position:50% 56%;position:relative}}.vue:after{{content:"";position:absolute;inset:0;background:linear-gradient(0deg,{v["f"]} 0,{v["f"]}00 26%)}}
.fil{{flex:1;padding:6px 32px 0;display:flex;flex-direction:column;justify-content:flex-end;gap:14px;overflow:hidden}}.co .compo{{margin:16px 32px 22px}}.pres{{position:absolute;inset:0 0 0 auto;width:276px;background:{v["p"]};border-left:1px solid {v["l"]};padding:26px 22px}}.pres h2{{font-size:18px;margin-bottom:14px}}.pres li{{display:flex;gap:12px;align-items:center;min-height:55px;line-height:1.3}}.pres li b{{font-weight:700;font-size:15.5px}}.pres li span:not(.av){{display:block;font-size:14px;color:{v["d"]}}}'''
    rail=""
    for k in RAIL:
        x,y,w,h=bx(k); r=74/w; css+=style_fond("g-"+k,"w_presence",r,1600,x,y+h*r*0+ (h-70/r)*.62)+f".v-{k}{{background-image:url({{IMG:w_{k}}})}}"; n=D[k][4]
        rail+=f'<button type="button" class="sal {{{{on_{k}}}}}" onClick="{{{{s_{k}}}}}"><span class="vig g-{k}"></span><span><b>{COURT[k]}</b><span class="e"><span class="lum{"" if n else " non"}"></span>{pr(n)}</span></span>{f"<span class=\"nl\" aria-label=\"{NL[k]} non lus\">{NL[k]}</span>" if k in NL else ""}</button>'
    PRS={"cafe":G,"infirmiers":[G[1],G[2]],"medecins":[G[0],G[6]],"autres":[G[3],G[4],G[5]],"formation":[]}
    co=""
    for k in RAIL:
        g=PRS[k]; li="".join(f'<li>{av(n)}<div><b>{n}</b>{OK}<span>{m}{", de garde" if s=="De garde" else ""}</span></div></li>' for n,m,c,s in g)
        co+=SI("ici_"+k,f'<div class="ecran"><main class="co"><header class="lev lames"><h1 class="maj">{COURT[k]}</h1><p>{D[k][3]}</p></header><div class="vue v-{k}"></div><div class="fil">{filde(k)}</div>{composer(COURT[k])}</main><aside class="pres"><h2>{f"{D[k][4]} dans ce salon" if g else "Personne pour l’instant"}</h2><ul>{li}</ul></aside></div>')
    salon=f'''<div class="ecran">{co}<nav class="rail" aria-label="Salons"><button type="button" class="fac" onClick="{{{{retour}}}}"><img src="{img("logo")}" alt=""><span>La Caserne<small>Voir les portes</small></span></button>{rail}<div class="moi">{av("Noctambule")}<span>Noctambule<span class="e">De garde</span></span><button type="button">Mon compte</button></div></nav></div>'''
    page2(f,titre,1440,900,css,SI("accueil",hall)+SI("portes",portes)+SI("salon",salon),init)
# ------------------------------------------------------------------ Téléphone
def tel(f,titre,init):
    v=coul(0); css=base(0); px,py,pw,ph=rect_mob(); e=.5
    css+=f'''.hall{{position:absolute;inset:0;overflow:hidden;background:#050C1E}}.fd{{position:absolute;inset:0;background-size:390px 844px}}.o0{{background-image:url({{IMG:w_mouverte}})}}.o1{{background-image:url({{IMG:w_mtrou}});transition:opacity 1.2s}}.fond{{opacity:0}}.cadre{{position:absolute;overflow:hidden}}.sur{{position:absolute;left:0;right:0;top:25%;text-align:center;color:#fff;text-shadow:0 2px 12px rgba(30,0,0,.7)}}.sur .maj{{font-size:34px;display:block}}.sur em{{display:block;font-style:normal;color:#FBE0A0;font-weight:800;font-size:20px;margin-top:12px}}
.tt{{position:absolute;left:24px;right:24px;top:34px;text-align:center}}.tt p{{font-size:18.5px;font-weight:600;line-height:1.38;color:#F6F1E6}}.bas{{position:absolute;left:24px;right:24px;bottom:24px;display:grid;gap:11px}}.bas .sec{{background:#071126}}.z-hall{{transform:scale(2.2);opacity:0;transform-origin:50% 62%}}'''
    css+=style_fond("d-hall","w_mferme",e,780,px,py)
    hall=f'''<div class="ecran"><div class="hall"><div class="scene {{{{z_hall}}}}"><div class="fd o0"></div><div class="fd o1 {{{{f_hall}}}}"></div><div class="cadre" style="left:{px*e:.1f}px;top:{py*e:.1f}px;width:{pw*e:.1f}px;height:{ph*.962*e:.1f}px"><div class="rideau d-hall {{{{m_hall}}}}" style="height:{ph*.962*e:.1f}px"><p class="sur"><span class="maj">Vos collègues<br>sont là.</span><em>23 en ce moment</em></p></div></div></div><div class="tt"><h1 class="vh">La Caserne</h1><p>La communauté privée des personnels de santé des sapeurs-pompiers</p></div><div class="bas"><button type="button" class="btn" onClick="{{{{entrer}}}}">Se connecter</button><button type="button" class="sec">Demander l’accès</button></div></div></div>'''
    css+=f'''.lst{{position:absolute;inset:0;padding:18px 16px;display:grid;gap:10px;align-content:start}}.lst header{{display:flex;gap:12px;align-items:center;height:52px}}.lst header img{{width:46px}}.lst h1{{font-size:23px}}.lst header p{{font-size:15px;color:{v["d"]}}}
.ca{{position:relative;height:130px;border-radius:7px;overflow:hidden;width:100%;background-size:cover;background-position:50% 47%;color:#fff;box-shadow:0 0 0 1px #22345A}}.ca.cafe{{height:200px;background-position:50% 70%}}.ca .rideau{{height:56px;box-shadow:0 5px 0 #14060A,0 10px 16px rgba(0,0,0,.6);background-position:50% 14%;display:flex;align-items:center;padding:0 15px;gap:10px}}.ca.cafe .rideau{{height:66px}}.ca.formation{{height:112px}}.ca.formation .rideau{{height:101px}}.ca.formation{{background:#FFB45E;box-shadow:0 0 0 1px #22345A,0 9px 22px -8px #FF9F45}}.ca .maj{{font-size:19.5px;flex:1;text-shadow:0 1px 8px rgba(30,0,0,.9)}}.ca.cafe .maj{{font-size:23px}}.ca .q{{font-size:15px;font-weight:700;display:flex;gap:8px;align-items:center;text-shadow:0 1px 7px rgba(30,0,0,.9)}}.nl{{position:absolute;right:11px;bottom:10px;background:#FBE0A0;color:#1B0A04;border-radius:99px;font-size:14px;font-weight:800;padding:3px 11px}}.formation .nl{{bottom:22px}}'''
    cs=""
    for k in RAIL:
        n=D[k][4]
        if k!="formation": css+=f".v-{k}{{background-image:url({{IMG:w_{k}}})}}"
        cs+=f'<button type="button" class="ca {k} v-{k}" onClick="{{{{o_{k}}}}}"><span class="rideau lames {{{{m_{k}}}}}"><span class="maj">{COURT[k]}</span><span class="q"><span class="lum{"" if n else " non"}"></span>{pr(n) if n else "Personne"}</span></span>{f"<span class=\"nl\">{NL[k]} non lus</span>" if k in NL else ""}</button>'
    portes=f'''<div class="ecran"><div class="lst"><header><img src="{img("logo")}" alt="SSSM.fr"><div><h1>Bonsoir, Noctambule</h1><p>18 collègues derrière les portes</p></div></header>{cs}</div></div>'''
    css+=f'''.lev{{height:64px;display:flex;align-items:center;gap:8px;padding:0 14px 0 4px;color:#fff;box-shadow:0 6px 0 #14060A,0 12px 20px rgba(0,0,0,.6);position:relative;z-index:2;background-position:50% 14%}}.lev button{{width:48px;height:48px;display:grid;place-items:center}}.lev h1{{font-size:21px;flex:1;text-shadow:0 1px 8px rgba(30,0,0,.9)}}.lev p{{font-weight:700;font-size:15px;display:flex;gap:8px;align-items:center;text-shadow:0 1px 7px rgba(30,0,0,.9)}}.vue{{height:168px;background-size:cover;background-position:50% 60%;position:relative}}.vue:after{{content:"";position:absolute;inset:0;background:linear-gradient(0deg,{v["f"]} 0,{v["f"]}00 30%)}}.fil{{position:absolute;inset:232px 16px 146px;display:flex;flex-direction:column;justify-content:flex-end;gap:13px;overflow:hidden}}.compo{{position:absolute;left:16px;right:16px;bottom:74px}}.bar{{position:absolute;inset:auto 0 0 0;height:62px;background:{v["p"]};border-top:1px solid {v["l"]};display:grid;grid-template-columns:1fr 1fr 1fr}}.bar button{{text-align:center;font-weight:700;font-size:15.5px;color:{v["d"]}}}.bar .act{{color:#fff;box-shadow:inset 0 4px 0 #B5161E}}'''
    css+=".v-formation2{background-image:url({IMG:w_formation})}"
    RT='<svg viewBox="0 0 24 24" width="24" height="24" aria-hidden="true"><path d="M20 12H5M11 6l-6 6 6 6" fill="none" stroke="currentColor" stroke-width="2.4"></path></svg>'
    co=""
    for k in RAIL:
        t=CONV[k][-4:]; f_="".join(f'<div class="msg">{av(n)}<div><p class="ent"><b>{n}</b>{OK}<span>{GD[n][1]}</span><time>{h}</time></p><p class="txt">{x}</p></div></div>' for n,h,x in t)
        co+=SI("ici_"+k,f'<div class="ecran"><header class="lev lames"><button type="button" aria-label="Revenir aux portes" onClick="{{{{retour}}}}">{RT}</button><h1 class="maj">{COURT[k]}</h1><p><span class="lum{"" if D[k][4] else " non"}"></span>{D[k][4]}</p></header><div class="vue v-{k}{"2" if k=="formation" else ""}"></div><main class="fil">{f_}</main>{composer(COURT[k].replace("Le Café du SSSM","Café du SSSM"))}<nav class="bar" aria-label="Sections"><button type="button" onClick="{{{{retour}}}}">Salons</button><button type="button" class="act" aria-current="page">Conversation</button><button type="button">Présents</button></nav></div>')
    page2(f,titre,390,844,css,SI("accueil",hall)+SI("portes",portes)+SI("salon",co),init)
ordi("V2-Accueil","Accueil : cliquez sur Entrer","accueil"); ordi("V2-Portes","Les cinq portes : cliquez pour entrer","portes"); ordi("V2-Salon","Un salon, mode sombre","salon"); ordi("V2-Salon-clair","Un salon, mode clair","salon",1)
tel("V2-Mobile-accueil","Téléphone, accueil","accueil"); tel("V2-Mobile-portes","Téléphone, les cinq portes : touchez pour entrer","portes"); tel("V2-Mobile-salon","Téléphone, un salon","salon")
json.dump(B,open("/tmp/v2/boards.json","w"))
