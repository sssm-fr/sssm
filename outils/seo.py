#!/usr/bin/env python3
"""
SEO de sssm.fr
--------------
- titres et descriptions travaillés (mots que l'on cherche : devenir médecin
  sapeur-pompier, infirmier sapeur-pompier volontaire…) ;
- adresse de référence (canonical), aperçu de partage (Open Graph / Twitter),
  données structurées (JSON-LD) dans chaque vraie page ;
- écrit en dur dans les pages les actualités tirées de actualites.json
  (accueil : 3 dernières ; page Actualités : toutes), pour que Google les lise ;
- sitemap.xml limité aux vraies pages (sans les anciennes adresses Wix qui redirigent).

À relancer après chaque modification de page :
    python3 outils/seo.py
Les blocs générés sont entre <!--seo--> … <!--/seo--> et <!--pre--> … <!--/pre-->.
"""
import html, json, re, subprocess
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SITE = "https://sssm.fr"
IMG = SITE + "/assets/img/og-sssm.jpg"
e = lambda s: html.escape(str(s), quote=True)
# image d'aperçu propre à certaines pages (partage Facebook, LinkedIn…)
OGIMG = {"emploi.html": "og-emploi.jpg", "agenda.html": "og-agenda.jpg", "actualites.html": "og-actualites.jpg", "volontaire.html": "og-volontaire.jpg"}
img_de = lambda page: SITE + "/assets/img/" + OGIMG.get(page, "og-sssm.jpg")

PAGES = {
    "index.html": ("SSSM : emploi, concours et actualités des sapeurs-pompiers de santé – SSSM.FR",
                   "Service de santé et de secours médical (SSSM) des sapeurs-pompiers : offres d'emploi, concours, actualités et démarches pour les médecins, infirmiers et pharmaciens."),
    "le-sssm.html": ("Le SSSM des sapeurs-pompiers : missions, histoire, cadre juridique – SSSM.FR",
                     "Le service de santé et de secours médical (SSSM) des sapeurs-pompiers : histoire, missions, chiffres clés et cadre juridique, dont la loi du 7 avril 2026."),
    "sous-direction-sante.html": ("Du SSSM à la sous-direction santé des SDIS : loi Matras et décret de 2025 – SSSM.FR",
        "La sous-direction santé (SDS) des SDIS, créée par la loi Matras de 2021 et le décret du 11 juin 2025 : missions, place du SSSM, médecin-chef sous-directeur."),
    "loi-7-avril-2026-sssm.html": ("Loi du 7 avril 2026 : ce qui change pour le SSSM (médecins, infirmiers) – SSSM.FR",
        "Loi n° 2026-247 du 7 avril 2026 : missions des médecins, infirmiers, pharmaciens, vétérinaires et psychologues de sapeurs-pompiers, délégation de tâches, décrets attendus."),
    "integrer.html": ("Devenir médecin, infirmier ou pharmacien sapeur-pompier – SSSM.FR",
                      "Devenir médecin, infirmier, pharmacien, vétérinaire ou psychologue sapeur-pompier, volontaire ou professionnel : rôles, conditions et démarches étape par étape."),
    "medecin-sapeur-pompier.html": ("Devenir médecin sapeur-pompier volontaire ou professionnel – SSSM.FR",
        "Médecin sapeur-pompier : missions, grade de médecin capitaine, étudiants (aspirant, lieutenant), avancement, limite d'âge et démarches pour s'engager au SDIS."),
    "infirmier-sapeur-pompier.html": ("Devenir infirmier sapeur-pompier volontaire (ISPV) – SSSM.FR",
        "Infirmier sapeur-pompier : soins d'urgence sur protocoles, grades (infirmier, principal, en chef), étudiants infirmiers aspirants et démarches pour s'engager."),
    "pharmacien-sapeur-pompier.html": ("Devenir pharmacien sapeur-pompier – SSSM.FR",
        "Pharmacien sapeur-pompier : pharmacie à usage intérieur du SDIS, risques NRBC, grade de pharmacien capitaine, étudiants et démarches pour s'engager."),
    "veterinaire-sapeur-pompier.html": ("Devenir vétérinaire sapeur-pompier – SSSM.FR",
        "Vétérinaire sapeur-pompier : interventions sur les animaux, chiens cynotechniques, grade de vétérinaire capitaine, étudiants et démarches pour s'engager."),
    "psychologue-sapeur-pompier.html": ("Devenir psychologue sapeur-pompier – SSSM.FR",
        "Psychologue sapeur-pompier : soutien psychologique des équipes, prévention des risques psychosociaux, statut d'expert psychologue et démarches."),
    "actualites.html": ("Actualités du SSSM : textes officiels, formation, santé des sapeurs-pompiers – SSSM.FR",
                        "Chaque semaine, l'actualité des officiers de santé sapeurs-pompiers : textes officiels, formation, santé des sapeurs-pompiers, congrès et vie des SSSM."),
    "emploi.html": ("Emploi SSSM : offres de médecin, infirmier, pharmacien de sapeurs-pompiers – SSSM.FR",
                    "Offres d'emploi en cours dans les SDIS pour les médecins, infirmiers, cadres de santé, pharmaciens et psychologues de sapeurs-pompiers, mises à jour chaque semaine."),
    "agenda.html": ("Agenda SSSM : concours, congrès et formations des sapeurs-pompiers de santé – SSSM.FR",
                    "Concours de médecin, pharmacien et infirmier de sapeurs-pompiers, congrès et formations (DSM…) : l'agenda des officiers de santé, mis à jour chaque semaine."),
    "congres-national-sapeurs-pompiers-2027.html": ("Congrès national des sapeurs-pompiers 2027 à Bordeaux (13-16 octobre) – SSSM.FR",
        "133e Congrès national des sapeurs-pompiers de France et Mondial Secours & Protection 2027 à Bordeaux du 13 au 16 octobre : dates, lieu, organisation, programme santé."),
    "salaire-medecin-infirmier-sapeur-pompier-professionnel.html": ("Salaire d'un médecin, pharmacien ou infirmier sapeur-pompier professionnel (grilles 2026) – SSSM.FR",
        "Grilles indiciaires 2026 des médecins, pharmaciens et infirmiers de sapeurs-pompiers professionnels : grades, échelons et traitement brut mensuel, hors primes."),
    "concours-medecin-pharmacien-sapeur-pompier-professionnel.html": ("Concours médecin et pharmacien de sapeurs-pompiers professionnels 2027 – SSSM.FR",
        "Concours de médecin et pharmacien de SPP 2027 : inscriptions du 12 janvier au 17 février, diplômes demandés, entretien de 25 minutes et recrutement en SDIS."),
    "concours-infirmier-sapeur-pompier-professionnel.html": ("Concours infirmier de sapeurs-pompiers professionnels 2027 : dates, conditions, épreuves – SSSM.FR",
        "Concours d'infirmier de SPP 2027 : calendrier des inscriptions et des épreuves, conditions d'accès (concours sur titres), déroulement et textes de référence."),
    "formation-initiale-sssm-volontaire.html": ("Formation initiale des volontaires du SSSM : médecin, infirmier, pharmacien – SSSM.FR",
        "Comment se déroule la formation initiale d'un médecin, infirmier, pharmacien ou vétérinaire sapeur-pompier volontaire : modules, DIU SSSM, validation de l'expérience."),
    "volontaire.html": ("Sapeur-pompier volontaire au SSSM : indemnités, absences, retraite – SSSM.FR",
                        "Indemnité horaire, fiscalité, autorisations d'absence, convention avec l'employeur, accident en service, trimestres de retraite, NPFR : le volontaire au SSSM en pratique."),
    "ressources.html": ("Vacances de postes, congrès et formations SSSM – SSSM.FR",
                        "Vacances de postes, congrès, formations, statistiques et publications pour les médecins, infirmiers et pharmaciens sapeurs-pompiers du SSSM."),
    "contact.html": ("Contact et mentions légales – SSSM.FR",
                     "Contacter SSSM.FR, site d'information indépendant des officiers de santé sapeurs-pompiers : une question, une information à partager ou un congrès à signaler."),
}
NOMS = {"le-sssm.html": "Le SSSM", "sous-direction-sante.html": "La sous-direction santé", "loi-7-avril-2026-sssm.html": "Loi du 7 avril 2026", "medecin-sapeur-pompier.html": "Médecin sapeur-pompier", "infirmier-sapeur-pompier.html": "Infirmier sapeur-pompier", "pharmacien-sapeur-pompier.html": "Pharmacien sapeur-pompier", "veterinaire-sapeur-pompier.html": "Vétérinaire sapeur-pompier", "psychologue-sapeur-pompier.html": "Psychologue sapeur-pompier", "integrer.html": "Intégrer le SSSM", "actualites.html": "Actualités", "emploi.html": "Emploi", "agenda.html": "Agenda", "congres-national-sapeurs-pompiers-2027.html": "Congrès national 2027", "volontaire.html": "Le volontaire en pratique", "ressources.html": "Ressources", "contact.html": "Contact", "salaire-medecin-infirmier-sapeur-pompier-professionnel.html": "Rémunération", "concours-infirmier-sapeur-pompier-professionnel.html": "Concours infirmier de SPP", "concours-medecin-pharmacien-sapeur-pompier-professionnel.html": "Concours médecin et pharmacien de SPP", "formation-initiale-sssm-volontaire.html": "Formation initiale"}


def jsonld(page, url, titre, desc):
    g = [{"@type": "WebSite", "@id": SITE + "/#site", "url": SITE + "/", "name": "SSSM.FR",
          "alternateName": "Le site des officiers de santé sapeurs-pompiers", "inLanguage": "fr",
          "sameAs": ["https://www.facebook.com/sssm.fr/"]},
         {"@type": "WebPage", "@id": url, "url": url, "name": titre, "description": desc, "inLanguage": "fr",
          "isPartOf": {"@id": SITE + "/#site"}, "primaryImageOfPage": img_de(page)}]
    if page != "index.html":
        g.append({"@type": "BreadcrumbList", "itemListElement": [
            {"@type": "ListItem", "position": 1, "name": "Accueil", "item": SITE + "/"},
            *([{"@type": "ListItem", "position": 2, "name": "Intégrer le SSSM", "item": SITE + "/integrer.html"}] if "sapeur-pompier" in page else []),
            {"@type": "ListItem", "position": 3 if "sapeur-pompier" in page else 2, "name": NOMS.get(page, titre), "item": url}]})
    if page == "agenda.html":
        auj = date.today().isoformat()
        for o in json.loads((ROOT / "agenda.json").read_text("utf-8")):
            if o["type"] in ("Congrès", "Formation") and o["date"] and (o["fin"] or o["date"]) >= auj and o["lieu"]:
                g.append({"@type": "Event", "name": o["titre"], "description": o["details"], "startDate": o["date"],
                          "endDate": o["fin"] or o["date"], "eventStatus": "https://schema.org/EventScheduled",
                          "eventAttendanceMode": "https://schema.org/OfflineEventAttendanceMode",
                          "location": {"@type": "Place", "name": o["lieu"], "address": o["lieu"]}, "url": o["url"],
                          "image": img_de(page)})
    if page == "congres-national-sapeurs-pompiers-2027.html":
        g.append({"@type": "Event", "name": "133e Congrès national des sapeurs-pompiers de France – Mondial Secours & Protection 2027",
                  "startDate": "2027-10-13", "endDate": "2027-10-16", "eventStatus": "https://schema.org/EventScheduled",
                  "eventAttendanceMode": "https://schema.org/OfflineEventAttendanceMode",
                  "location": {"@type": "Place", "name": "Parc des expositions de Bordeaux",
                               "address": {"@type": "PostalAddress", "addressLocality": "Bordeaux", "addressCountry": "FR"}},
                  "organizer": {"@type": "Organization", "name": "Fédération nationale des sapeurs-pompiers de France", "url": "https://www.pompiers.fr"},
                  "url": "https://mondialsp2027.pompiers.fr/", "image": img_de(page), "description": desc})
    return {"@context": "https://schema.org", "@graph": g}


def bloc(page, url, titre, desc):
    ld = json.dumps(jsonld(page, url, titre, desc), ensure_ascii=False).replace("</", "<\\/")
    return "<!--seo-->\n" + "\n".join([
        f'<link rel="canonical" href="{url}">',
        '<meta property="og:site_name" content="SSSM.FR">',
        '<meta property="og:locale" content="fr_FR">',
        f'<meta property="og:image" content="{img_de(page)}">',
        '<meta property="og:image:width" content="1200">', '<meta property="og:image:height" content="630">',
        '<meta property="og:image:alt" content="SSSM.FR, officiers de santé sapeurs-pompiers">',
        '<meta name="twitter:card" content="summary_large_image">',
        f'<script type="application/ld+json">{ld}</script>']) + "\n<!--/seo-->"


def setmeta(s, attr, name, val):
    """Remplace ou ajoute <meta attr="name" content="…">"""
    pat = re.compile(rf'<meta {attr}="{re.escape(name)}" content="[^"]*">')
    tag = f'<meta {attr}="{name}" content="{e(val)}">'
    return pat.sub(lambda m: tag, s, count=1) if pat.search(s) else s.replace("</head>", tag + "\n</head>", 1)


THEMES = {"Textes officiels": "#9e0c24", "Formation": "#14263b", "Santé des sapeurs-pompiers": "#0b5d63", "Congrès et vie des SSSM": "#8a5a12"}
MOIS = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"]


def fdate(d):
    p = d.split("-")
    jour = "" if len(p) < 3 else ("1er" if int(p[2]) == 1 else str(int(p[2]))) + " "
    return f"{jour}{MOIS[int(p[1]) - 1]} {p[0]}"


def actus_html(limit=None):
    a = sorted(json.loads((ROOT / "actualites.json").read_text("utf-8")), key=lambda n: n["date"], reverse=True)
    return "".join(
        f'<article class="card actu"><div class="when"><span class="tag" style="background:{THEMES.get(n["theme"], "#14263b")}">{e(n["theme"])}</span> {fdate(n["date"])}</div>'
        f'<h3>{e(n["titre"])}</h3><p>{e(n["texte"])}</p><a class="more" href="{e(n["url"])}" rel="noopener">Source : {e(n["source"])} →</a></article>'
        for n in a[:limit])


METIERS = {"Médecin": "#9e0c24", "Infirmier": "#0b5d63", "Pharmacien": "#14263b", "Psychologue": "#6a3d8f", "Vétérinaire": "#8a5a12", "Cadre de santé": "#2f6b2f"}


SECTIONS = [("medecins", "Médecins", ["Médecin"]), ("infirmiers", "Infirmiers et cadres de santé", ["Infirmier", "Cadre de santé"]),
            ("pharmaciens", "Pharmaciens", ["Pharmacien"]), ("psychologues", "Psychologues", ["Psychologue"]), ("veterinaires", "Vétérinaires", ["Vétérinaire"])]


def emplois_html(accueil=False):
    auj = date.today().isoformat()
    a = [o for o in json.loads((ROOT / "emplois.json").read_text("utf-8")) if not o["limite"] or o["limite"] >= auj]
    if accueil:
        a = sorted(a, key=lambda o: o["publie"] or "", reverse=True)[:3]
    else:
        a = sorted(a, key=lambda o: o["limite"] or "9999")
    out = []
    for o in a:
        dates = (f'<li><b>Candidature avant le</b> {fdate(o["limite"])}</li>' if o["limite"] else "<li><b>Date limite</b> : voir l’annonce</li>")
        if o["prise"]:
            dates += f'<li><b>Prise de poste</b> {fdate(o["prise"])}</li>'
        lieu = " – " + e(o["lieu"]) if o["lieu"] else ""
        out.append(f'<article class="card job"><div class="when"><span class="tag" style="background:{METIERS.get(o["metier"], "#14263b")}">{e(o["metier"])}</span> {e(o["departement"])}</div>'
                   f'<h3><a href="{offre_page(o)}">{e(o["intitule"])}</a></h3><p class="emp">{e(o["employeur"])}{lieu}</p><p>{e(o["details"])}</p><ul class="dates">{dates}</ul>'
                   f'<a class="more" href="{e(o["url"])}" rel="noopener">Voir l’annonce →</a></article>')
    if accueil:
        return "".join(out), len(a)
    html_secs = []
    for sid, titre, ms in SECTIONS:
        cartes = [c for o, c in zip(a, out) if o["metier"] in ms]
        corps = f'<div class="grid g2 actu-list">{"".join(cartes)}</div>' if cartes else '<p class="none">Aucune offre en cours repérée cette semaine.</p>'
        html_secs.append(f'<section class="job-sec" id="{sid}"><h2 class="section-title">{titre} <span class="nb">{len(cartes)}</span></h2>{corps}</section>')
    return "".join(html_secs), len(a)


TYPES = {"Concours": "#9e0c24", "Congrès": "#14263b", "Formation": "#0b5d63"}
SEC_AGENDA = [("concours", "Concours de la filière santé", "Concours"), ("congres", "Congrès et journées", "Congrès"), ("formations", "Formations", "Formation")]


def agenda_html(accueil=False):
    auj = date.today().isoformat()
    a = [o for o in json.loads((ROOT / "agenda.json").read_text("utf-8")) if not (o["fin"] or o["date"]) or (o["fin"] or o["date"]) >= auj]
    a.sort(key=lambda o: (not o.get("partenaire"), o["date"] or "9999"))
    def carte(o):
        p = o.get("partenaire")
        lieu = f'<p class="lieu">{e(o["lieu"])}</p>' if o["lieu"] else ""
        badge = '<span class="tag sp">Partenaire</span>' if p else ""
        lien = "Programme et inscription" if p else "En savoir plus"
        return (f'<article class="card job{" partner" if p else ""}"><div class="when"><span class="tag" style="background:{TYPES.get(o["type"], "#14263b")}">{e(o["type"])}</span>{badge}</div>'
                f'<h3>{e(o["titre"])}</h3><p class="emp">{e(o["quand"])}</p>{lieu}<p>{e(o["details"])}</p>{f'<a class="more" href="{e(o["page"])}">Notre page dédiée →</a> ' if o.get("page") else ""}<a class="more" href="{e(o["url"])}" rel="noopener">{lien} →</a></article>')
    if accueil:
        return "".join(carte(o) for o in [o for o in a if o["date"]][:3])
    out = []
    for sid, titre, ty in SEC_AGENDA:
        l = [o for o in a if o["type"] == ty]
        corps = f'<div class="grid g2 actu-list">{"".join(carte(o) for o in l)}</div>' if l else '<p class="none">Aucun rendez-vous annoncé pour l’instant.</p>'
        out.append(f'<section class="job-sec" id="{sid}"><h2 class="section-title">{titre} <span class="nb">{len(l)}</span></h2>{corps}</section>')
    return "".join(out)


def slug(t):
    import unicodedata
    t = unicodedata.normalize("NFKD", t).encode("ascii", "ignore").decode().lower()
    return re.sub(r"[^a-z0-9]+", "-", t).strip("-")[:70].strip("-")


def offre_page(o):
    """Nom de la page dédiée à une offre (emploi-<intitulé>-<département>-<id>.html)"""
    import hashlib
    dep = re.search(r"\((\w+)\)", o["departement"])
    return f'emploi-{slug(o["intitule"])}-{dep.group(1).lower() if dep else "fr"}-{hashlib.sha1(o["url"].encode()).hexdigest()[:6]}.html'


def offres_actives():
    auj = date.today().isoformat()
    return [o for o in json.loads((ROOT / "emplois.json").read_text("utf-8")) if not o["limite"] or o["limite"] >= auj]


def ecrire_offres():
    """Une page par offre en cours (lisible par Google pour l'emploi), avec données JobPosting.
    Les pages des offres expirées sont supprimées."""
    src = (ROOT / "emploi.html").read_text("utf-8")
    top = src[:src.index("<title>")]
    hdr = src[src.index("</head>"):src.index("<main>") + len("<main>")].replace(' aria-current="page"', '').replace('<a href="emploi.html">', '<a href="emploi.html" aria-current="page">')
    foot = src[src.index("</main>"):].replace('<script src="emploi.js"></script>', '')
    faites = set()
    for o in offres_actives():
        p = offre_page(o); faites.add(p)
        url = f"{SITE}/{p}"
        titre = f'{o["intitule"]} – {o["employeur"]} ({o["departement"]}) | Emploi SSSM.FR'
        desc = f'{o["metier"]} de sapeur-pompier : {o["intitule"]}, {o["employeur"]}' + (f', candidature avant le {fdate(o["limite"])}' if o["limite"] else '') + '.'
        texte = f'<p>{e(o["details"])}</p><p>Poste {"d’" if o["metier"][0] in "AEIOUÉaeiou" else "de "}{e(o["metier"].lower())} au service de santé et de secours médical (SSSM) : {e(o["employeur"])}{", " + e(o["lieu"]) if o["lieu"] else ""}, {e(o["departement"])}.</p>'
        jp = {"@context": "https://schema.org", "@type": "JobPosting", "title": o["intitule"],
              "description": texte + "<p>Conditions complètes et candidature sur l’annonce d’origine.</p>",
              "datePosted": o["publie"] or date.today().isoformat(),
              "hiringOrganization": {"@type": "Organization", "name": o["employeur"]},
              "jobLocation": {"@type": "Place", "address": {"@type": "PostalAddress", "addressLocality": o["lieu"] or o["departement"].split(" (")[0],
                              "addressRegion": o["departement"].split(" (")[0], "addressCountry": "FR"}},
              "directApply": False, "url": url, "occupationalCategory": o["metier"]}
        if o["limite"]:
            jp["validThrough"] = o["limite"] + "T23:59:00+01:00"
        dates = (f'<li><b>Candidature avant le</b> {fdate(o["limite"])}</li>' if o["limite"] else "<li><b>Date limite</b> : voir l’annonce</li>")
        if o["prise"]:
            dates += f'<li><b>Prise de poste</b> {fdate(o["prise"])}</li>'
        if o["publie"]:
            dates += f'<li><b>Repérée le</b> {fdate(o["publie"])}</li>'
        ld = json.dumps(jp, ensure_ascii=False).replace("</", "<\\/")
        head = (f'<title>{e(titre)}</title>\n<meta name="description" content="{e(desc)}">\n'
                f'<meta property="og:title" content="{e(titre)}">\n<meta property="og:description" content="{e(desc)}">\n'
                f'<meta property="og:type" content="website">\n<meta property="og:url" content="{url}">\n'
                f'<link rel="icon" href="/favicon.ico" sizes="48x48">\n<link rel="icon" href="assets/favicon.svg" type="image/svg+xml">\n<link rel="apple-touch-icon" href="/apple-touch-icon.png">\n'
                '<link rel="preconnect" href="https://fonts.googleapis.com"><link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>\n'
                '<link href="https://fonts.googleapis.com/css2?family=Fraunces:opsz,wght@9..144,600&family=Inter:wght@400;500;600;700;800&display=swap" rel="stylesheet">\n'
                '<link rel="stylesheet" href="assets/style.css">\n'
                f'<link rel="canonical" href="{url}">\n<meta property="og:site_name" content="SSSM.FR">\n<meta property="og:locale" content="fr_FR">\n'
                f'<meta property="og:image" content="{img_de("emploi.html")}">\n<meta name="twitter:card" content="summary_large_image">\n'
                f'<script type="application/ld+json">{ld}</script>\n')
        main_ = (f'\n<section class="page-head has-photo ph-2"><div class="wrap">\n  <div class="crumb"><a href="emploi.html">Emploi</a> › {e(o["metier"])}</div>\n'
                 f'  <h1>{e(o["intitule"])}</h1>\n  <p>{e(o["employeur"])}{" – " + e(o["lieu"]) if o["lieu"] else ""} · {e(o["departement"])}</p>\n</div></section>\n'
                 f'<section><div class="wrap"><article class="card job" style="margin-top:28px"><div class="when"><span class="tag" style="background:{METIERS.get(o["metier"], "#14263b")}">{e(o["metier"])}</span> {e(o["departement"])}</div>'
                 f'{texte}<ul class="dates">{dates}</ul><a class="btn btn-primary" href="{e(o["url"])}" rel="noopener">Voir l’annonce et candidater →</a></article>'
                 '<p class="source" style="margin-top:18px">Offre repérée par SSSM.FR sur une plateforme publique d’annonces. Vérifiez toujours les conditions et la date limite sur l’annonce d’origine.</p>'
                 '<p style="margin-top:18px"><a class="btn" href="emploi.html">Toutes les offres du SSSM</a></p></div></section>\n')
        (ROOT / p).write_text(top + head + hdr + main_ + foot, "utf-8")
    # le nom de la page dédiée est aussi noté dans emplois.json, pour emploi.js
    tout = json.loads((ROOT / "emplois.json").read_text("utf-8"))
    for o in tout:
        o["page"] = offre_page(o) if offre_page(o) in faites else ""
    (ROOT / "emplois.json").write_text("[\n" + ",\n".join(json.dumps(o, ensure_ascii=False) for o in tout) + "\n]\n", "utf-8")
    for f in ROOT.glob("emploi-*.html"):
        if f.name not in faites:
            f.unlink()
    print(f"✓ {len(faites)} pages d'offres")
    return sorted(faites)


def dep_page(d):
    return f'sssm-sdis-{d["code"]}-{slug(d["nom"])}.html'


def ecrire_departements():
    """Une page par département (sdis.json) : SDIS, offres en cours, liens utiles ; plus une page d'index."""
    deps = json.loads((ROOT / "sdis.json").read_text("utf-8"))
    src = (ROOT / "emploi.html").read_text("utf-8")
    top = src[:src.index("<title>")]
    hdr = src[src.index("</head>"):src.index("<main>") + len("<main>")].replace(' aria-current="page"', '')
    foot = src[src.index("</main>"):].replace('<script src="emploi.js"></script>', '')
    offres = offres_actives()
    pages = []
    def head(titre, desc, url, ld):
        return (f'<title>{e(titre)}</title>\n<meta name="description" content="{e(desc)}">\n'
                f'<meta property="og:title" content="{e(titre)}">\n<meta property="og:description" content="{e(desc)}">\n'
                f'<meta property="og:type" content="website">\n<meta property="og:url" content="{url}">\n'
                '<link rel="icon" href="/favicon.ico" sizes="48x48">\n<link rel="icon" href="assets/favicon.svg" type="image/svg+xml">\n<link rel="apple-touch-icon" href="/apple-touch-icon.png">\n'
                '<link rel="preconnect" href="https://fonts.googleapis.com"><link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>\n'
                '<link href="https://fonts.googleapis.com/css2?family=Fraunces:opsz,wght@9..144,600&family=Inter:wght@400;500;600;700;800&display=swap" rel="stylesheet">\n'
                '<link rel="stylesheet" href="assets/style.css">\n'
                f'<link rel="canonical" href="{url}">\n<meta property="og:site_name" content="SSSM.FR">\n<meta property="og:locale" content="fr_FR">\n'
                f'<meta property="og:image" content="{img_de("index.html")}">\n<meta name="twitter:card" content="summary_large_image">\n'
                f'<script type="application/ld+json">{json.dumps(ld, ensure_ascii=False).replace("</", "<\\/")}</script>\n')
    for d in deps:
        p = dep_page(d); pages.append(p); url = f"{SITE}/{p}"
        sdis = d.get("sigle") or "SDIS"
        nom_sdis = f'{sdis} {d["de"]}'
        mes = [o for o in offres if o["departement"].endswith(f'({d["code"]})')]
        titre = f'SSSM du {nom_sdis} ({d["code"]}) : recrutement santé, offres, volontariat – SSSM.FR'
        desc = f'Médecin, infirmier, pharmacien sapeur-pompier en {d["nom"]} ({d["code"]}) : offres d’emploi en cours au service de santé et de secours médical du {nom_sdis}, volontariat et concours.'
        ld = {"@context": "https://schema.org", "@type": "WebPage", "name": titre, "url": url, "inLanguage": "fr",
              "breadcrumb": {"@type": "BreadcrumbList", "itemListElement": [
                  {"@type": "ListItem", "position": 1, "name": "Accueil", "item": SITE + "/"},
                  {"@type": "ListItem", "position": 2, "name": "Le SSSM par département", "item": SITE + "/sssm-par-departement.html"},
                  {"@type": "ListItem", "position": 3, "name": d["nom"], "item": url}]}}
        cartes = "".join(
            f'<article class="card job"><div class="when"><span class="tag" style="background:{METIERS.get(o["metier"], "#14263b")}">{e(o["metier"])}</span></div>'
            f'<h3><a href="{offre_page(o)}">{e(o["intitule"])}</a></h3><p class="emp">{e(o["employeur"])}{" – " + e(o["lieu"]) if o["lieu"] else ""}</p>'
            f'<ul class="dates">{"<li><b>Candidature avant le</b> " + fdate(o["limite"]) + "</li>" if o["limite"] else "<li><b>Date limite</b> : voir l’annonce</li>"}</ul>'
            f'<a class="more" href="{offre_page(o)}">Détails de l’offre →</a></article>' for o in mes)
        bloc_offres = (f'<div class="grid g2 actu-list">{cartes}</div>' if mes else
                       f'<p class="none">Aucune offre en cours repérée cette semaine pour le {e(nom_sdis)}. La liste est mise à jour chaque dimanche.</p>')
        site = (f'<p><a class="btn btn-primary" href="{e(d["site"])}" rel="noopener">Site officiel du {e(nom_sdis)} →</a></p>' if d["site"] else
                f'<p>Pour vous engager ou postuler, adressez-vous directement au {e(nom_sdis)}.</p>')
        main_ = (f'\n<section class="page-head has-photo ph-2"><div class="wrap">\n  <div class="crumb"><a href="sssm-par-departement.html">Le SSSM par département</a> › {e(d["nom"])}</div>\n'
                 f'  <h1>Le SSSM du {e(nom_sdis)} ({d["code"]})</h1>\n'
                 f'  <p>Médecins, infirmiers, pharmaciens, vétérinaires et psychologues sapeurs-pompiers en {e(d["nom"])} : les postes ouverts au service de santé et de secours médical, et comment rejoindre le SSSM comme volontaire.</p>\n</div></section>\n'
                 f'<section><div class="wrap"><h2 class="section-title">Offres en cours <span class="nb">{len(mes)}</span></h2>{bloc_offres}\n'
                 f'<h2 class="section-title" style="margin-top:34px">S’engager comme volontaire</h2><p>Les médecins, pharmaciens, infirmiers, vétérinaires et psychologues peuvent s’engager au SSSM comme sapeurs-pompiers volontaires, pour cinq ans renouvelables, après une visite d’aptitude. Les étudiants peuvent aussi s’engager avant leur diplôme.</p>{site}'
                 '<div class="links" style="margin-top:18px"><a class="link" href="integrer.html"><div><b>Intégrer le SSSM</b><span>La démarche pas à pas</span></div></a>'
                 '<a class="link" href="formation-initiale-sssm-volontaire.html"><div><b>Formation initiale</b><span>Le parcours des volontaires du SSSM</span></div></a>'
                 '<a class="link" href="volontaire.html"><div><b>Le volontaire en pratique</b><span>Indemnités, employeur, retraite</span></div></a>'
                 '<a class="link" href="agenda.html#concours"><div><b>Concours</b><span>Médecin, pharmacien, infirmier de SPP</span></div></a></div>'
                 '<p class="source" style="margin-top:18px">SSSM.FR est un site d’information indépendant, sans lien officiel avec les SDIS. Vérifiez toujours les informations auprès du SDIS concerné.</p></div></section>\n')
        (ROOT / p).write_text(top + head(titre, desc, url, ld) + hdr + main_ + foot, "utf-8")
    # index
    url = f"{SITE}/sssm-par-departement.html"
    titre = "Le SSSM par département : recrutement des sapeurs-pompiers de santé – SSSM.FR"
    desc = "Les services de santé et de secours médical (SSSM) des SDIS par département : offres d’emploi en cours, volontariat, sites officiels."
    liste = "".join(f'<a class="link" href="{dep_page(d)}"><div><b>{e(d["nom"])} ({d["code"]})</b><span>SSSM du {e((d.get("sigle") or "SDIS") + " " + d["de"])}</span></div></a>' for d in deps)
    main_ = ('\n<section class="page-head has-photo ph-2"><div class="wrap">\n  <div class="crumb">Mise à jour chaque semaine</div>\n  <h1>Le SSSM par département</h1>\n'
             '  <p>Chaque SDIS a son service de santé et de secours médical. Retrouvez, département par département, les postes ouverts et les liens utiles pour vous engager. La liste s’enrichit chaque semaine.</p>\n</div></section>\n'
             f'<section><div class="wrap"><div class="links">{liste}</div>'
             '<p class="source" style="margin-top:18px">Votre département n’apparaît pas encore ? Écrivez à <a href="mailto:contact@sssm.fr">contact@sssm.fr</a>.</p></div></section>\n')
    (ROOT / "sssm-par-departement.html").write_text(top + head(titre, desc, url, {"@context": "https://schema.org", "@type": "CollectionPage", "name": titre, "url": url, "inLanguage": "fr"}) + hdr + main_ + foot, "utf-8")
    pages.append("sssm-par-departement.html")
    vus = set(pages)
    for f in ROOT.glob("sssm-sdis-*.html"):
        if f.name not in vus:
            f.unlink()
    print(f"✓ {len(pages) - 1} pages départementales + index")
    return pages


def main():
    for page, (titre, desc) in PAGES.items():
        f = ROOT / page
        s = f.read_text("utf-8")
        url = SITE + "/" + ("" if page == "index.html" else page)
        s = re.sub(r"<title>[^<]*</title>", lambda m: f"<title>{e(titre)}</title>", s, count=1)
        s = re.sub(r"\n?<!--seo-->.*?<!--/seo-->", "", s, flags=re.S)
        s = setmeta(s, "name", "description", desc)
        s = setmeta(s, "property", "og:title", titre)
        s = setmeta(s, "property", "og:description", desc)
        s = setmeta(s, "property", "og:type", "website")
        s = setmeta(s, "property", "og:url", url)
        s = s.replace("</head>", bloc(page, url, titre, desc) + "\n</head>", 1)
        if page in ("index.html", "actualites.html"):
            pre = actus_html(3 if page == "index.html" else None)
            s = re.sub(r"<!--pre-->.*?<!--/pre-->", lambda m: f"<!--pre-->{pre}<!--/pre-->", s, count=1, flags=re.S)
        if page in ("index.html", "agenda.html"):
            pre = agenda_html(page == "index.html")
            s = re.sub(r"<!--pre-agenda-->.*?<!--/pre-agenda-->", lambda m: f"<!--pre-agenda-->{pre}<!--/pre-agenda-->", s, count=1, flags=re.S)
        if page in ("index.html", "emploi.html"):
            pre = emplois_html(page == "index.html")[0]
            s = re.sub(r"<!--pre-emploi-->.*?<!--/pre-emploi-->", lambda m: f"<!--pre-emploi-->{pre}<!--/pre-emploi-->", s, count=1, flags=re.S)
            if page == "emploi.html":
                auj = date.today().isoformat()
                ok = [o for o in json.loads((ROOT / "emplois.json").read_text("utf-8")) if not o["limite"] or o["limite"] >= auj]
                chips = "".join(f'<a class="chip" href="#{sid}">{t} ({sum(o["metier"] in ms for o in ok)})</a>' for sid, t, ms in SECTIONS)
                s = re.sub(r'<div class="chips" id="chips-emploi">.*?</div>', lambda m: f'<div class="chips" id="chips-emploi">{chips}</div>', s, count=1, flags=re.S)
            s = re.sub(r'<span id="nb-emplois">[^<]*</span>', f'<span id="nb-emplois">{emplois_html()[1]}</span>', s)
        f.write_text(s, "utf-8")
        print("✓", page)

    offres = ecrire_offres() + ecrire_departements()

    # la page 404 ne doit pas être indexée
    p404 = ROOT / "404.html"
    s = p404.read_text("utf-8")
    if 'name="robots"' not in s:
        p404.write_text(s.replace("</head>", '<meta name="robots" content="noindex">\n</head>', 1), "utf-8")

    def lastmod(p):
        st = subprocess.run(["git", "-C", str(ROOT), "status", "--porcelain", "--", p], capture_output=True, text=True).stdout.strip()
        out = subprocess.run(["git", "-C", str(ROOT), "log", "-1", "--format=%cs", "--", p], capture_output=True, text=True).stdout.strip()
        return date.today().isoformat() if st or not out else out
    xml = ['<?xml version="1.0" encoding="UTF-8"?>', '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">']
    for p in PAGES:
        xml.append(f"  <url><loc>{SITE}/{'' if p == 'index.html' else p}</loc><lastmod>{lastmod(p)}</lastmod></url>")
    for p in offres:
        xml.append(f"  <url><loc>{SITE}/{p}</loc><lastmod>{date.today().isoformat()}</lastmod></url>")
    xml.append("</urlset>")
    (ROOT / "sitemap.xml").write_text("\n".join(xml) + "\n", "utf-8")
    print("✓ sitemap.xml (sans les anciennes adresses qui redirigent)")


if __name__ == "__main__":
    main()
