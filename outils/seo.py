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
    "index.html": ("SSSM : le service de santé et de secours médical des sapeurs-pompiers – SSSM.FR",
                   "Médecins, infirmiers, pharmaciens, vétérinaires et psychologues sapeurs-pompiers : missions du service de santé et de secours médical (SSSM) et comment le rejoindre."),
    "le-sssm.html": ("Le SSSM des sapeurs-pompiers : missions, histoire, cadre juridique – SSSM.FR",
                     "Le service de santé et de secours médical (SSSM) des sapeurs-pompiers : histoire, missions, chiffres clés et cadre juridique, dont la loi du 7 avril 2026."),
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
    "volontaire.html": ("Sapeur-pompier volontaire au SSSM : indemnités, absences, retraite – SSSM.FR",
                        "Indemnité horaire, fiscalité, autorisations d'absence, convention avec l'employeur, accident en service, trimestres de retraite, NPFR : le volontaire au SSSM en pratique."),
    "ressources.html": ("Vacances de postes, congrès et formations SSSM – SSSM.FR",
                        "Vacances de postes, congrès, formations, statistiques et publications pour les médecins, infirmiers et pharmaciens sapeurs-pompiers du SSSM."),
    "contact.html": ("Contact et mentions légales – SSSM.FR",
                     "Contacter SSSM.FR, site d'information indépendant des officiers de santé sapeurs-pompiers : une question, une information à partager ou un congrès à signaler."),
}
NOMS = {"le-sssm.html": "Le SSSM", "medecin-sapeur-pompier.html": "Médecin sapeur-pompier", "infirmier-sapeur-pompier.html": "Infirmier sapeur-pompier", "pharmacien-sapeur-pompier.html": "Pharmacien sapeur-pompier", "veterinaire-sapeur-pompier.html": "Vétérinaire sapeur-pompier", "psychologue-sapeur-pompier.html": "Psychologue sapeur-pompier", "integrer.html": "Intégrer le SSSM", "actualites.html": "Actualités", "emploi.html": "Emploi", "agenda.html": "Agenda", "congres-national-sapeurs-pompiers-2027.html": "Congrès national 2027", "volontaire.html": "Le volontaire en pratique", "ressources.html": "Ressources", "contact.html": "Contact"}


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
                f'<link rel="icon" href="assets/favicon.svg" type="image/svg+xml">\n'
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

    offres = ecrire_offres()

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
