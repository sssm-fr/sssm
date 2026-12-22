#!/usr/bin/env python3
"""
Pages métiers de sssm.fr (médecin, infirmier, pharmacien, vétérinaire, psychologue sapeur-pompier).
Le contenu est ici ; l'en-tête et le pied de page sont repris de le-sssm.html.
Après modification :  python3 outils/metiers.py && python3 outils/seo.py
Sources réglementaires : code de la sécurité intérieure, art. R723-52 et R723-79 à R723-85 (Légifrance).
"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LEGI = "https://www.legifrance.gouv.fr/codes/section_lc/LEGITEXT000025503132/LEGISCTA000029656660/"
FNSPF = "https://www.pompiers.fr"

COMMUN_DEMARCHE = """
    <h2 id="demarche">La démarche pour devenir volontaire</h2>
    <ol>
      <li><strong>Contactez le service de santé (SSSM) du SDIS</strong> de votre département de résidence ou d’exercice : un premier échange avec le médecin-chef ou son équipe permet de voir les besoins locaux.</li>
      <li><strong>Constituez votre dossier</strong> : diplômes{ordre}, pièces administratives.</li>
      <li><strong>Passez la visite d’aptitude médicale</strong> réalisée par le service de santé du SDIS.</li>
      <li><strong>Signez votre engagement</strong>, pour cinq ans renouvelables, et suivez la formation initiale adaptée à votre métier.</li>
      <li><strong>Prenez vos premières gardes ou astreintes</strong>, selon vos disponibilités et l’organisation du département.</li>
    </ol>
    <p>Les coordonnées des SDIS figurent sur le site de la <a href="{fnspf}" rel="noopener">Fédération nationale des sapeurs-pompiers de France</a>. Les modalités de recrutement et de formation varient d’un département à l’autre.</p>
    <div class="callout"><strong>Volontariat et activité professionnelle.</strong> Le volontariat se cumule avec votre exercice principal, hospitalier, salarié ou libéral : vous donnez le temps dont vous disposez. Les activités de sapeur-pompier volontaire sont indemnisées par des indemnités horaires, exonérées d’impôt sur le revenu et de prélèvements sociaux.</div>
"""

M = {
 "medecin-sapeur-pompier.html": dict(
  nom="Médecin", titre="Devenir médecin sapeur-pompier",
  chapo="Médecin sapeur-pompier volontaire ou professionnel : missions, grades, conditions et démarches pour rejoindre le SSSM.",
  ordre=", inscription à l’Ordre des médecins",
  corps="""
    <h2 id="missions">Les missions du médecin sapeur-pompier</h2>
    <p>Le médecin de sapeurs-pompiers exerce dans les deux grands domaines du service de santé et de secours médical (SSSM) : la santé des sapeurs-pompiers et le secours à la population.</p>
    <ul>
      <li><strong>Aptitude et prévention</strong> : visites d’aptitude médicale des sapeurs-pompiers volontaires et professionnels, médecine de prévention, suivi de la condition physique.</li>
      <li><strong>Secours médical</strong> : renfort médical de proximité, médicalisation des victimes dans l’attente ou en complément d’une équipe SMUR, selon l’organisation du département.</li>
      <li><strong>Soutien sanitaire</strong> des interventions longues ou à risque (feux de forêt, sauvetages, risques technologiques) et soins aux sapeurs-pompiers blessés.</li>
      <li><strong>Plans de secours et situations exceptionnelles</strong> : nombreuses victimes, catastrophes, grands rassemblements.</li>
      <li><strong>Formation</strong> des sapeurs-pompiers au secourisme et aux gestes d’urgence.</li>
    </ul>

    <h2 id="volontaire">Médecin sapeur-pompier volontaire</h2>
    <p>C’est la voie de la très grande majorité des médecins de sapeurs-pompiers.</p>
    <ul>
      <li><strong>Grade d’entrée</strong> : les médecins sont engagés au grade de <strong>médecin capitaine</strong> et ont la qualité d’officier.</li>
      <li><strong>Étudiants en médecine</strong> : dès le deuxième cycle, ils peuvent être engagés comme <strong>médecin aspirant</strong> ; en troisième cycle, comme <strong>médecin lieutenant</strong>. Ils deviennent capitaines dès qu’ils peuvent exercer la médecine. Un tutorat par un médecin de sapeurs-pompiers est obligatoire.</li>
      <li><strong>Avancement</strong> : commandant après cinq ans comme capitaine, puis lieutenant-colonel et colonel, à raison de cinq ans dans chaque grade.</li>
      <li><strong>Limite d’âge</strong> : l’engagement prend fin à 72 ans.</li>
    </ul>

    <h2 id="professionnel">Médecin sapeur-pompier professionnel</h2>
    <p>Le concours sur titres est organisé par un centre de gestion de la fonction publique territoriale (le CDG 63 pour la session 2027). Il comporte un entretien avec un jury. Les lauréats sont inscrits sur une liste d’aptitude et postulent ensuite sur les postes vacants des SDIS. <a href="concours-medecin-pharmacien-sapeur-pompier-professionnel.html">Dates, conditions et épreuve du concours 2027 →</a></p>
""",
  faq=[("Peut-on être médecin sapeur-pompier volontaire en étant interne ?", "Oui. Un étudiant admis en troisième cycle peut être nommé médecin lieutenant ; il peut exercer seul certaines missions dès qu’il est autorisé à effectuer des remplacements. Il devient médecin capitaine dès qu’il peut exercer la médecine."),
       ("Faut-il être urgentiste ?", "Non. Le SSSM accueille des médecins de toutes spécialités, généralistes comme spécialistes : l’aptitude et la prévention occupent une grande place, et une formation adaptée prépare aux missions de secours."),
       ("Combien de temps faut-il donner ?", "C’est vous qui fixez vos disponibilités avec le SDIS : gardes, astreintes, visites d’aptitude ou soutien sanitaire ponctuel. Le volontariat se cumule avec votre exercice principal.")]),

 "infirmier-sapeur-pompier.html": dict(
  nom="Infirmier", titre="Devenir infirmier sapeur-pompier",
  chapo="Infirmier ou infirmière sapeur-pompier volontaire ou professionnel : missions, protocoles de soins d’urgence, grades et démarches.",
  ordre=" (diplôme d’État d’infirmier), inscription à l’Ordre des infirmiers",
  corps="""
    <h2 id="missions">Les missions de l’infirmier sapeur-pompier</h2>
    <p>L’infirmier de sapeurs-pompiers (ISP) fait le lien entre les premiers secours apportés par les équipes de sapeurs-pompiers et la prise en charge médicale.</p>
    <ul>
      <li><strong>Soins d’urgence</strong> : prise en charge des victimes en intervention, notamment de la douleur, en appliquant des protocoles infirmiers de soins d’urgence établis et signés par le médecin-chef du SDIS, après une formation spécifique.</li>
      <li><strong>Soutien sanitaire</strong> des interventions et soins aux sapeurs-pompiers.</li>
      <li><strong>Aptitude et prévention</strong> : participation aux visites d’aptitude et au suivi de la santé des sapeurs-pompiers.</li>
      <li><strong>Pharmacie et matériel</strong> : contribution à la gestion des produits de santé et des équipements, selon les départements.</li>
      <li><strong>Formation</strong> des sapeurs-pompiers aux gestes d’urgence.</li>
    </ul>

    <h2 id="volontaire">Infirmier sapeur-pompier volontaire</h2>
    <ul>
      <li><strong>Grade d’entrée</strong> : les infirmiers sont engagés au grade d’<strong>infirmier</strong> de sapeurs-pompiers volontaires et ont la qualité d’officier.</li>
      <li><strong>Étudiants en soins infirmiers</strong> : admis en troisième année, ils peuvent être engagés comme <strong>infirmier aspirant</strong>, avec un tutorat obligatoire. Ils sont nommés infirmiers dès qu’ils peuvent exercer.</li>
      <li><strong>Avancement</strong> : <strong>infirmier principal</strong> après cinq ans, puis <strong>infirmier en chef</strong> après cinq ans de plus. Ce délai peut être ramené à trois ans pour un titulaire du diplôme de cadre de santé exerçant une responsabilité particulière au sein du service de santé.</li>
      <li><strong>Limite d’âge</strong> : l’engagement prend fin à 70 ans.</li>
    </ul>

    <h2 id="professionnel">Infirmier sapeur-pompier professionnel</h2>
    <p>Le concours sur titres d’infirmier de sapeurs-pompiers professionnels est organisé par un centre de gestion de la fonction publique territoriale (le CDG 06 pour la session 2027). <a href="concours-infirmier-sapeur-pompier-professionnel.html">Dates et conditions du concours 2027 →</a> Les lauréats postulent ensuite sur les postes ouverts par les SDIS.</p>
""",
  faq=[("Faut-il de l’expérience en urgence ?", "Elle est appréciée mais pas toujours exigée : la formation initiale et un temps d’encadrement par des infirmiers et médecins expérimentés préparent aux interventions. Les attentes varient selon les SDIS."),
       ("Un étudiant infirmier peut-il s’engager ?", "Oui, dès son admission en troisième année, comme infirmier aspirant, avec un tutorat par un infirmier de sapeurs-pompiers."),
       ("Les infirmiers libéraux peuvent-ils devenir sapeurs-pompiers volontaires ?", "Oui. Le volontariat est ouvert aux infirmiers quel que soit leur mode d’exercice, hospitalier, salarié ou libéral.")]),

 "pharmacien-sapeur-pompier.html": dict(
  nom="Pharmacien", titre="Devenir pharmacien sapeur-pompier",
  chapo="Pharmacien sapeur-pompier volontaire ou professionnel : pharmacie à usage intérieur du SDIS, risques NRBC, grades et démarches.",
  ordre=", inscription à l’Ordre des pharmaciens",
  corps="""
    <h2 id="missions">Les missions du pharmacien sapeur-pompier</h2>
    <ul>
      <li><strong>Pharmacie à usage intérieur (PUI) du SDIS</strong> : approvisionnement, gestion et contrôle des médicaments, de l’oxygène médical et des dispositifs médicaux utilisés en intervention.</li>
      <li><strong>Hygiène et risque infectieux</strong> : désinfection des matériels et des véhicules, protection des sapeurs-pompiers.</li>
      <li><strong>Risques technologiques et NRBC</strong> : conseil en toxicologie, décontamination, appui aux interventions impliquant des produits dangereux.</li>
      <li><strong>Soutien sanitaire</strong> des interventions et <strong>formation</strong> des sapeurs-pompiers.</li>
    </ul>

    <h2 id="volontaire">Pharmacien sapeur-pompier volontaire</h2>
    <ul>
      <li><strong>Grade d’entrée</strong> : <strong>pharmacien capitaine</strong>, avec la qualité d’officier.</li>
      <li><strong>Étudiants en pharmacie</strong> : en deuxième cycle, ils peuvent être engagés comme <strong>pharmacien aspirant</strong> ; en troisième cycle, comme <strong>pharmacien lieutenant</strong>. Ils deviennent capitaines dès qu’ils peuvent exercer, avec un tutorat obligatoire d’ici là.</li>
      <li><strong>Avancement</strong> : commandant après cinq ans comme capitaine, puis lieutenant-colonel et colonel, à raison de cinq ans dans chaque grade.</li>
      <li><strong>Limite d’âge</strong> : l’engagement prend fin à 72 ans.</li>
    </ul>

    <h2 id="professionnel">Pharmacien sapeur-pompier professionnel</h2>
    <p>Le concours sur titres, commun aux médecins et aux pharmaciens, est organisé par un centre de gestion de la fonction publique territoriale (le CDG 63 pour la session 2027). <a href="concours-medecin-pharmacien-sapeur-pompier-professionnel.html">Dates, conditions et épreuve du concours 2027 →</a> Les SDIS publient ensuite leurs postes vacants, notamment pour diriger leur pharmacie à usage intérieur.</p>
""",
  faq=[("Un pharmacien d’officine peut-il être sapeur-pompier volontaire ?", "Oui. Le volontariat est compatible avec tous les modes d’exercice, officine, hôpital, industrie ou biologie."),
       ("Les étudiants en pharmacie peuvent-ils s’engager ?", "Oui, dès le deuxième cycle comme pharmacien aspirant, puis en troisième cycle comme pharmacien lieutenant, avec un tutorat par un pharmacien de sapeurs-pompiers.")]),

 "veterinaire-sapeur-pompier.html": dict(
  nom="Vétérinaire", titre="Devenir vétérinaire sapeur-pompier",
  chapo="Vétérinaire sapeur-pompier volontaire : interventions sur les animaux, équipes cynotechniques, risques sanitaires, grades et démarches.",
  ordre=", inscription à l’Ordre des vétérinaires",
  corps="""
    <h2 id="missions">Les missions du vétérinaire sapeur-pompier</h2>
    <ul>
      <li><strong>Interventions impliquant des animaux</strong> : animaux blessés, dangereux ou en détresse, sauvetages d’animaux de rente ou de compagnie, conseil aux équipes engagées.</li>
      <li><strong>Équipes cynotechniques</strong> : suivi sanitaire des chiens de recherche et de sauvetage des sapeurs-pompiers.</li>
      <li><strong>Sécurité sanitaire</strong> : risques liés aux maladies animales et à la chaîne alimentaire lors des interventions.</li>
      <li><strong>Formation</strong> des sapeurs-pompiers à l’approche et à la contention des animaux.</li>
    </ul>

    <h2 id="volontaire">Vétérinaire sapeur-pompier volontaire</h2>
    <ul>
      <li><strong>Grade d’entrée</strong> : <strong>vétérinaire capitaine</strong>, avec la qualité d’officier.</li>
      <li><strong>Étudiants vétérinaires</strong> : admis en cinquième année, ils peuvent être engagés comme <strong>vétérinaire aspirant</strong>, avec un tutorat obligatoire. Ils deviennent capitaines dès qu’ils détiennent le diplôme permettant d’exercer.</li>
      <li><strong>Avancement</strong> : commandant après cinq ans comme capitaine, puis lieutenant-colonel et colonel, à raison de cinq ans dans chaque grade.</li>
      <li><strong>Limite d’âge</strong> : l’engagement prend fin à 72 ans.</li>
    </ul>
    <p>Les vétérinaires de sapeurs-pompiers sont en très grande majorité des volontaires. Chaque SDIS organise sa propre équipe selon les risques de son territoire.</p>
""",
  faq=[("Un vétérinaire rural peut-il s’engager ?", "Oui, et ses compétences sont recherchées, notamment pour les interventions sur les animaux de rente. Le volontariat se cumule avec l’activité en clientèle."),
       ("Les étudiants vétérinaires peuvent-ils s’engager ?", "Oui, à partir de la cinquième année d’études, comme vétérinaire aspirant.")]),

 "psychologue-sapeur-pompier.html": dict(
  nom="Psychologue", titre="Devenir psychologue sapeur-pompier",
  chapo="Psychologue sapeur-pompier : soutien psychologique des équipes, prévention des risques psychosociaux, statut d’expert et démarches.",
  ordre=" (titre de psychologue ; pour un psychothérapeute, autorisation d’usage du titre)",
  corps="""
    <h2 id="missions">Les missions du psychologue sapeur-pompier</h2>
    <ul>
      <li><strong>Soutien psychologique des sapeurs-pompiers</strong> après des interventions éprouvantes : décès d’enfants, nombreuses victimes, agression, blessure ou décès d’un collègue.</li>
      <li><strong>Prévention des risques psychosociaux</strong> et du stress post-traumatique, actions de sensibilisation des équipes.</li>
      <li><strong>Accompagnement</strong> individuel ou collectif des personnels, en lien avec le médecin-chef.</li>
      <li><strong>Formation</strong> des sapeurs-pompiers et, selon les SDIS, participation à certaines étapes du recrutement.</li>
    </ul>
    <p>La loi n° 2026-247 du 7 avril 2026 inscrit expressément les psychologues et les psychothérapeutes parmi les professionnels des services d’incendie et de secours, aux côtés des professionnels de santé et des vétérinaires.</p>

    <h2 id="volontaire">Psychologue sapeur-pompier volontaire</h2>
    <ul>
      <li><strong>Statut</strong> : les psychologues sont recrutés comme <strong>experts psychologues</strong> et ont la qualité d’officier. Leurs conditions de recrutement et de gestion relèvent des règles applicables aux experts et des besoins de chaque SDIS.</li>
      <li><strong>Psychothérapeutes</strong> : ils disposent de leurs propres grades, <strong>psychothérapeute</strong>, puis psychothérapeute principal et psychothérapeute en chef, à raison de cinq ans dans chaque grade.</li>
      <li><strong>Limite d’âge</strong> : l’engagement prend fin à 70 ans.</li>
    </ul>
    <p>La présence de psychologues dans les SDIS est croissante, mais les postes restent moins nombreux que pour les autres métiers du SSSM : renseignez-vous directement auprès du service de santé de votre département.</p>
""",
  faq=[("Faut-il une spécialisation en psychotraumatologie ?", "Elle est souvent appréciée, mais les attentes varient selon les SDIS. Une formation interne prépare aux spécificités du milieu sapeur-pompier."),
       ("Le psychologue intervient-il auprès des victimes ?", "Sa mission principale est le soutien des sapeurs-pompiers eux-mêmes. La prise en charge psychologique des victimes relève surtout des cellules d’urgence médico-psychologique (CUMP) du SAMU.")]),
}

ORDRE_METIERS = list(M)


def page(fichier, d):
    tpl = (ROOT / "le-sssm.html").read_text("utf-8")
    head_end = tpl.index("</head>")
    head = re.sub(r"\n?<!--seo-->.*?<!--/seo-->", "", tpl[:head_end], flags=re.S)
    head = re.sub(r"<title>[^<]*</title>", f"<title>{d['titre']} – SSSM.FR</title>", head)
    head = re.sub(r'(<meta name="description" content=")[^"]*', lambda m: m.group(1) + d["chapo"], head)
    nav_start, main_start = tpl.index("</head>"), tpl.index("<main>")
    header = tpl[nav_start:main_start].replace(' aria-current="page"', "").replace('<a href="integrer.html">', '<a href="integrer.html" aria-current="page">', 1)
    footer = tpl[tpl.index("</main>"):]
    autres = "".join(f'<a href="{f}">{M[f]["nom"]} sapeur-pompier</a>' for f in ORDRE_METIERS if f != fichier)
    faq = "".join(f"<h3>{q}</h3>\n    <p>{r}</p>\n    " for q, r in d["faq"])
    body = f"""<main>

<section class="page-head has-photo ph-2"><div class="wrap">
  <div class="crumb"><a href="integrer.html" style="color:inherit">Intégrer le SSSM</a> › {d['nom']}</div>
  <h1>{d['titre']}</h1>
  <p>{d['chapo']}</p>
</div></section>

<section><div class="wrap layout">
  <article class="prose">
{d['corps']}{COMMUN_DEMARCHE.format(ordre=d['ordre'], fnspf=FNSPF)}
    <h2 id="questions">Questions fréquentes</h2>
    {faq}<p class="source">Sources : code de la sécurité intérieure, articles R723-52 et R723-79 à R723-85 (<a href="{LEGI}" rel="noopener">Légifrance</a>) ; loi n° 2026-247 du 7 avril 2026. Informations générales, qui ne remplacent ni les textes officiels ni les informations délivrées par votre SDIS.</p>
  </article>
  <aside class="aside">
    <h4>Sur cette page</h4>
    <a href="#missions">Missions</a><a href="#volontaire">Volontaire</a>{'<a href="#professionnel">Professionnel</a>' if 'id="professionnel"' in d['corps'] else ''}<a href="#demarche">Démarche</a><a href="#questions">Questions fréquentes</a>
    <h4 style="margin-top:20px">Les autres métiers</h4>
    {autres}
    <h4 style="margin-top:20px">Aller plus loin</h4>
    <a href="integrer.html">Intégrer le SSSM →</a><a href="le-sssm.html">Le SSSM →</a><a href="loi-7-avril-2026-sssm.html">La loi du 7 avril 2026 →</a>
  </aside>
</div></section>

"""
    (ROOT / fichier).write_text(head + header + body + footer, "utf-8")
    print("✓", fichier)


if __name__ == "__main__":
    for f, d in M.items():
        page(f, d)
