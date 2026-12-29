"""Construit domaines_verifies.csv et domaines_a_verifier.csv à partir d'une extraction de l'Annuaire de l'administration.
Usage : python3 construire_domaines.py extraction.json AAAA-MM-JJ
Un domaine ne vient JAMAIS d'une adresse de site : seulement d'une adresse e-mail publiée. Les sources déjà vérifiées sont gardées.
Aucune adresse e-mail n'est recopiée dans les fichiers produits."""
import csv, json, re, sys, unicodedata, pathlib
D = pathlib.Path(__file__).parent; lignes = json.load(open(sys.argv[1], encoding='utf-8'))['results']; jour = sys.argv[2]
NUM = dict(x.split('=') for x in "ain=01 aisne=02 allier=03 alpes-de-haute-provence=04 hautes-alpes=05 alpes-maritimes=06 ardeche=07 ardennes=08 ariege=09 aube=10 aude=11 aveyron=12 bouches-du-rhone=13 calvados=14 cantal=15 charente=16 charente-maritime=17 cher=18 correze=19 corse-du-sud=2a haute-corse=2b cote-d-or=21 cotes-d-armor=22 creuse=23 dordogne=24 doubs=25 drome=26 eure=27 eure-et-loir=28 finistere=29 gard=30 haute-garonne=31 gers=32 gironde=33 herault=34 ille-et-vilaine=35 indre=36 indre-et-loire=37 isere=38 jura=39 landes=40 loir-et-cher=41 loire=42 haute-loire=43 loire-atlantique=44 loiret=45 lot=46 lot-et-garonne=47 lozere=48 maine-et-loire=49 manche=50 marne=51 haute-marne=52 mayenne=53 meurthe-et-moselle=54 meuse=55 morbihan=56 moselle=57 nievre=58 nord=59 oise=60 orne=61 pas-de-calais=62 puy-de-dome=63 pyrenees-atlantiques=64 hautes-pyrenees=65 pyrenees-orientales=66 bas-rhin=67 haut-rhin=68 rhone=69 haute-saone=70 saone-et-loire=71 sarthe=72 savoie=73 haute-savoie=74 paris=75 seine-maritime=76 seine-et-marne=77 yvelines=78 deux-sevres=79 somme=80 tarn=81 tarn-et-garonne=82 var=83 vaucluse=84 vendee=85 vienne=86 haute-vienne=87 vosges=88 yonne=89 territoire-de-belfort=90 essonne=91 val-d-oise=95 guadeloupe=971 martinique=972 guyane=973 la-reunion=974 mayotte=976".split())
connus = {r['domaine']: r for r in csv.DictReader(open(D / 'domaines_verifies.csv', encoding='utf-8'), delimiter=';')}
trouves, a_voir, vus = {}, [], set()
for l in lignes:
    dep = l['url_service_public'].split('/')[-2]; num = NUM[dep]; vus.add(num); nom = l['nom'].split(' - ', 1)[1] if '(SDIS)' in l['nom'] else l['nom']
    nom = ('SDIS - ' + nom).replace("Côte-d'Armor", "Côtes-d'Armor") if '(SDIS)' in l['nom'] else 'BSPP'
    ds = {m.rsplit('@', 1)[1].strip().lower() for m in (l['adresse_courriel'] or '').split(';') if '@' in m}
    if not ds: a_voir.append((num, nom, '', "aucun e-mail dans l'annuaire", l['url_service_public'])); continue
    for d in ds:
        n = re.search(r'(?:sdis|sis)-?(2a|2b|\d{2,3})\b', d)
        if n and n[1] != num: a_voir.append((num, nom, d, "domaine portant le numéro d'un autre département", l['url_service_public'])); continue
        if not n: print('À LIRE : domaine sans numéro', num, nom, d)
        if d in trouves: a_voir.append((num, nom, d, 'domaine déjà attribué à ' + trouves[d][1], l['url_service_public'])); continue
        trouves[d] = (num, nom, l['url_service_public'])
print(len(lignes), 'services,', sum(bool(l['adresse_courriel']) for l in lignes), 'avec e-mail,', len(trouves), 'domaines retenus ;', 'départements absents :', sorted(set(NUM.values()) - vus))
for d, (num, nom, url) in trouves.items():
    if d in connus: print('confirmé par les deux sources :', d)
    connus.setdefault(d, dict(domaine=d, service=nom, source=url, date=jour))
regles = {re.search(r'\d+', d)[0] for d in connus if re.search(r'\d', d)} | ({'75'} if 'pompiersparis.fr' in connus else set())
w = lambda f, e, r: (lambda h: (h.writerow(e), h.writerows(r)))(csv.writer(open(D / f, 'w', encoding='utf-8', newline=''), delimiter=';', lineterminator='\n'))
w('domaines_verifies.csv', ['domaine', 'service', 'source', 'date'], [[r[k] for k in ('domaine', 'service', 'source', 'date')] for r in sorted(connus.values(), key=lambda r: r['domaine'])])
w('domaines_a_verifier.csv', ['departement', 'service', 'domaine_ecarte', 'raison', 'fiche', 'etat'], [[*x, 'résolu par une autre source' if x[0] in regles else 'à vérifier'] for x in sorted(a_voir)])
print(len(connus), 'domaines au référentiel ;', len(a_voir), 'lignes écartées')
