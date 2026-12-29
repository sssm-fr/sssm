-- La Caserne : diagnostic après l'échec de correctif_admission.sql. LECTURE SEULE : une seule requête, aucune écriture.
-- Exécutez le fichier entier, sans rien sélectionner. Aucun pseudonyme ni e-mail n'est affiché.
-- Partie 1 : le correctif n'a rien laissé. Partie 2 : origine de l'écart sur la charte, version 1. Partie 3 : vos données sensibles.
with t(brut) as (select $texte$<!DOCTYPE html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Charte de La Caserne, La Caserne</title>
<meta name="referrer" content="no-referrer">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'self'; font-src 'self'; img-src 'self'; base-uri 'none'; form-action 'none'">
<meta name="robots" content="noindex, nofollow">
<link rel="icon" href="logo.webp">
<link rel="stylesheet" href="caserne.css">
</head>
<body class="texte-legal">
<header class="rideau-page"><a href="./"><img src="logo.webp" alt="" width="40" height="40"><span>La Caserne</span></a></header>
<main>
<h1>Charte de La Caserne</h1>
<p class="version">Version 1, projet du 29 décembre 2026. En attente de validation juridique.</p>
<p>La Caserne est un espace de discussion privé entre personnels de santé des services d’incendie et de secours. Elle est indépendante : ce n’est pas un service des SDIS, de la BSPP, du BMPM ni du ministère de l’Intérieur. En acceptant cette charte, vous acceptez ses règles.</p>
<h2>1. Qui peut entrer</h2>
<p>Les médecins, infirmiers, pharmaciens, vétérinaires, psychologues et autres professionnels de santé d’un service d’incendie et de secours, volontaires, professionnels ou militaires. L’accès se fait sur invitation, après vérification par une personne habilitée. Un seul compte par personne, jamais prêté.</p>
<h2>2. Ce qui ne s’écrit jamais ici</h2>
<ul>
<li><b>Aucune information permettant de reconnaître un patient ou une victime</b> : nom, âge précis avec un lieu, date et commune d’une intervention, détail rare, photo. Le secret professionnel s’applique ici comme ailleurs, y compris entre soignants.</li>
<li><b>Aucune information opérationnelle</b> : intervention en cours, position, effectif, moyens engagés, procédure à diffusion restreinte, faille de sécurité.</li>
<li><b>Aucune demande d’avis pour un patient réel.</b> La Caserne n’est ni un outil de régulation, ni une téléconsultation, ni un dossier médical.</li>
<li>Aucune donnée personnelle sur un tiers ou un collègue.</li>
</ul>
<h2>3. Le ton de la maison</h2>
<p>Le respect, quels que soient la profession, le grade, le statut ou l’ancienneté. Sont interdits les injures, le harcèlement, les menaces, les propos discriminatoires, la publicité, le démarchage et tout contenu illégal. Les échanges confraternels ne remplacent ni un protocole, ni une décision médicale, ni votre hiérarchie.</p>
<h2>4. Votre pseudonyme et vos devoirs</h2>
<p>Votre pseudonyme protège votre vie privée, pas votre responsabilité : vous répondez de ce que vous écrivez. Vos obligations de discrétion, de réserve et de secret professionnel restent entières. Ne copiez pas et ne publiez pas ailleurs les messages des autres membres.</p>
<h2>5. Signaler et modérer</h2>
<ul>
<li>Chaque membre peut signaler un message. Signalé pour « patient identifiable » ou « information opérationnelle », il est masqué aussitôt, puis examiné par une personne.</li>
<li>L’équipe peut supprimer un message, suspendre un compte pour une durée donnée ou le bannir, selon la gravité. Aucune décision n’est automatique, à l’exception de ce masquage immédiat.</li>
<li>Le motif d’une suspension ou d’un bannissement est affiché à la personne concernée. Elle peut contester en écrivant à <b>contact@sssm.fr</b>.</li>
<li>Un modérateur n’examine jamais un signalement qui le vise.</li>
<li>Les menaces contre la vie ou la sécurité d’une personne peuvent être transmises aux autorités.</li>
</ul>
<h2>6. Ce que deviennent les messages</h2>
<p>Ils s’effacent après sept jours. Un message signalé peut être conservé plus longtemps, dans les conditions décrites par la <a href="confidentialite.html">politique de confidentialité</a>.</p>
<h2>7. Une bêta</h2>
<p>Le service est gratuit, en test, et peut être interrompu à tout moment, en particulier pour des raisons de sécurité. Ne l’utilisez jamais pour une urgence : composez le 15, le 18 ou le 112.</p>
<h2>8. Partir</h2>
<p>Vous pouvez supprimer votre compte à tout moment, depuis « Mon compte ». L’effet est immédiat.</p>
<h2>9. Quand la charte change</h2>
<p>Chaque version porte un numéro et une date. À chaque changement, votre accord est demandé de nouveau avant d’entrer dans les salons. Vous pouvez refuser et supprimer votre compte. La version acceptée et sa date sont enregistrées.</p>
<nav class="voisins" aria-label="Autres textes"><a href="charte.html">Charte</a><a href="confidentialite.html">Politique de confidentialité</a><a href="mentions-legales.html">Mentions légales</a><a href="./">Revenir à La Caserne</a></nav>
</main>
</body>
</html>
$texte$ || $texte$<!DOCTYPE html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Politique de confidentialité, La Caserne</title>
<meta name="referrer" content="no-referrer">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'self'; font-src 'self'; img-src 'self'; base-uri 'none'; form-action 'none'">
<meta name="robots" content="noindex, nofollow">
<link rel="icon" href="logo.webp">
<link rel="stylesheet" href="caserne.css">
</head>
<body class="texte-legal">
<header class="rideau-page"><a href="./"><img src="logo.webp" alt="" width="40" height="40"><span>La Caserne</span></a></header>
<main>
<h1>Politique de confidentialité</h1>
<p class="version">Version 1, projet du 29 décembre 2026. En attente de validation juridique.</p>
<p>L’essentiel : vos messages s’effacent après sept jours, votre carte professionnelle dès la décision, et rien n’est vendu ni utilisé pour de la publicité.</p>
<h2>1. Qui est responsable de vos données</h2>
<p><mark>[À compléter : nom ou dénomination du responsable de traitement, adresse]</mark>. Contact : <b>contact@sssm.fr</b>. <mark>[À compléter : délégué à la protection des données, ou mention « aucun délégué n’a été désigné »]</mark></p>
<h2>2. Ce que nous enregistrons, pourquoi, et combien de temps</h2>
<div class="tableau" tabindex="0"><table>
<thead><tr><th>Donnée</th><th>Pourquoi</th><th>Fondement proposé</th><th>Durée</th></tr></thead>
<tbody>
<tr><td>Adresse e-mail et mot de passe chiffré</td><td>Vous connecter</td><td>Contrat (charte)</td><td>Jusqu’à la suppression du compte</td></tr>
<tr><td>Pseudonyme, profession, statut, département facultatif</td><td>Vous présenter aux autres membres. Le département n’est jamais montré quand vous êtes « De garde »</td><td>Contrat</td><td>Jusqu’à la suppression du compte</td></tr>
<tr><td>Photo de la carte professionnelle, après masquage par vos soins</td><td>Vérifier votre appartenance</td><td>Intérêt légitime : réserver l’espace aux professionnels</td><td>Illisible dès la décision, effacée dans les minutes qui suivent. Sept jours au plus sans décision</td></tr>
<tr><td>Adresse institutionnelle, si vous choisissez ce mode</td><td>Vous envoyer un code</td><td>Intérêt légitime</td><td>L’adresse n’est pas gardée. Restent le domaine, le temps de la demande, et une empreinte chiffrée contre les doublons, jusqu’à votre départ ; sans limite fixée à ce jour en cas de bannissement</td></tr>
<tr><td>Messages</td><td>Faire vivre les salons</td><td>Contrat</td><td>Sept jours, ou jusqu’à la suppression du compte</td></tr>
<tr><td>Signalements, avec copie du message</td><td>Protéger les membres et les patients</td><td>Intérêt légitime</td><td>30 jours s’ils sont classés sans suite, six mois sinon</td></tr>
<tr><td>Dossiers de preuves : message signalé et dix messages voisins au plus</td><td>Établir un incident grave ou répondre à une autorité</td><td>Intérêt légitime ou obligation légale</td><td>90 jours en général, 180 au plus sans réexamen, un an au total. Au-delà, seulement sur demande d’une autorité</td></tr>
<tr><td>Traces de connexion, avec l’adresse e-mail et parfois l’adresse IP</td><td>Détecter les intrusions</td><td>Intérêt légitime <mark>[À compléter : ou obligation légale, selon l’avis du juriste]</mark></td><td>Six mois, 30 jours pour les renouvellements de session</td></tr>
<tr><td>Journal des décisions de l’équipe</td><td>Contrôler la modération</td><td>Intérêt légitime</td><td>Un an</td></tr>
<tr><td>Jours de présence : une ligne par jour, sans heure ni contenu</td><td>Compter les membres actifs</td><td>Intérêt légitime</td><td>61 jours, puis totaux anonymes</td></tr>
<tr><td>Version de la charte acceptée et date</td><td>Prouver votre accord</td><td>Intérêt légitime</td><td>Jusqu’à la suppression du compte</td></tr>
</tbody></table></div>
<h2>3. Qui peut les voir</h2>
<ul>
<li>Les membres vérifiés voient votre pseudonyme, votre profession, votre présence et vos messages. Jamais votre e-mail, votre nom ou vos justificatifs.</li>
<li>Deux personnes habilitées au plus peuvent ouvrir une carte professionnelle. Chaque ouverture est inscrite au journal.</li>
<li>Seuls les administrateurs, avec double authentification, consultent les dossiers de preuves. Chaque lecture est motivée et inscrite.</li>
<li>L’administrateur technique peut accéder à la base de données pour la maintenance et la sécurité.</li>
<li>Une autorité, uniquement si la loi l’exige.</li>
</ul>
<h2>4. Nos prestataires</h2>
<ul>
<li><b>Supabase</b> : base de données, comptes et photos, hébergés à Paris. Société américaine.</li>
<li><b>Brevo</b> : envoi des e-mails. Société française.</li>
<li><b>Cloudflare Turnstile</b> : protection contre les robots. Chargé seulement quand vous remplissez un formulaire. Société américaine.</li>
<li><b>GitHub Pages</b> (Netlify pendant les essais) : hébergement des pages, sans aucune donnée de membre. Sociétés américaines, qui reçoivent l’adresse IP de tout visiteur.</li>
</ul>
<p><mark>[À compléter : garanties encadrant les transferts hors de l’Union européenne, après signature des contrats de sous-traitance]</mark></p>
<h2>5. Sur votre appareil</h2>
<p>Aucun cookie publicitaire ni de mesure d’audience. La page garde sur votre appareil votre session, votre choix de mode clair ou sombre et vos préférences de notification. La session disparaît à la fermeture de l’onglet, sauf si vous cochez « Rester connecté ».</p>
<h2>6. Quand vous supprimez votre compte</h2>
<p>Votre profil, vos messages et votre demande sont effacés aussitôt. Restent, jusqu’à la fin de leur durée, les signalements et dossiers de preuves qui vous concernent, sans votre pseudonyme, ainsi que les traces de connexion et le journal. <mark>[À compléter : durée de vie des copies de sauvegarde]</mark></p>
<h2>7. Vos droits</h2>
<p>Vous pouvez demander l’accès à vos données, leur rectification, leur effacement, la limitation de leur usage ou leur copie, et vous opposer aux usages fondés sur l’intérêt légitime. Écrivez à <b>contact@sssm.fr</b> depuis l’adresse de votre compte : nous répondons sous un mois. Vous pouvez aussi saisir la CNIL, sur <b>cnil.fr</b>.</p>
<h2>8. Aucune décision automatique</h2>
<p>Une personne examine chaque inscription, chaque signalement et chaque sanction. Seul le masquage provisoire d’un message signalé est immédiat.</p>
<nav class="voisins" aria-label="Autres textes"><a href="charte.html">Charte</a><a href="confidentialite.html">Politique de confidentialité</a><a href="mentions-legales.html">Mentions légales</a><a href="./">Revenir à La Caserne</a></nav>
</main>
</body>
</html>
$texte$),
h as (select encode(sha256(convert_to(brut, 'UTF8')), 'hex') as recu, encode(sha256(convert_to(replace(brut, chr(13), ''), 'UTF8')), 'hex') as nettoye, length(brut) - length(replace(brut, chr(13), '')) as retours, (select empreinte from prive.chartes where version = 1) as enregistree from t),
colonnes(t, c) as (values ('comptes','a_prouver_depuis'), ('demandes','nature'), ('demandes','complement_le'), ('demandes','complement_attendu'), ('verifications','nature'), ('verifications','controles'), ('verifications','courriel_confirme'), ('courriels','contexte'), ('dossiers_preuves','pieces_initiales'), ('domaines','service'), ('domaines','source'), ('domaines','verifie_le'), ('chartes','charte'), ('chartes','confidentialite')),
fonctions(f) as (values ('exiger_preuve'), ('admission_prouvee'), ('regulariser_compte'), ('regulariser_comptes_mail'), ('peut_parrainer'), ('controles_attendus'), ('demande_a_examiner'), ('exiger_reference'), ('ajouter_domaine'), ('figer_charte'), ('importer_domaines')),
r(n, controle, resultat, attendu) as (
  select 1, '1. Table ajoutée par le correctif', (to_regclass('prive.confirmations_mail') is not null)::int::text, '0'
  union all select 2, '1. Colonnes ajoutées par le correctif', count(*)::text, '0' from colonnes x join information_schema.columns i on i.table_schema = 'prive' and i.table_name = x.t and i.column_name = x.c
  union all select 3, '1. Fonctions ajoutées par le correctif', count(*)::text, '0' from fonctions x join pg_proc p on p.proname = x.f join pg_namespace n on n.oid = p.pronamespace and n.nspname in ('prive','public')
  union all select 4, '1. Déclencheurs et contrôles ajoutés', ((select count(*) from pg_trigger where tgname in ('exiger_preuve','figer') and tgrelid in ('prive.comptes'::regclass, 'prive.chartes'::regclass)) + (select count(*) from pg_constraint where conname in ('texte_conforme','demandes_nature_check','demandes_attendu_check')))::text, '0'
  union all select 5, '1. Fonctions remplacées, toujours dans leur ancienne forme', ((to_regprocedure('public.demander_par_carte(text)') is not null)::int + (to_regprocedure('public.decider_demande(uuid,boolean,text)') is not null)::int + (to_regprocedure('public.approuver_domaine(text)') is not null)::int + (to_regprocedure('public.demander_complement(uuid,text)') is not null)::int + (to_regprocedure('prive.publier_charte(integer,text)') is not null)::int)::text, '5'
  union all select 6, '1. Dernière version de la charte', max(version)::text, '2' from prive.chartes
  union all select 7, '1. Correctif de modération toujours en place', (to_regclass('prive.avis') is not null and to_regprocedure('public.mes_avis()') is not null)::text, 'true'
  union all select 8, '1. Transaction du correctif restée ouverte', count(*)::text, '0' from pg_stat_activity where pid <> pg_backend_pid() and state like 'idle in transaction%' and query ilike '%confirmations_mail%'
  union all select 10, '2. Empreinte enregistrée, version 1', enregistree, 'e86e2dd91312085fc2e998df1a1ae27a6e0546af2ecbba60d131363cc79b5361' from h
  union all select 11, '2. Même texte, retours chariot retirés : empreinte', nettoye, enregistree from h
  union all select 12, '2. Texte tel que reçu de votre éditeur : empreinte', recu, 'différente si la ligne suivante n''est pas 0' from h
  union all select 13, '2. Retours chariot ajoutés par votre éditeur', retours::text, 'pour information : 115 attendus sous Windows' from h
  union all select 20, '3. Administrateur vérifié, admis comme fondateur', count(*)::text, '1' from prive.comptes where administrateur and statut = 'verifie' and methode = 'fondateur'
  union all select 21, '3. Dossiers de preuves présents', count(*)::text, 'pour information' from prive.dossiers_preuves
  union all select 22, '3. Protections levées, fin des trois jours', coalesce(string_agg('dossier ' || dossier || ' : ' || to_char((levee_le + interval '3 days') at time zone 'Europe/Paris', 'DD/MM/YYYY HH24:MI'), ', ' order by dossier), 'aucune'), 'pour information' from prive.preservations_judiciaires where levee_le is not null
  union all select 23, '3. La Caserne et les inscriptions', case when ouvert then 'ouverte' else 'fermée' end || ', ' || case when inscriptions_ouvertes then 'inscriptions ouvertes' else 'inscriptions fermées' end, 'fermée, inscriptions fermées' from prive.reglages)
select controle, resultat, attendu, case when attendu like 'pour information%' or attendu like 'différente%' then 'à lire' when resultat = attendu then 'OK' else 'À VOIR' end as avis from r order by n;
