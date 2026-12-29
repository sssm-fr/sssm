"""Scénario complet à travers un vrai PostgREST : mêmes rôles, mêmes jetons, même protection que Supabase.
Appelle TOUTES les fonctions publiques et vérifie qu'aucune ne se heurte à la protection. Lancement : API=essai_api.py ./lancer.sh"""
import base64, hashlib, hmac, json, os, re, subprocess, sys, time, urllib.error, urllib.request
JETON, URL, BASE = os.environ["JETON"].encode(), f"http://127.0.0.1:{os.environ['PORT']}", os.environ["BASE"]
bon = mauvais = 0; appelees = set(); heurts = []
def sql(q): return subprocess.run(["psql", BASE, "-qAtX", "-v", "ON_ERROR_STOP=1", "-c", q], capture_output=True, text=True, check=True).stdout.strip()
b64 = lambda b: base64.urlsafe_b64encode(b).rstrip(b"=")
def jeton(qui, aal):
    t = b64(b'{"alg":"HS256","typ":"JWT"}') + b"." + b64(json.dumps({"sub": qui, "role": "authenticated", "aal": aal, "exp": int(time.time()) + 600}).encode())
    return (t + b"." + b64(hmac.new(JETON, t, hashlib.sha256).digest())).decode()
def http(chemin, corps=None, qui=None, aal="aal2", methode="POST", role=None):
    r = urllib.request.Request(URL + chemin, None if corps is None else json.dumps(corps).encode(), {"Content-Type": "application/json", "Prefer": "return=minimal"}, method=methode)
    if qui: r.add_header("Authorization", "Bearer " + jeton(qui, aal))
    try:
        with urllib.request.urlopen(r, timeout=15) as x: s, t = x.status, x.read().decode()
    except urllib.error.HTTPError as e: s, t = e.code, e.read().decode()
    d = json.loads(t) if t else None
    if isinstance(d, dict) and "requires a WHERE" in str(d.get("message")): heurts.append(chemin)
    return s, d
def rpc(nom, qui=None, aal="aal2", **c): appelees.add(nom); return http("/rpc/" + nom, c, qui, aal)
def verifie(nom, ok, detail=""):
    global bon, mauvais
    if ok: bon += 1
    else: mauvais += 1; print("ÉCHEC", nom, detail)
for _ in range(100):
    try: http("/", methode="GET"); break
    except OSError: time.sleep(.1)
def inscrire(pseudo, metier, code):
    return sql(f"insert into auth.users (aud, role, email, raw_user_meta_data, email_confirmed_at) values ('authenticated','authenticated','{pseudo.lower()}@essai.invalid', jsonb_build_object('pseudo','{pseudo}','metier','{metier}','code','{code}','charte',prive.charte_en_vigueur()::text), now()) returning id")
def invitation(): return sql("with c as (select prive.nouveau_code('CAS') c), i as (insert into prive.invitations (code_hash, genre, expire_le) select prive.hacher(c), 'invitation', now() + interval '1 day' from c returning 1) select c from c, i")
admin = inscrire("Patronne", "medecin", sql("select prive.premiere_invitation()")); sql("select prive.nommer_premier_admin('Patronne')")

# 0. La protection est bien là, et bien active
sql("create function public.sonde_protection() returns void language sql volatile security definer as 'select 1'; notify pgrst, 'reload schema'")
sql("create or replace function public.sonde_protection() returns void language plpgsql security definer set search_path = '' as $$ begin update prive.reglages set capacite = capacite; end $$")
for _ in range(50):
    r = http("/rpc/sonde_protection", {}, admin)
    if r[0] != 404: break
    time.sleep(.1)
verifie("X0 protection active : UPDATE sans WHERE refusé", r[0] == 400 and r[1]["code"] == "21000", r); heurts.clear(); sql("drop function public.sonde_protection()")

# 1. Le défaut signalé : Administration > Réglages
lu = lambda c: sql(f"select {c} from prive.reglages")
verifie("X1 réglages refusés sans double authentification", rpc("changer_reglages", admin, "aal1", p={"ouvert": True})[0] == 403 and lu("ouvert") == "f")
r = rpc("changer_reglages", admin, p={"ouvert": True}); verifie("X2 ouvrir La Caserne", r[0] in (200, 204) and lu("ouvert") == "t", r)
for cle, v, att in (("inscriptions_ouvertes", True, "t"), ("conservation_jours", 7, "7"), ("capacite", 25, "25"), ("messages_par_minute", 12, "12"), ("inscriptions_ouvertes", False, "f")):
    r = rpc("changer_reglages", admin, p={cle: v}); verifie(f"X3 réglage {cle}", r[0] in (200, 204) and lu(cle) == att, r)
verifie("X4 un réglage ne modifie pas les autres", lu("concat_ws(',', ouvert, capacite, conservation_jours, messages_par_minute)") == "t,25,7,12", lu("concat_ws(',', ouvert, capacite, conservation_jours, messages_par_minute)"))
r = rpc("changer_reglages", admin, p={"capacite": 9999}); verifie("X5 valeur hors limites refusée", r[0] == 400 and r[1]["code"] == "23514" and lu("capacite") == "25", r)

# 2. Toutes les autres fonctions, dans leur usage normal, avec les droits réels de chacun
reussies = set()
def ok(nom, qui=None, role=None, **c):
    if role: appelees.add(nom); r = service("/rpc/" + nom, c)
    else: r = rpc(nom, qui, **c)
    verifie("X6 " + nom, r[0] in (200, 204), r)
    if r[0] in (200, 204): reussies.add(nom)
    return r[1]
def service(chemin, corps):
    t = b64(b'{"alg":"HS256","typ":"JWT"}') + b"." + b64(json.dumps({"role": "service_role", "exp": int(time.time()) + 600}).encode()); j = (t + b"." + b64(hmac.new(JETON, t, hashlib.sha256).digest())).decode()
    r = urllib.request.Request(URL + chemin, json.dumps(corps).encode(), {"Content-Type": "application/json", "Authorization": "Bearer " + j})
    try:
        with urllib.request.urlopen(r, timeout=15) as x: s, t = x.status, x.read().decode()
    except urllib.error.HTTPError as e: s, t = e.code, e.read().decode()
    d = json.loads(t) if t else None
    if isinstance(d, dict) and "requires a WHERE" in str(d.get("message")): heurts.append(chemin)
    return s, d
rpc("changer_reglages", admin, p={"inscriptions_ouvertes": True, "messages_par_minute": 60})
ok("accepter_charte", admin, p_version=int(sql("select prive.charte_en_vigueur()"))); ok("mon_compte", admin); ok("lire_reglages", admin); ok("apercu", admin); ok("statistiques", admin, p_jours=30); ok("export_partenaires", admin); ok("lister_journal", admin); ok("lister_domaines", admin)
SRC = {"p_service": "SDIS essai", "p_source": "https://sdis-a.example/x", "p_verifie_le": time.strftime("%Y-%m-%d")}; ok("approuver_domaine", admin, p_domaine="sdis-a.example", **SRC); r = rpc("importer_domaines", admin, p_lignes=[{"domaine": "sdis-b.example", "service": "SDIS B", "source": "https://sdis-b.example/x", "verifie_le": time.strftime("%Y-%m-%d")}, {"domaine": "sdis-c.example"}]); verifie("X19 importation par l’API, lignes jugées une à une", r[0] == 200 and [x["accepte"] for x in r[1]] == [True, False], r); reussies.add("importer_domaines"); ok("retirer_domaine", admin, p_domaine="sdis-b.example")
ok("creer_invitation", admin); ok("creer_invitation", admin); ok("lister_invitations", admin); ok("revoquer_invitation", admin, p_id=sql("select id from prive.invitations where utilise_le is null and genre = 'invitation' order by cree_le desc limit 1"))
alice = inscrire("Alice", "infirmier", invitation())
ok("serveur_creer_code", role=1, p_user=alice, p_domaine="sdis-a.example", p_empreinte="e1", p_nominatif=True, p_code="123456"); ok("confirmer_code", alice, p_code="123456")
# Une adresse confirmée n'ouvre rien : tous les appels directs possibles échouent
DOC = ["identite", "profession", "appartenance", "authenticite"]; etat = lambda u: sql(f"select statut from prive.comptes where id = '{u}'")
for nom, qui, args in [("X20 se valider soi-même", alice, dict(p_user=alice, p_accepter=True, p_controles=DOC)), ("X21 administrateur, e-mail seul", admin, dict(p_user=alice, p_accepter=True, p_controles=DOC)), ("X22 ancienne forme de l’appel", admin, dict(p_user=alice, p_accepter=True))]: r = rpc("decider_demande", qui, **args); verifie(nom, r[0] >= 400 and etat(alice) == "en_attente", r)
r = http("/demandes", {"user_id": alice, "methode": "mail"}, alice); verifie("X23 écrire une demande directement", r[0] >= 400, r); r = rpc("deposer", alice, p_user=alice, p_methode="mail"); verifie("X24 fonction interne inaccessible", r[0] == 404, r); r = rpc("demander_par_carte", alice, p_fichier=f"{alice}/rien.jpg"); verifie("X25 demande sans document déposé", r[0] >= 400, r); r = rpc("envoyer_message", alice, p_salon=sql("select id from public.salons where code = 'cafe'"), p_texte="x"); verifie("X26 et toujours aucun accès aux salons", r[0] == 403, r)
def document(u, nature): sql(f"insert into storage.buckets (id, name) values ('justificatifs','justificatifs') on conflict do nothing; insert into storage.objects (bucket_id, name, owner_id) values ('justificatifs', '{u}/doc.jpg', '{u}')"); ok("demander_par_carte", u, p_fichier=f"{u}/doc.jpg", p_nature=nature); ok("ouvrir_justificatif", admin, p_user=u)
ok("definir_habilitation", admin, p_user=admin, p_oui=True); document(alice, "attestation"); r = rpc("decider_demande", admin, p_user=alice, p_accepter=True, p_controles=["identite"]); verifie("X27 validation refusée si un point manque", r[0] == 400 and "chaque point" in r[1]["message"] and etat(alice) == "en_attente", r); ok("decider_demande", admin, p_user=alice, p_accepter=True, p_controles=DOC); verifie("X28 admise après contrôle complet", etat(alice) == "verifie")
bruno = inscrire("Bruno", "medecin", invitation()); sql(f"insert into storage.buckets (id, name) values ('justificatifs','justificatifs') on conflict do nothing; insert into storage.objects (bucket_id, name, owner_id) values ('justificatifs', '{bruno}/carte.jpg', '{bruno}')")
ok("demander_par_carte", bruno, p_fichier=f"{bruno}/carte.jpg"); ok("lister_demandes", admin); ok("demander_complement", admin, p_user=bruno, p_texte="Photo floue, merci", p_attendu="justificatif")
# Un e-mail confirmé ne répond pas à une demande de justificatif, par aucun appel direct
dossier = lambda: next(d for d in rpc("lister_demandes", admin)[1] if d["user_id"] == bruno); ok("ouvrir_justificatif", admin, p_user=bruno)
ok("serveur_creer_code", role=1, p_user=bruno, p_domaine="sdis-a.example", p_empreinte="e2", p_nominatif=True, p_code="654321"); r = rpc("confirmer_code", bruno, p_code="654321"); verifie("X30 e-mail confirmé, mais justificatif toujours attendu", r[1] is True and dossier()["complete"] is False and dossier()["complement"], r)
r = rpc("decider_demande", admin, p_user=bruno, p_accepter=True, p_controles=DOC); verifie("X31 validation refusée", r[0] == 400 and "pas été reçu" in r[1]["message"] and etat(bruno) == "en_attente", r)
r = rpc("demander_par_carte", bruno, p_fichier=f"{bruno}/carte.jpg"); verifie("X32 le même document ne répond pas", r[0] == 400 and "déjà dans votre dossier" in r[1]["message"], r)
r = rpc("demander_complement", bruno, p_user=bruno, p_texte="Confirmez votre e-mail", p_attendu="courriel"); verifie("X33 le candidat ne change pas ce qui est attendu", r[0] == 403, r); r = http("/demandes?user_id=eq." + bruno, {"complement": None}, bruno, methode="PATCH"); verifie("X34 ni par écriture directe", r[0] >= 400 and dossier()["complete"] is False, r)
r = rpc("demander_complement", admin, p_user=bruno, p_texte="Précisez votre service", p_attendu="photo"); verifie("X35 nature inconnue refusée", r[0] == 400, r); r = rpc("demander_complement", admin, p_user=bruno, p_texte="Précisez votre service"); verifie("X36 ancienne page, sans précision : justificatif attendu", r[0] in (200, 204) and sql(f"select complement_attendu from prive.demandes where user_id = '{bruno}'") == "justificatif", r)
sql(f"insert into storage.objects (bucket_id, name, owner_id) values ('justificatifs', '{bruno}/carte2.jpg', '{bruno}')"); ok("demander_par_carte", bruno, p_fichier=f"{bruno}/carte2.jpg", p_nature="attestation"); verifie("X37 un nouveau document répond", dossier()["complete"] is True and dossier()["complement"] is None)
ok("ouvrir_justificatif", admin, p_user=bruno); ok("decider_demande", admin, p_user=bruno, p_accepter=True, p_controles=DOC)
f = service("/rpc/serveur_fichiers_a_effacer", {}); ok("serveur_fichiers_a_effacer", role=1); ok("serveur_fichiers_effaces", role=1, p_chemins=[f"{bruno}/carte.jpg"])
c = ok("serveur_courriels_a_envoyer", role=1) or []; ok("serveur_courriel_envoye", role=1, p_id=(c[0]["id"] if c else 1))
sql(f"update prive.comptes set verifie_le = now() - interval '60 days' where id = '{alice}'"); parrain = ok("creer_parrainage", alice, p_atteste=True)
chloe = inscrire("Chloe", "infirmier", invitation()); ok("demander_par_parrainage", chloe, p_code=parrain); ok("decider_demande", admin, p_user=chloe, p_accepter=True, p_controles=["attestation", "coherence"])
ok("lister_membres", admin); ok("definir_droits", admin, p_user=alice, p_moderateur=True, p_verificateur=False, p_administrateur=False)
cafe = sql("select id from public.salons where code = 'cafe'"); autre = sql("select id from public.salons where code <> 'cafe' order by ordre limit 1")
ok("lister_salons", admin); ok("ouvrir_salon", admin, p_id=autre, p_ouvert=True)
for u in (admin, alice, bruno, chloe): ok("battre", u, p_salon=cafe)
ok("definir_presence", bruno, p_presence=sql("select presence from public.profils limit 1")); ok("definir_departement", bruno, p_departement="57", p_visible=True); ok("presents", bruno); ok("presents_total"); ok("je_tape", bruno, p_salon=cafe)
m = [ok("envoyer_message", bruno, p_salon=cafe, p_texte=f"essai {i}") for i in range(3)]; ids = sql("select string_agg(id::text, ',' order by id) from public.messages").split(",")
ok("signaler", chloe, p_message=int(ids[0]), p_motif="spam"); ok("signaler", chloe, p_message=int(ids[1]), p_motif="spam"); ok("lister_signalements", alice); sg = sql("select string_agg(id::text, ',' order by id) from prive.signalements").split(",")
if sql("select to_regprocedure('public.clore_preuve(bigint,text)') is not null") == "t":
    ok("preserver_signalement", admin, p_signalement=int(sg[0]), p_finalite="propos", p_motif="incident d'essai", p_jours=30, p_voisins=2); ok("lister_preuves", admin); d = int(sql("select max(id) from prive.dossiers_preuves"))
    r = rpc("preserver_signalement", admin, p_signalement=int(sg[0]), p_finalite="propos", p_motif="abc", p_jours=30, p_voisins=0); verifie("X29 référence trop courte : message français, aucun détail technique", r[0] == 400 and "entre 5 et 200" in r[1]["message"] and "constraint" not in json.dumps(r[1]), r); r = rpc("preserver_signalement", admin, p_signalement=int(sg[0]), p_finalite="propos", p_motif="incident d'essai", p_jours=30, p_voisins=0); verifie("X30 déjà préservé : le dossier est nommé", r[0] == 400 and f"dossier {d}" in r[1]["message"], r)
    ok("consulter_preuve", admin, p_id=d, p_motif="contrôle essai"); ok("prolonger_preuve", admin, p_id=d, p_jours=60, p_situation="enquete", p_motif="enquête interne toujours en cours"); ok("lister_reexamens", admin, p_id=d)
    ok("poser_preservation_judiciaire", admin, p_id=d, p_reference="réquisition essai"); r = rpc("clore_preuve", admin, p_id=d, p_motif="contrôle essai"); verifie("X17 clôture refusée sous préservation judiciaire", r[0] == 400 and "judiciaire active" in r[1]["message"] and sql(f"select count(*) from prive.preuves where dossier = {d}") != "0", r)
    ok("lever_preservation_judiciaire", admin, p_id=d, p_motif="fin de réquisition confirmée par écrit"); r = rpc("clore_preuve", admin, p_id=d, p_motif="contrôle essai"); verifie("X18 clôture refusée juste après la levée", r[0] == 400, r)
    sql(f"update prive.preservations_judiciaires set levee_le = now() - interval '4 days' where dossier = {d}"); ok("clore_preuve", admin, p_id=d, p_motif="contrôle essai")
ok("traiter_signalement", alice, p_id=int(sg[0]), p_retirer=True); ok("traiter_signalement", alice, p_id=int(sg[1]), p_retirer=False); ok("supprimer_message", bruno, p_id=int(ids[2]))
r = http("/blocages", {"bloque": bruno}, chloe); verifie("X7 bloquer un membre", r[0] == 201, r); r = http(f"/blocages?bloque=eq.{bruno}", None, chloe, methode="DELETE"); verifie("X8 débloquer un membre", r[0] == 204, r)
ok("suspendre_membre", alice, p_user=chloe, p_heures=1, p_motif="propos"); ok("retablir_membre", alice, p_user=chloe); ok("mes_avis", chloe); # Photographies : administrateur seulement, crédit et accord obligatoires, retour au défaut
UU = lambda: sql("select gen_random_uuid()"); noms = [f"cafe/{UU()}" for _ in range(4)]; sql("insert into storage.objects (bucket_id, name) select 'photos', unnest(array['" + "','".join(noms) + "'])"); PH = dict(p_code="cafe", p_petite=noms[0], p_grande=noms[1], p_credit="Prénom Nom", p_source="Accord écrit du jour", p_droits=True)
for nom, qui, aal, chg in [("X60 modérateur", alice, "aal2", {}), ("X61 sans double authentification", admin, "aal1", {}), ("X62 sans crédit", admin, "aal2", {"p_credit": " "}), ("X63 sans source", admin, "aal2", {"p_source": ""}), ("X64 sans accord", admin, "aal2", {"p_droits": False}), ("X65 fichier absent", admin, "aal2", {"p_grande": f"cafe/{UU()}"}), ("X66 salon inconnu", admin, "aal2", {"p_code": "ailleurs"})]: r = rpc("definir_photo", qui, aal, **{**PH, **chg}); verifie(nom + " : refusé", r[0] in (400, 403) and sql("select count(*) from prive.photos") == "0", r)
ok("definir_photo", admin, **PH); r = rpc("lister_photos", bruno, "aal1"); verifie("X67 un membre voit la photo et son crédit, pas la source", r[1][0]["credit"] == "Prénom Nom" and r[1][0]["source"] is None, r); verifie("X68 un visiteur ne voit rien", http("/rpc/lister_photos", {})[0] in (401, 403, 404)); ok("lister_photos", admin)
r = rpc("definir_photo", admin, **{**PH, "p_petite": noms[2], "p_grande": noms[3]}); verifie("X69 remplacement : les anciens fichiers sont à effacer", sorted(r[1]) == sorted(noms[:2]), r); r = rpc("retirer_photo", alice); verifie("X70 un modérateur ne retire rien", r[0] == 403, r); ok("retirer_photo", admin); verifie("X71 habillage par défaut rétabli", sql("select count(*) from prive.photos") == "0" and rpc("lister_photos", bruno)[1] == [])
ok("bannir_membre", admin, p_user=chloe, p_motif="recidive")
# Parrainer exige la charte en vigueur, même par appel direct ; la modération n'en dépend pas
sql(f"update prive.invitations set revoquee = true where cree_par = '{alice}' and utilise_le is null; delete from prive.acceptations where compte = '{alice}'"); r = rpc("creer_parrainage", alice, p_atteste=True); verifie("X80 sans accord : aucun code", r[0] == 400 and "charte en vigueur" in r[1]["message"] and sql(f"select count(*) from prive.invitations where cree_par = '{alice}' and not revoquee and utilise_le is null") == "0", r); verifie("X81 un modérateur garde ses signalements", rpc("lister_signalements", alice)[0] == 200); verifie("X82 aucune acceptation créée au passage", sql(f"select count(*) from prive.acceptations where compte = '{alice}'") == "0")
ok("accepter_charte", alice, p_version=int(sql("select prive.charte_en_vigueur()"))); verifie("X83 accord donné : date transmise, parrainage possible", rpc("mon_compte", alice)[1]["charte_acceptee_le"] is not None and rpc("creer_parrainage", alice, p_atteste=True)[0] == 200)
# Un ancien membre admis par simple e-mail ne retrouve pas l'accès à la fin d'une sanction
salons_de = lambda u: len(http("/salons?select=id", None, u, "aal1", "GET")[1] or []); fondateur = sql(f"select md5(c::text) from prive.comptes c where id = '{admin}'"); verifie("X40 témoin : un membre voit les salons", salons_de(bruno) > 0)
def ancien(statut, fin="null"): sql(f"alter table prive.comptes disable trigger exiger_preuve; update prive.comptes set statut = '{statut}', methode = 'mail', verifie_le = now() - interval '60 days', suspendu_jusqu_a = {fin} where id = '{chloe}'; alter table prive.comptes enable trigger exiger_preuve")
def ferme(nom, attendu): r = rpc("envoyer_message", chloe, p_salon=cafe, p_texte="coucou"); lus = http("/messages?select=id", None, chloe, "aal1", "GET")[1]; verifie(nom, etat(chloe) == attendu and salons_de(chloe) == 0 and not lus and r[0] >= 400, (etat(chloe), salons_de(chloe), lus, r))
ancien("verifie"); verifie("X41 témoin : admis par e-mail, il voit encore les salons avant régularisation", salons_de(chloe) > 0)
ancien("suspendu", "now() - interval '1 minute'"); ferme("X42 suspension échue, avant l’entretien", "suspendu"); r = rpc("mon_compte", chloe); verifie("X43 la page ne le dit pas vérifié", r[1]["statut"] == "suspendu", r); sql("select prive.purger()"); ferme("X44 après l’entretien", "en_attente")
ancien("suspendu", "now() + interval '1 day'"); r = rpc("retablir_membre", chloe, p_user=chloe); verifie("X45 il ne se rétablit pas lui-même", r[0] == 403, r); ok("retablir_membre", alice, p_user=chloe); ferme("X46 suspension levée par un modérateur", "en_attente")
ancien("banni"); ok("retablir_membre", admin, p_user=chloe); ferme("X47 bannissement levé", "en_attente"); r = http("/comptes?id=eq." + chloe, {"statut": "verifie"}, chloe, methode="PATCH"); verifie("X48 ni par écriture directe", r[0] >= 400 and etat(chloe) == "en_attente", r); r = rpc("regulariser_compte", chloe, p=chloe, p_texte="x"); verifie("X49 fonction interne inaccessible", r[0] == 404, r)
document(chloe, "attestation"); ok("decider_demande", admin, p_user=chloe, p_accepter=True, p_controles=DOC); verifie("X50 après une vraie preuve, l’accès revient", etat(chloe) == "verifie" and salons_de(chloe) > 0); verifie("X51 le compte fondateur n’a pas bougé", fondateur == sql(f"select md5(c::text) from prive.comptes c where id = '{admin}'"))
ok("quitter", bruno); ok("supprimer_mon_compte", bruno)
verifie("X9 compte réellement supprimé", sql(f"select count(*) from auth.users where id = '{bruno}'") == "0")

# 3. Fermeture d'urgence : la branche qui efface les présences et le total public
ok("battre", alice, p_salon=cafe); sql("update prive.reglages set total_public = 7 where id"); verifie("X10 présents avant la fermeture", sql("select count(*) from prive.presences") != "0")
r = rpc("changer_reglages", admin, p={"ouvert": False}); verifie("X11 fermeture d’urgence", r[0] in (200, 204), r); verifie("X12 présences et total effacés", sql("select (select count(*) from prive.presences) || coalesce((select total_public::text from prive.reglages), 'vide')") == "0vide")
r = rpc("envoyer_message", alice, p_salon=cafe, p_texte="x"); verifie("X13 plus personne n’écrit", r[0] == 403, r); r = rpc("changer_reglages", admin, p={"ouvert": True}); verifie("X14 réouverture", r[0] in (200, 204) and lu("ouvert") == "t", r); reussies.add("changer_reglages")

# Un complément précis : seule la réponse demandée compte, même par appel direct ou simultané
def pose(u, n, etag): sql(f"insert into storage.objects (bucket_id, name, owner_id, metadata) values ('justificatifs', '{u}/{n}', '{u}', '{{\"eTag\": \"\\\"{etag}\\\"\", \"size\": 9}}')"); return f"{u}/{n}"
def codep(): return sql(f"with c as (select prive.nouveau_code('PAR') c), i as (insert into prive.invitations (code_hash, genre, cree_par, expire_le) select prive.hacher(c), 'parrainage', '{admin}', now() + interval '1 day' from c returning 1) select c from c, i")
dos = lambda u: next(d for d in rpc("lister_demandes", admin)[1] if d["user_id"] == u); msg = lambda r: (r[1] or {}).get("message", "") if isinstance(r[1], dict) else ""
eva = inscrire("Eva", "infirmier", invitation()); ok("demander_par_carte", eva, p_fichier=pose(eva, "1", "a" * 32), p_nature="carte"); ok("demander_complement", admin, p_user=eva, p_texte="Envoyez une attestation", p_attendu="justificatif"); cp = codep()
r = rpc("demander_par_parrainage", eva, p_code=cp); verifie("X84 justificatif demandé : parrainage refusé", r[0] == 400 and "parrainage ne le remplace pas" in msg(r), r); verifie("X85 le code du parrain n’est pas consommé", sql(f"select count(*) from prive.invitations where utilise_par = '{eva}' and genre = 'parrainage'") == "0")
f2 = pose(eva, "2", "a" * 32); r = rpc("demander_par_carte", eva, p_fichier=f2, p_nature="attestation"); verifie("X86 même contenu renommé : refusé sans passer par la page", r[0] == 400 and "identique" in msg(r), r); verifie("X87 la page l’apprend, le doublon sera effacé", ok("document_nouveau", eva, p_fichier=f2) is False and sql(f"select count(*) from prive.fichiers_a_effacer where chemin = '{f2}'") == "1"); verifie("X88 l’équipe le voit", dos(eva)["complements"][-1]["identiques"] == 1 and dos(eva)["complete"] is False)
r = http("/complements?user_id=eq." + eva, None, eva, methode="DELETE"); verifie("X89 historique hors de portée", r[0] >= 400, r); r = rpc("lister_demandes", eva); verifie("X90 et illisible", r[0] == 403, r)
ok("demander_par_carte", eva, p_fichier=pose(eva, "3", "b" * 32), p_nature="attestation"); verifie("X91 autre document : réponse tracée", dos(eva)["complete"] and dos(eva)["complements"][-1]["nature"] == "attestation" and dos(eva)["complements"][-1]["comparable"] is True, dos(eva))
ok("demander_complement", admin, p_user=eva, p_texte="Confirmez votre e-mail", p_attendu="courriel"); r = rpc("demander_par_carte", eva, p_fichier=pose(eva, "4", "c" * 32), p_nature="attestation"); verifie("X92 e-mail demandé : document refusé", r[0] == 400 and "ni un justificatif ni un parrainage" in msg(r), r)
from concurrent.futures import ThreadPoolExecutor
mauvais_ordre = 0
for i in range(12):
    u = inscrire(f"Course{i}", "infirmier", invitation()); rpc("demander_par_carte", u, p_fichier=pose(u, "1", "d" * 32), p_nature="carte"); cp = codep()
    with ThreadPoolExecutor(2) as x: a = x.submit(rpc, "demander_complement", admin, p_user=u, p_texte="Envoyez une attestation", p_attendu="justificatif"); b = x.submit(rpc, "demander_par_parrainage", u, p_code=cp); a, b = a.result(), b.result()
    d = dos(u); mauvais_ordre += a[0] not in (200, 204) or d["complete"] is not False or not d["complement"]
    sql(f"delete from auth.users where id = '{u}'")
verifie("X93 douze demandes et parrainages simultanés : le document reste exigé", mauvais_ordre == 0, mauvais_ordre)

toutes = set(sql("select string_agg(distinct proname, ',') from pg_proc p join pg_namespace n on n.oid = p.pronamespace where nspname = 'public' and prokind = 'f' and prorettype <> 'trigger'::regtype and prorettype <> 'event_trigger'::regtype").split(","))
verifie(f"X15 les {len(toutes)} fonctions de l’API ont toutes réussi au moins une fois", toutes <= reussies, sorted(toutes - reussies)); verifie("X16 aucune ne se heurte à la protection", not heurts, heurts)
print(f"API réelle : {bon} réussis, {mauvais} échecs, {len(toutes)} fonctions"); sys.exit(mauvais > 0)
