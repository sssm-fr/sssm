"""Parcours complet dans de vrais navigateurs : inscription, vérification, chat, modération, bannissement, arrêt d'urgence."""
import json, re, time, sys, os, urllib.request
from playwright.sync_api import sync_playwright
B="http://localhost:8787"; C=B+"/caserne/"; O=os.environ.get("CAPTURES"); KO=[]
def sql(q): return json.load(urllib.request.urlopen(urllib.request.Request(B+"/banc/sql",json.dumps({"q":q}).encode(),{"content-type":"application/json"})))
def T(n,ok,d=""):
    print(("ok    " if ok else "ECHEC ")+n+("" if ok else f"  -> {d}")); ok or KO.append(n)
def attendre(f,s=6):
    t=time.time()
    while time.time()-t<s:
        try:
            if f(): return True
        except Exception: pass
        time.sleep(.05)
    return False
with sync_playwright() as p:
    nav=p.chromium.launch(executable_path=os.environ.get("CHROME","/usr/bin/google-chrome")); errs=[]
    def page(**k):
        c=nav.new_context(viewport=k.pop("v",{"width":1280,"height":820}),**k); c.route("https://challenges.cloudflare.com/**",faux_turnstile); g=c.new_page(); g.on("pageerror",lambda e:errs.append(str(e))); g.on("console",lambda m: m.type=="error" and "status of" not in m.text and "INTERNET_DISCONNECTED" not in m.text and errs.append(m.text)); g.goto(C); g.wait_for_timeout(300); return g
    # Doublure de Turnstile : Cloudflare n'est pas joignable depuis le banc
    def faux_turnstile(r): r.fulfill(content_type="text/javascript",body="(()=>{let n=0;const w={};const go=i=>setTimeout(()=>w[i]&&w[i].o.callback('bon-'+crypto.randomUUID()+(++window.__jetons&&'')),350);window.__jetons=0;window.turnstile={render:(z,o)=>{const i='w'+(++n);w[i]={o,z};const d=document.createElement('div');d.className='faux-widget';d.textContent=o.sitekey;z.append(d);go(i);return i},reset:i=>go(i),remove:i=>{w[i]?.z.replaceChildren();delete w[i]}}})()")
    def cap(g,n): O and g.screenshot(path=f"{O}/{n}.png")
    def inscrire(g,code,pseudo,metier):
        g.click(".onglets [data-acces=invitation]"); g.fill("#i-code",code); g.fill("#i-mail",pseudo.lower().replace("é","e")+"@essai.invalid"); g.fill("#i-mdp","motdepasse-long"); g.fill("#i-pseudo",pseudo); g.select_option("#i-metier",metier); g.check("#acces input[type=checkbox]"); g.click("#acces .btn")
    def confirmer(g): g.fill("#f-code","654321"); g.click("#acces .btn"); g.wait_for_selector("text=Choisir un mode de vérification")
    def mfa(g): g.wait_for_selector("#a-code"); g.fill("#a-code","123456"); g.click("#f-mfa .btn"); g.wait_for_selector("text=Journal")
    def rub(g,r): g.click(f"#menu-admin [data-r={r}]"); g.wait_for_function("r=>document.querySelector('#menu-admin [aria-current]')?.dataset.r===r",arg=r); g.wait_for_timeout(350)
    def msg(g,t): g.fill("#texte",t); g.press("#texte","Enter")
    def voit(g,t): return t in g.inner_text("#fil")
    a=page(); T("visiteur : cinq portes, aucun chiffre",a.locator("#portes .porte").count()==5 and a.locator(".compte").count()==0)
    a.goto(C+"#salons"); a.wait_for_timeout(200); T("visiteur : salons fermés",a.is_visible("#e-verrou")); a.goto(C+"#admin"); a.wait_for_timeout(200); T("visiteur : administration fermée",a.is_visible("#e-verrou")); a.goto(C+"#accueil"); a.wait_for_timeout(200)
    T("Turnstile : rien n'est chargé pour un simple visiteur",a.evaluate("typeof window.turnstile")=="undefined")
    a.fill("#c-mail","x@essai.invalid"); T("Turnstile : chargé dès la saisie, avec la bonne clé",attendre(lambda:a.inner_text(".faux-widget").startswith("0x4AAAAAA"))); a.fill("#c-mdp","faux"); a.click("#acces .btn"); T("Turnstile : mauvais mot de passe",attendre(lambda:"incorrect" in a.text_content("#toast")))
    a.evaluate("document.querySelector('#toast').textContent=''"); a.click("#acces .btn"); T("Turnstile : jeton neuf au second essai",attendre(lambda:"incorrect" in a.text_content("#toast")),a.text_content("#toast"))
    inscrire(a,"CAS-FAUX-FAUX-FAUX","Patron","medecin"); T("code mal formé : signalé sans appeler le serveur",attendre(lambda:"mal copié" in a.text_content("#toast")))
    code=sql("select prive.premiere_invitation() c")[0]["c"]
    recus=[] # ce que la page transmet réellement, sans consommer l'invitation
    def noter(r):
        if r.request.method=="POST": recus.append(r.request.post_data_json["data"]["code"]); r.fulfill(status=500,headers={"access-control-allow-origin":"*"},content_type="application/json",body='{"code":500,"error_code":"unexpected_failure","msg":"Database error saving new user"}')
        else: r.continue_()
    a.route("**/auth/v1/signup*",noter)
    for n,t in {"guillemets":f'"{code}"',"espaces":f"    {code}  ","en-tête":f"code_invitation\n{code}","caractère invisible":"\u200b"+code,"JSON":'[{"code_invitation":"'+code+'"}]',"minuscules":code.lower(),"tirets typographiques":code.replace("-","\u2011"),"sans tirets":code.replace("-","")}.items():
        a.evaluate("t=>{const c=document.querySelector('#i-code');c.value='';c.focus();document.execCommand('insertText',false,t)}",t); a.click("#acces .btn"); T("code collé avec "+n,attendre(lambda:a.wait_for_timeout(50) or len(recus)==1) and recus[0]==code,f"{len(recus)} envoi(s), {a.text_content('#toast')}")
        recus.clear(); a.wait_for_function("()=>!document.querySelector('#acces .btn').disabled")
    a.unroute("**/auth/v1/signup*")
    a.fill("#i-code","CAS-0000-0000-0000"); a.click("#acces .btn"); T("invitation fausse refusée",attendre(lambda:"Inscription impossible" in a.text_content("#toast")))
    a.fill("#i-code",f'"{code}"'); a.click("#acces .btn"); a.wait_for_selector("#f-code"); a.click("[data-renvoyer]"); T("Turnstile : renvoi du code protégé",attendre(lambda:"Code renvoyé" in a.text_content("#toast")),a.text_content("#toast")); a.fill("#f-code","000000"); a.click("#acces .btn"); T("mauvais code d'e-mail refusé",attendre(lambda:"incorrect" in a.text_content("#toast"))); confirmer(a); cap(a,"methode")
    sql("select prive.nommer_premier_admin('Patron')"); a.reload(); T("administrateur : La Caserne encore fermée",attendre(lambda:"Vous êtes connecté" in a.inner_text("#acces")))
    a.goto(C+"#salons"); T("arrêt : même l'administrateur ne voit pas les salons",attendre(lambda:"fermée pour le moment" in a.inner_text("#e-verrou")))
    a.click("#e-verrou >> text=Administration"); a.wait_for_selector("#a-code"); a.fill("#a-code","000000"); a.click("#f-mfa .btn"); T("double authentification : mauvais code",attendre(lambda:"Code incorrect" in a.text_content("#toast"))); cap(a,"mfa"); mfa(a)
    rub(a,"reglages"); a.click("[data-a=inscriptions]"); a.wait_for_timeout(300); a.click("[data-a=ouvert]"); a.click("#f-choix .btn"); T("ouverture",attendre(lambda:sql("select ouvert from prive.reglages")[0]["ouvert"]))
    rub(a,"domaines"); a.fill("#d-nom","gmail.com"); a.click("#f-dom .btn"); T("messagerie grand public refusée",attendre(lambda:"grand public" in a.text_content("#toast"))); a.fill("#d-nom","sdis-a.example"); a.click("#f-dom .btn"); a.wait_for_selector("code >> text=sdis-a.example")
    inv=[]; rub(a,"invitations")
    for _ in range(4): a.click("[data-a=inviter]"); a.wait_for_selector("#dlg code"); inv.append(a.inner_text("#dlg code")); a.click("#dlg [data-fermer]"); a.wait_for_timeout(250)
    # Alice : e-mail institutionnel
    b=page(v={"width":390,"height":844},is_mobile=True,has_touch=True); b.click("[data-ouvre=invitation]"); b.fill("#i-code",inv[0]); b.fill("#i-mail","alice@essai.invalid"); b.fill("#i-mdp","court"); b.fill("#i-pseudo","Alice"); b.select_option("#i-metier","infirmier"); b.check("#acces input[type=checkbox]"); b.click("#acces .btn"); T("mot de passe court bloqué",b.locator("#f-code").count()==0); b.fill("#i-mdp","motdepasse-long"); b.click("#acces .btn"); b.wait_for_selector("#f-code"); confirmer(b)
    b.click("#acces .btn"); b.fill("#m-mail","alice@ailleurs.example"); b.click("#acces .btn"); T("domaine non approuvé",attendre(lambda:"non approuvé" in b.text_content("#toast"))); b.fill("#m-mail","alice.a@sdis-a.example"); b.click("#acces .btn"); b.wait_for_selector("#m-code"); b.fill("#m-code","424242"); b.click("#acces .btn"); T("demande en attente",attendre(lambda:"attente de validation" in b.inner_text("#e-verrou"))); cap(b,"attente")
    # Bruno : carte, avec zone noircie et métadonnées retirées
    d=page(); inscrire(d,inv[1],"Bruno","medecin"); d.wait_for_selector("#f-code"); confirmer(d); d.click("input[value=carte]"); d.click("#acces .btn")
    from PIL import Image; im=Image.new("RGB",(900,560),"#dfe6f3"); ex=im.getexif(); ex[0x010e]="GPS secret"; im.save("/tmp/carte.jpg",exif=ex); d.set_input_files("#k-fichier","/tmp/carte.jpg"); d.wait_for_selector("#masquage"); bx=d.locator("#masquage").bounding_box(); d.mouse.move(bx["x"]+20,bx["y"]+20); d.mouse.down(); d.mouse.move(bx["x"]+140,bx["y"]+70); d.mouse.up(); T("zone noircie",d.evaluate("[...document.querySelector('#masquage').getContext('2d').getImageData(100,60,1,1).data].join()")=="0,0,0,255"); cap(d,"carte")
    d.click("#acces .btn"); T("carte envoyée",attendre(lambda:"attente de validation" in d.inner_text("#e-verrou"))); f=json.load(urllib.request.urlopen(B+"/banc/fichier")); T("métadonnées de la photo retirées",f["octets"]>0 and not f["exif"],f)
    rub(a,"demandes"); T("deux demandes",a.locator("#page-admin .rang").count()==2); cap(a,"demandes"); a.click("[data-a=valider]"); a.check("#f-choix input"); a.click("#f-choix .btn"); T("Alice entre sans recharger",attendre(lambda:b.is_visible("#e-salons") and b.locator("#liste-salons .salon").count()==5,8)); 
    a.wait_for_timeout(400); a.click("[data-a=complement]"); a.fill("#f-choix textarea","Photo floue"); a.click("#f-choix .btn"); T("complément affiché au candidat",attendre(lambda:"Photo floue" in d.inner_text("#e-verrou")))
    a.wait_for_timeout(400); a.click("[data-a=carte]"); a.wait_for_selector("#dlg .piece"); T("carte affichée à la personne habilitée",attendre(lambda:a.evaluate("document.querySelector('.piece').naturalWidth")==900)); cap(a,"controle")
    for i in range(4): a.locator("#f-carte input").nth(i).check()
    a.click("#f-carte .btn"); T("Bruno entre",attendre(lambda:d.is_visible("#e-salons"),8)); T("e-mails de décision en file",[x["genre"] for x in sql("select genre from prive.courriels order by id")]==["acceptation","complement","acceptation"]); T("carte à effacer",sql("select count(*) n from prive.fichiers_a_effacer")[0]["n"]==1)
    # Conversation
    b.wait_for_timeout(600); d.wait_for_timeout(600); msg(d,"<img src=x onerror=document.title='XSS'> bonsoir"); T("Alice reçoit en direct",attendre(lambda:voit(b,"bonsoir"))); T("aucune injection",b.locator("#fil img").count()==0 and "XSS" not in b.title())
    b.fill("#texte","je t"); b.locator("#texte").press_sequentially("ape"); T("indicateur de saisie",attendre(lambda:"Alice écrit" in d.inner_text("#saisie-info"))); msg(b,"Bonsoir Bruno"); T("réponse reçue",attendre(lambda:voit(d,"Bonsoir Bruno")))
    m=d.locator("#fil .msg").last; m.hover(); m.locator("[data-rep]").click(); msg(d,"En réponse"); T("citation",attendre(lambda:b.locator("#fil .citation").count()==1)); T("symbole de vérification",d.locator("#fil .vf").count()>=2); cap(d,"chat"); cap(b,"chat-mobile")
    T("présence",attendre(lambda:"2 dans ce salon" in d.inner_text("#gens"),8),d.inner_text("#gens")[:60])
    b.click(".barre [data-vue=salons]"); b.click("#liste-salons .salon:nth-child(2)"); b.wait_for_timeout(500); msg(d,"Message pendant l'absence"); b.click(".barre [data-vue=salons]"); T("non lus dans un autre salon",attendre(lambda:b.locator("#liste-salons .pastille").count()==1))
    b.click("#liste-salons .salon:nth-child(1)"); T("rattrapage au retour",attendre(lambda:voit(b,"pendant l'absence")))
    d.select_option("#mon-statut","garde"); T("statut « De garde » vu par les autres",attendre(lambda:"de garde" in b.text_content("#gens"),8))
    d.context.set_offline(True); d.wait_for_timeout(300); msg(b,"Pendant la coupure"); d.wait_for_timeout(500); d.context.set_offline(False); T("reprise après coupure réseau",attendre(lambda:voit(d,"Pendant la coupure"),25))
    # Filet de sécurité de 20 secondes : le temps réel est coupé côté serveur
    def lus(): return json.load(urllib.request.urlopen(B+"/banc/compteurs")).get("messages",0)
    b.click(".barre [data-vue=salons]"); b.click("#liste-salons .salon:nth-child(1)"); d.click("#texte"); sql("alter table realtime.messages disable trigger annonce")
    msg(b,"Sans temps réel"); b.goto(C+"#accueil"); T("filet : message reçu sans temps réel",attendre(lambda:voit(d,"Sans temps réel"),23))
    d.evaluate("()=>{Object.defineProperty(document,'hidden',{value:true,configurable:true});document.dispatchEvent(new Event('visibilitychange'))}"); d.wait_for_timeout(500); n=lus(); d.wait_for_timeout(22000); T("filet : suspendu si l'onglet est masqué",lus()==n,(n,lus()))
    d.evaluate("()=>{delete document.hidden;document.dispatchEvent(new Event('visibilitychange'))}"); d.wait_for_timeout(800); T("filet : relecture immédiate au retour",lus()==n+1,(n,lus()))
    d.evaluate("()=>{const v=Date.now;window.__v=v;Date.now=()=>v()+301000}"); n=lus(); d.wait_for_timeout(22000); T("filet : suspendu si le salon est inactif",lus()==n,(n,lus())); d.mouse.wheel(0,10); d.wait_for_timeout(800); T("filet : reprise au premier geste",lus()==n+1,(n,lus())); d.evaluate("()=>{Date.now=window.__v}")
    e=page(); e.fill("#c-mail","bruno@essai.invalid"); e.fill("#c-mdp","motdepasse-long"); e.click("#acces .btn"); attendre(lambda:e.is_visible("#e-salons"),8); e.wait_for_timeout(1500); d.goto("about:blank"); e.click("#moi [data-sortir]"); e.wait_for_timeout(800); n=lus(); e.wait_for_timeout(22000); T("filet : arrêté après déconnexion",lus()==n,(n,lus())); e.context.close()
    sql("alter table realtime.messages enable trigger annonce"); b.goto(C+"#salons"); d.goto(C+"#salons"); T("retour du temps réel",attendre(lambda:d.is_visible("#e-salons") and voit(d,"Sans temps réel"),10)); b.wait_for_timeout(900)
    # Droits séparés
    rub(a,"membres"); r=a.locator("#page-admin .rang",has_text="Bruno"); r.locator("[data-droit=moderateur]").check(); a.wait_for_timeout(700); d.wait_for_timeout(900); d.reload(); d.goto(C+"#admin"); mfa(d); T("modérateur : rubriques limitées",[x for x in d.eval_on_selector_all("#menu-admin [data-r]","e=>e.map(x=>x.dataset.r)")]==["apercu","signalements","membres"]); d.click("#menu-admin .menu-lien"); d.wait_for_timeout(700)
    # Chloé, parrainée par Alice ; signalement
    b.click(".barre [data-vue=salons]"); b.click("[data-compte]"); b.click("[data-parrainer]"); b.check("#f-choix input"); b.click("#f-choix .btn"); b.wait_for_selector("#dlg code"); par=b.inner_text("#dlg code"); b.click("#dlg [data-fermer]"); b.click(".barre [data-vue=chat]")
    e=page(); inscrire(e,inv[2],"Chloé","psychologue"); e.wait_for_selector("#f-code"); confirmer(e); e.click("input[value=parrain]"); e.click("#acces .btn"); e.fill("#p-code",par); e.click("#acces .btn"); attendre(lambda:e.is_visible("#e-verrou")); rub(a,"demandes"); T("parrain indiqué",attendre(lambda:"Parrainé par Alice" in a.inner_text("#page-admin"))); a.click("[data-a=valider]"); a.check("#f-choix input"); a.click("#f-choix .btn"); T("Chloé entre",attendre(lambda:e.is_visible("#e-salons") and voit(e,"Bonsoir Bruno"),8))
    msg(e,"Patient de 54 ans, commune de X"); attendre(lambda:voit(b,"54 ans")); m=b.locator("#fil .msg",has_text="54 ans"); m.tap(); m.locator("[data-sig]").tap(); b.click("#f-choix .btn"); T("patient signalé : retiré chez tous",attendre(lambda:not voit(e,"54 ans") and not voit(d,"54 ans"))); d.goto(C+"#admin"); rub(d,"signalements"); T("modérateur voit la copie",attendre(lambda:"54 ans" in d.inner_text("#page-admin"))); cap(d,"signalements"); T("modérateur : pas de bouton de preuve",d.locator("[data-a=preserver]").count()==0)
    rub(a,"signalements"); a.click("[data-a=preserver]"); a.select_option("#f-choix [name=f]","patient"); a.select_option("#f-choix [name=v]","2"); a.fill("#f-choix textarea","incident banc 1"); a.wait_for_timeout(300); cap(a,"preserver"); a.click("#f-choix .btn"); T("administrateur : preuve préservée",attendre(lambda:"Preuve préservée" in a.text_content("#toast")),a.text_content("#toast"))
    d.click("[data-a=retirer]"); T("signalement traité",attendre(lambda:"Tout est traité" in d.inner_text("#page-admin")))
    # Statistiques
    sql("select prive.chaque_minute(); select prive.agreger(prive.jour())"); rub(a,"statistiques"); a.wait_for_selector("text=Quotas gratuits"); T("statistiques",a.locator(".quota").count()==6); O and a.locator("#page-admin").evaluate("e=>e.style.overflow='visible'"); cap(a,"statistiques")
    with a.expect_download() as dl: a.click("[data-a=dossier]")
    csv=open(dl.value.path(),encoding="utf-8-sig").read(); T("dossier partenaires : petits effectifs masqués","moins de 5" in csv and "Alice" not in csv,csv[:200])
    # Bannissement : délai réel de coupure
    idc=sql("select id from public.profils where pseudo='Chloé'")[0]["id"]; ida=sql("select id from public.profils where pseudo='Alice'")[0]["id"]; salon=sql("select id from public.salons where code='cafe'")[0]["id"]; e.evaluate("()=>{const o=fetch;window.__recus=[];window.fetch=async(...a)=>{const r=await o(...a);if(String(a[0]?.url||a[0]).includes('/messages?')){const c=await r.clone().text();window.__recus.push([Date.now(),c])}return r}}")
    lat=[]; fuite=0
    for i in range(20):
        sql(f"update prive.comptes set statut='verifie', motif=null where id='{idc}'"); e.reload(); e.goto(C+"#salons"); 
        if not attendre(lambda:e.is_visible("#e-salons") and e.locator("#fil .msg").count()>0,8): T("retour avant essai",False); break
        e.wait_for_timeout(250); t0=time.time(); sql(f"update prive.comptes set statut='banni', motif='essai' where id='{idc}'; select prive.diffuser('{{}}'::jsonb,'compte','membre:{idc}')"); sql(f"insert into public.messages (salon_id,auteur_id,texte) values ('{salon}','{ida}','APRES-BAN-{i}')")
        ok=attendre(lambda:e.is_visible("#e-verrou"),5); lat.append(time.time()-t0); fuite+= f"APRES-BAN-{i}" in e.content() or not ok
    T("banni : 20 essais, aucun message postérieur lu",len(lat)==20 and fuite==0,fuite); print(f"      écran fermé en {sorted(lat)[len(lat)//2]*1000:.0f} ms (médiane), {max(lat)*1000:.0f} ms (maximum), sur ce banc local"); T("banni : ancien fil vidé de la page","Bonsoir Bruno" not in e.content()); cap(e,"banni")
    # Preuve : le message est supprimé, la copie reste, la lecture demande un motif
    rub(a,"preuves"); T("dossier listé",attendre(lambda:"incident banc 1" in a.inner_text("#page-admin"))); cap(a,"preuves"); a.click("[data-a=consulter]"); a.fill("#f-choix textarea","contrôle banc"); a.click("#f-choix .btn"); T("preuve lisible après suppression du message",attendre(lambda:"54 ans" in a.inner_text("#dlg") and "message signalé" in a.inner_text("#dlg")),a.inner_text("#dlg")); cap(a,"dossier"); dossier=a.inner_text("#dlg"); a.click("#dlg [data-fermer]")
    T("dates du message et du signalement distinctes",re.search(r"Écrit le .+ à .+ Signalé le .+ à ",dossier) is not None and "inconnue" not in dossier,dossier)
    T("réexamen fermé avant le dernier mois",a.locator("[data-a=prolonger]").count()==0 and "Réexamen possible à partir du" in a.inner_text("#page-admin"))
    sql("update prive.dossiers_preuves set expire_le=now()+interval '10 days' where id>0"); rub(a,"apercu"); rub(a,"preuves"); a.click("[data-a=prolonger]"); a.select_option("#f-choix [name=s]","enquete"); a.select_option("#f-choix [name=j]","60"); a.fill("#f-choix textarea","enquête du banc toujours en cours"); cap(a,"reexamen"); a.click("#f-choix .btn"); T("réexamen enregistré",attendre(lambda:"1 réexamen" in a.inner_text("#page-admin")),a.inner_text("#page-admin"))
    a.click("[data-a=historique]"); T("historique lisible",attendre(lambda:"enquête du banc" in a.inner_text("#dlg") and "Enquête interne en cours" in a.inner_text("#dlg"))); cap(a,"historique"); a.click("#dlg [data-fermer]")
    a.click("[data-a=geler]"); a.fill("#f-choix textarea","réquisition banc 1"); a.click("#f-choix .btn"); T("préservation judiciaire : plus de clôture possible",attendre(lambda:"réquisition banc 1" in a.inner_text("#page-admin")) and a.locator("[data-a=clore]").count()==0); cap(a,"judiciaire")
    sql("update prive.dossiers_preuves set ouvert_le=now()-interval '9 days',expire_le=now()-interval '1 day' where id>0"); sql("select prive.purger()"); rub(a,"apercu"); rub(a,"preuves"); T("échéance dépassée : gardé, à réexaminer",attendre(lambda:"Échéance dépassée" in a.inner_text("#page-admin")) and a.locator("[data-a=consulter]").count()==0); cap(a,"echeance")
    a.click("[data-a=lever]"); a.fill("#f-choix textarea","fin de réquisition confirmée par écrit"); a.click("#f-choix .btn"); T("levée : encore protégé trois jours",attendre(lambda:"moins de trois jours" in a.inner_text("#page-admin")) and a.locator("[data-a=clore]").count()==0)
    sql("update prive.preservations_judiciaires set levee_le=now()-interval '4 days' where id>0"); sql("update prive.dossiers_preuves set expire_le=now()+interval '10 days' where id>0"); rub(a,"apercu"); rub(a,"preuves"); a.click("[data-a=clore]"); a.fill("#f-choix textarea","banc terminé"); a.click("#f-choix .btn"); T("dossier clos et effacé",attendre(lambda:"Aucun dossier" in a.inner_text("#page-admin")) and sql("select count(*) n from prive.preuves")[0]["n"] in (0,"0"))
    # Message disparu, date jamais relevée : la page dit « inconnue », et ne met pas celle du signalement à la place
    sql("insert into prive.signalements (auteur_id,salon,texte,motif) select id,'banc','sans date','spam' from public.profils limit 1"); rub(a,"signalements"); T("liste : date d’écriture inconnue",attendre(lambda:"Date d’écriture inconnue" in a.inner_text("#page-admin"))); a.locator(".rang",has_text="sans date").locator("[data-a=preserver]").click(); a.select_option("#f-choix [name=f]","propos"); a.fill("#f-choix textarea","incident banc 2"); a.click("#f-choix .btn"); attendre(lambda:"Preuve préservée" in a.text_content("#toast")); rub(a,"preuves"); a.click("[data-a=consulter]"); a.fill("#f-choix textarea","contrôle banc"); a.click("#f-choix .btn")
    T("dossier : date inconnue, signalement daté",attendre(lambda:"Date d’écriture inconnue" in a.inner_text("#dlg") and "Signalé le" in a.inner_text("#dlg") and "avait disparu" in a.inner_text("#dlg") and "Écrit le" not in a.inner_text("#dlg")),a.inner_text("#dlg")); cap(a,"dateinconnue"); a.click("#dlg [data-fermer]"); a.click("[data-a=clore]"); a.fill("#f-choix textarea","banc terminé"); a.click("#f-choix .btn"); a.wait_for_timeout(400)
    rub(a,"apercu"); T("journal : préservation, lecture, clôture",attendre(lambda:all(x in a.inner_text("#page-admin") for x in ("preuve préservée","preuve consultée","preuve effacée"))))
    # Arrêt d'urgence
    d.goto(C+"#salons"); attendre(lambda:d.is_visible("#e-salons")); rub(a,"reglages"); a.click("[data-a=ouvert]"); a.click("#f-choix .btn"); T("arrêt d'urgence : fermé chez Alice et le modérateur",attendre(lambda:"fermée pour le moment" in b.inner_text("#e-verrou") and "fermée pour le moment" in d.inner_text("#e-verrou"),6)); T("fil vidé de la page","Bonsoir Bruno" not in b.content()); T("administration toujours accessible",attendre(lambda:a.locator("#menu-admin [data-r]").count()==10)); rub(a,"signalements"); cap(b,"arret")
    rub(a,"reglages"); a.click("[data-a=ouvert]"); a.click("#f-choix .btn"); T("réouverture automatique",attendre(lambda:b.is_visible("#e-salons") and voit(b,"Bonsoir Bruno"),40))
    # Sortie, mot de passe oublié, suppression
    d.click("#moi [data-sortir]"); T("déconnexion : page vidée",attendre(lambda:d.is_visible("#e-accueil") and "Bonsoir Bruno" not in d.content())); T("aucune session gardée",d.evaluate("[...Object.keys(sessionStorage),...Object.keys(localStorage)].filter(k=>k.startsWith('sb-')).length")==0)
    d.click("[data-acces=oubli]"); d.fill("#o-mail","bruno@essai.invalid"); d.click("#acces .btn"); d.wait_for_selector("#n-code"); d.fill("#n-code","111222"); d.fill("#n-mdp","nouveau-mot-long"); d.click("#acces .btn"); T("mot de passe réinitialisé",attendre(lambda:d.is_visible("#e-salons"),8))
    b.click(".barre [data-vue=salons]"); b.click("[data-compte]"); b.click("#dlg [data-effacer]"); b.check("#f-choix input"); b.click("#f-choix .btn"); T("suppression du compte",attendre(lambda:sql("select count(*) n from auth.users where email='alice@essai.invalid'")[0]["n"]==0 and b.is_visible("#e-accueil")))
    for w in(320,360,390):
        a.set_viewport_size({"width":w,"height":700})
        for r in("apercu","preuves","membres","statistiques","reglages"): rub(a,r); x=a.evaluate("document.documentElement.scrollWidth-innerWidth"); x>0 and T(f"débordement {w} {r}",False,x)
    T("aucune erreur JavaScript ni violation CSP",not errs,errs[:4]); nav.close()
print(f"\n{len(KO)} échec(s)"); sys.exit(bool(KO))
