# La Caserne : configurer Supabase, pas à pas

Durée : comptez une heure, hors délai DNS. Coût : 0 €. **N'enregistrez aucune carte bancaire.**
Les intitulés du tableau de bord peuvent légèrement différer.

**À ne jamais transmettre, ni à moi, ni à personne, ni dans GitHub :** mot de passe de la base, clé « secret » ou « service_role »,
clé API Brevo, valeurs `CASERNE_HMAC` et `CASERNE_TACHES`. Gardez-les dans un gestionnaire de mots de passe.

## 1. Créer le projet (fait : Paris, offre gratuite)
1. Sur supabase.com, créez un compte avec contact@sssm.fr et activez la double authentification du compte.
2. Nouveau projet : nom `la-caserne`, offre **Free**, région **West EU (Paris)**, mot de passe de base généré.
3. Décochez « Automatically expose new tables » si la case est proposée.

## 2. Installer la base (fait le 28 décembre 2026)
Sur la base **déjà installée**, ne relancez pas le premier script. Seulement :
1. SQL Editor : collez `migrations/20261228170000_correctif_k3.sql`, puis Run. La première ligne doit indiquer `presents_total` et rien d'autre.
2. Nouvelle requête : collez `tests/securite.sql`, puis Run. Attendu : **0 dans « echecs »**. Les tests s'annulent d'eux-mêmes.
   « a_refaire » vaut 2 tant qu'aucun navigateur ne s'est connecté au temps réel : Supabase ne crée la partition du jour qu'à ce moment.
   Relancez alors les tests : il doit valoir 0.

Sur un projet entièrement neuf : les deux fichiers de `migrations/`, dans l'ordre, puis les tests.

## 3. Authentification
- **Sign In / Providers** : e-mail seulement. Inscriptions activées, « Confirm email » activé, connexions anonymes désactivées.
  La base refuse de toute façon toute inscription sans invitation.
- **Mot de passe** : 12 caractères au minimum.
- **URL Configuration** : Site URL `https://sssm.fr/caserne/`, même adresse dans les redirections autorisées. Aucun joker.
- **Multi-Factor** : application d'authentification (TOTP) activée. Elle est obligatoire pour modérer.
- **JWT expiry** : 600 secondes.
- **Attack Protection** : « Enable CAPTCHA protection », fournisseur **Turnstile**, et collez-y la **clé secrète** (Secret Key).
  C'est ce réglage qui protège réellement : sans lui, un robot peut contourner la page. La clé de site, publique, est déjà dans `configuration.js`.
  Chez Cloudflare, la liste des noms de domaine du widget doit contenir `sssm.fr`. Ne m'envoyez jamais la clé secrète.

## 4. Temps réel
Realtime > Settings : **désactivez « Allow public access »**. Étape indispensable.

## 5. E-mails (Brevo)
1. Créez un compte Brevo gratuit **distinct de celui de TELESME**, avec contact@sssm.fr.
2. Ajoutez le domaine sssm.fr, puis copiez chez IONOS les enregistrements DNS fournis. Ne supprimez pas ceux de votre messagerie.
3. Désactivez le suivi des ouvertures et des clics pour les e-mails transactionnels.
4. Supabase > Authentication > SMTP : serveur `smtp-relay.brevo.com`, port 587, identifiant et clé SMTP Brevo, expéditeur contact@sssm.fr.
5. Supabase > Authentication > Email Templates : la page demande un **code**, pas un lien (les messageries professionnelles ouvrent parfois les liens
   à la place du destinataire). Dans « Confirm signup » et « Reset password », remplacez tout le contenu par :
   `<p>Votre code La Caserne : <strong>{{ .Token }}</strong></p><p>Si vous n'avez rien demandé, ignorez ce message.</p>`

## 6. Fonctions serveur
Edge Functions > Deploy a new function > Via Editor. Pour chacune, le nom doit être **exactement** celui-ci, et vous remplacez tout le code proposé
par celui du fichier `functions/<nom>/index.ts` :

| Nom | Rôle | Secrets utilisés |
| --- | --- | --- |
| `code-institutionnel` | envoie le code à l'adresse professionnelle | `BREVO_API_KEY`, `CASERNE_HMAC`, `CASERNE_EXPEDITEUR` |
| `envoyer-courriels` | e-mails d'acceptation, de refus, de complément | `BREVO_API_KEY`, `CASERNE_TACHES`, `CASERNE_EXPEDITEUR` |
| `effacer-justificatifs` | efface réellement les photos de cartes | `CASERNE_TACHES` |

**Pour les trois : réglages de la fonction, désactivez la vérification JWT** (« Verify JWT »). Chacune contrôle elle-même l'accès :
la première exige une session valide, les deux autres le secret `CASERNE_TACHES`. `CASERNE_HMAC` et `CASERNE_TACHES` : 32 caractères au moins.

**Brevo** : la clé API doit avoir le droit d'envoyer des e-mails transactionnels. Dans Security > Authorized IPs, **désactivez le blocage des adresses
inconnues** : les fonctions Supabase n'ont pas d'adresse fixe. Brevo peut l'activer de lui-même après 30 jours : à revérifier fin janvier 2027.

## 7. Tâches automatiques
1. Integrations > Vault : créez le secret `caserne_taches`, avec exactement la valeur de `CASERNE_TACHES`.
2. SQL Editor : exécutez `planification.sql`. Attendu : cinq tâches actives.
3. Exécutez `controle_taches.sql`, en deux temps. Attendu : deux fois 200.
4. Relancez `tests/securite.sql`, en entier : toujours 0 échec. Il se relance sans risque sur une base contenant de vrais comptes (593 contrôles) ; `Z1` et `Z2` prouvent que les lignes existantes sont intactes.

## 8. Page d'essai et premier administrateur
**Page d'essai**, provisoire, hors de sssm.fr :
1. Netlify > Add new site > Deploy manually : déposez le dossier décompressé de `la-caserne-essai.zip`. Choisissez un nom de site peu devinable.
2. Cloudflare > Turnstile > votre widget : ajoutez ce nom de domaine (`xxxx.netlify.app`).
3. Supabase > Edge Functions > Secrets : créez `CASERNE_ORIGINE_TEST` avec l'adresse complète, sans barre finale (`https://xxxx.netlify.app`).

**Administrateur** :
1. Supabase > Authentication : autorisez temporairement les nouvelles inscriptions. La base exige toujours une invitation.
2. Suivez `premier_administrateur.sql`, étapes A, B et C.
3. Rechargez la page, ouvrez Administration et activez la double authentification.
4. Désactivez de nouveau les inscriptions dans Supabase.

Après les essais : supprimez le site d'essai, son domaine dans Turnstile et le secret `CASERNE_ORIGINE_TEST`.

À ce stade La Caserne est **fermée** : `ouvert` et `inscriptions_ouvertes` valent `false`. `ouvert` sert aussi d'arrêt d'urgence :
il coupe les conversations pour tous, équipe comprise, et laisse l'administration accessible.

## 9. Sauvegardes
Aucune sauvegarde automatique avec l'offre gratuite. Une fois par semaine, depuis votre ordinateur, jamais vers GitHub :
`supabase db dump` (schémas `public`, `prive` et `auth`), chiffré avec `age` ou 7-Zip AES-256. Gardez quatre copies puis effacez les plus anciennes :
une sauvegarde contient des données que la purge a retirées. Essai de restauration obligatoire avant la bêta.

## 10. Ce qui doit être vrai avant d'ouvrir
- [ ] `securite.sql` : 0 échec **et 0 à refaire** sur le vrai projet, après une première connexion
- [ ] Attaques par l'API publique et le temps réel, avec un compte par statut
- [ ] Délai réel après bannissement mesuré sur 20 essais
- [ ] Justificatif réellement effacé du stockage après décision
- [ ] E-mails reçus sur au moins deux messageries de SDIS
- [ ] Clavier et navigation testés sur un vrai iPhone et un vrai Android
- [ ] Restauration d'une sauvegarde réussie
- [ ] Responsable de traitement nommé ; charte et politique de confidentialité validées ; mentions légales de sssm.fr corrigées
- [x] Version de la charte acceptée enregistrée pour chaque compte (correctif n° 5)
- [ ] **BLOQUANT : charte, confidentialité et mentions légales complétées** (passages surlignés) et relues par un juriste, puis publiées comme version 2
- [ ] **BLOQUANT : durées de conservation validées juridiquement, par écrit** (tableau ci-dessous). Question à trancher : La Caserne relève-t-elle des obligations des hébergeurs (LCEN, article 6 ; décrets n° 2021-1362 et 2021-1363) ? Tant que ce point n'est pas validé, La Caserne reste fermée
- [ ] Membres informés, avant l'inscription, de ce qui est gardé après leur départ : signalements, preuves d'incident, traces de sécurité, avec finalités et durées
- [ ] Personne chargée des dossiers de preuves désignée ; conduite à tenir en cas de demande d'une autorité
- [ ] Politique de confidentialité : Cloudflare Turnstile cité ; mesure d'audience décrite (une ligne par membre et par jour, 61 jours, puis totaux seulement)
- [ ] Droits « Modération » et « Vérification » attribués séparément ; deux personnes habilitées, avec double authentification
- [ ] Accord explicite du Dr Beikbaghban

**Correctif n° 2, confidentialité, version 2** : `diagnostic_confidentialite.sql` (lecture seule), puis `migrations/20261228180000_confidentialite_auth.sql`. Retour en arrière : `retour_confidentialite.sql`.

| Catégorie | Où | Contenu | Durée | À la suppression du compte |
| --- | --- | --- | --- | --- |
| A. Données redondantes | `auth.identities` | copie du pseudonyme, de la profession, du code et de l'accord à la charte | jamais enregistrées | sans objet |
| B. Traces de sécurité | `auth.audit_log_entries` | connexions réussies, mots de passe, double authentification, comptes ; adresse e-mail, adresse IP pour certains événements | 6 mois ; 30 jours pour le renouvellement automatique de session | conservées jusqu'à leur terme |
| C. Journal applicatif | `prive.journal` | décisions de l'équipe, lectures des preuves et des traces | 1 an | conservé, l'auteur devient « Ancien membre » suivi d'une référence |
| Signalements | `prive.signalements` | copie du message signalé, motif, décision | classé sans suite : 30 jours ; retiré : 6 mois ; non traité : 6 mois | conservés jusqu'à leur terme, sans pseudonyme |
| Preuves d'incident | `prive.dossiers_preuves`, `prive.preuves` | message signalé et dix voisins au plus, finalité, motif | 90 jours par défaut, 180 au maximum ; puis réexamens de 90 jours au plus, un an au total sauf préservation judiciaire | conservées jusqu'à leur terme, sans pseudonyme |
| Messages ordinaires | `public.messages` | conversations | 7 jours | effacés aussitôt |
| Preuve de la charte | `prive.comptes.charte_acceptee_le` | date d'acceptation | vie du compte | effacée avec le compte |

En cas d'incident, dans SQL Editor, sans nom ni adresse dans le motif :
- Préserver : `select prive.preserver_traces('incident 2027-01', '2027-01-10');` (options : date de fin, identifiant du compte)
- Consulter, avec inscription au journal : `select * from prive.consulter_traces('incident 2027-01', '2027-01-10');`
- Lever : `select prive.lever_preservation(1);`

Une préservation dure 180 jours. Dans les 30 derniers jours, réexamen motivé : `select prive.prolonger_preservation(1, 90, 'enquete', 'pourquoi c''est encore nécessaire');` (situations : `enquete`, `autorite`, `procedure`, `protection`). Elle couvre aussi les signalements de la période.

**Correctif n° 3, preuves** : `migrations/20261228190000_preuves.sql`, après le n° 2. Retour en arrière : `retour_preuves.sql`. Usage courant : Administration > Signalements > « Préserver la preuve », puis Administration > Preuves. Réservé aux administrateurs, avec double authentification ; un modérateur n'y a pas accès. Les messages non signalés ne peuvent pas être préservés.
- **Préservation judiciaire** : posée d'office si la finalité est « Demande d'une autorité », ou à tout moment. Tant qu'elle est active, et trois jours après sa levée, le dossier ne peut être effacé ni par un administrateur, ni à l'échéance, ni par un `DELETE` dans l'éditeur SQL. Échéance dépassée : gardé, mais illisible jusqu'au réexamen. Le propriétaire de la base peut toujours supprimer une table ou un déclencheur : cette limite est inévitable.
- **Prolongation** : dans les 30 derniers jours seulement, 90 jours au plus, avec situation et motif nouveau d'au moins 20 caractères. Chaque réexamen est gardé avec le dossier, sans modification possible, et inscrit au journal.
- **Dates** : la date du message est relevée au signalement, sur le message. Si elle n'a pas pu l'être, la page affiche « Date d'écriture inconnue », jamais la date du signalement à sa place.

**Correctif n° 4, réglages** : `migrations/20261228200000_where_obligatoire.sql`, avant ou après les n° 2 et 3. L'API de Supabase charge `safeupdate`, qui refuse tout `UPDATE` ou `DELETE` sans `WHERE` (HTTP 400, code 21000), même dans une fonction. L'éditeur SQL ne la charge pas. Ne jamais désactiver cette protection : écrire la condition. `W1` à `W5` de `securite.sql` surveillent ce point.

**Correctif n° 5, bêta** : `migrations/20261229090000_beta.sql`, après les n° 2, 3 et 4, puis nouvelle page aussitôt. Retour en arrière : `retour_beta.sql` et ancienne page.

**Correctif n° 6, modération motivée et administration allégée** : dans cet ordre, 1) Edge Function `envoyer-courriels`, 2) `migrations/20261229140000_moderation.sql` (après le n° 5), 3) nouvelle page aussitôt, 4) `tests/securite.sql`. Retour en arrière : `retour_moderation.sql` et page précédente. La charte passe en version 2 : chaque membre l'accepte à sa prochaine entrée. L'empreinte publiée porte sur `charte.html` puis `confidentialite.html` ; si l'un change, publier une nouvelle version.

**Correctif n° 7, admission** : dans cet ordre, 1) Edge Functions `envoyer-courriels` et `code-institutionnel`, 2) `migrations/20261229180000_admission.sql` (après le n° 6), 3) nouvelle page aussitôt, 4) `tests/securite.sql`. Retour en arrière : `retour_admission.sql` et page précédente, inscriptions fermées. **Ne relancez plus les correctifs n° 1 à 6 après celui-ci** : ils remettraient d'anciennes versions des fonctions.
- **E-mail professionnel** : élément complémentaire seulement. Aucun chemin, ni la page, ni l'API, ni un `UPDATE` dans l'éditeur SQL, ne valide un compte sur ce fondement (`exiger_preuve`, `decider_demande`, contrainte sur `prive.demandes`).
- **Anciens comptes validés par e-mail** : inchangés, mais ils ne parrainent plus. `regularisation_mail.sql` les compte, montre votre compte « jamais touché », et n'agit que si vous écrivez `oui`. Inscriptions fermées obligatoires. Si un compte administrateur devait changer, tout est annulé.
- **Domaines** : `domaines_verifies.csv` s'importe depuis Administration > Domaines approuvés. Service, source en https et date obligatoires.
- **Adresse de la page dans les e-mails** : secret facultatif `CASERNE_ADRESSE`. À défaut, `CASERNE_ORIGINE_TEST` s'il existe, sinon https://sssm.fr/caserne/. Supprimez `CASERNE_ORIGINE_TEST` à la mise en production.
- **E-mails de connexion** : modèles dans `courriels_connexion/`, à coller dans Authentication > Emails (Confirm signup, Reset password). Ils utilisent `{{ .Token }}`.
- **Publier une version de la charte** : `select prive.publier_charte(4, 'texte complet de charte.html', 'texte complet de confidentialite.html');`. L'empreinte est calculée, le texte archivé, et plus rien ne peut le modifier. La règle du n° 5 (empreinte seule) ne s'applique plus.

**Photographies** : `caserne/photos/` et la rubrique `photos` de `configuration.js`. Une photo sans crédit ne s'affiche pas.

**Orientation future, sans développement** : le Salon des exposants, s'il voit le jour, vivra dans un projet Supabase distinct et sur un sous-domaine distinct. Ici, tout compte créé dans `auth.users` devient un candidat membre (`a_l_inscription`) : n'y créez jamais de compte exposant. Et deux pages du même domaine partagent leur stockage local, donc les sessions.

**Montée en charge** : `TESTS=supabase/tests/local/charge.sql LIGNES=60 SANS_PROTECTION=1 bash supabase/tests/local/lancer.sh` simule 10 000 comptes et 40 000 messages en local. Ne jamais l'exécuter sur la vraie base.
- **Durée des preuves** : elle suit le message, pas le dossier. Clore puis recréer, ou passer par un autre signalement du même message, ne la remet pas à zéro : 180 jours sans réexamen, un an au total, sauf demande d'une autorité. Lever une préservation judiciaire rétablit aussitôt la limite d'un an.
- **Empreinte d'adresse institutionnelle** : effacée au départ du membre, gardée en cas de bannissement.
- **Charte** : version et date d'acceptation dans `prive.acceptations`. Sans la version en vigueur, pas d'accès aux salons ; l'administration reste accessible.

**Publier une nouvelle version de la charte** (charte ou politique de confidentialité) :
1. Modifiez `caserne/charte.html` et `caserne/confidentialite.html`, dont la ligne « Version ». Dans `caserne/app.js`, augmentez `CHARTE`. Gardez une copie de l'ancienne version.
2. Calculez l'empreinte : `cat charte.html confidentialite.html | sha256sum`. Déployez la page.
3. SQL Editor : `select prive.publier_charte(2, 'empreinte');`. Tous les membres connectés sont invités à accepter.

**Tests locaux** : `tests/local/lancer.sh` exécute les contrôles sous cette protection. `API=tests/local/essai_api.py tests/local/lancer.sh` appelle les 56 fonctions à travers un vrai PostgREST, avec les rôles, jetons et délais de Supabase.

Ces mécanismes ne couvrent pas les journaux de la plateforme Supabase, à exporter sans attendre. **Ne désactivez pas** l'écriture du journal d'Auth dans la base (Authentication > Audit Logs) : ces traces n'existeraient plus que dans la plateforme.


**Codes affichés dans SQL Editor.** Une colonne étroite tronque le code à l'affichage : élargissez-la, ou copiez la cellule entière. `CAS-` est suivi de trois groupes de quatre caractères.

**Contrôle du compte administrateur** : `verifier_administrateur.sql`, en lecture seule. Attendu : douze lignes « OK » tant que La Caserne est fermée.

**Pendant les essais réels** : `controle_essais.sql`, en lecture seule, montre l'état des comptes, fichiers, e-mails et tâches.
- **Référentiel des domaines** : `construire_domaines.py extraction.json AAAA-MM-JJ` le reconstruit depuis une extraction de l'Annuaire de l'administration. Un domaine vient toujours d'une adresse e-mail publiée, jamais d'un site. Les sources déjà vérifiées sont gardées. Les services écartés vont dans `domaines_a_verifier.csv`, à ne pas importer.
- **Fin d'une sanction** : un compte admis autrefois par simple e-mail repasse par l'admission à la fin de sa suspension ou si son bannissement est levé. Un compte admis sur document ou parrainage retrouve son accès.
- **Complément** : la personne qui examine choisit ce qu'elle attend, un justificatif (par défaut) ou la confirmation de l'e-mail. Un e-mail confirmé ne répond jamais à une demande de justificatif.
- **Photographies (correctif n° 8, facultatif)** : `correctif_photos.sql`, puis `securite_photos.sql` (13 réussis). Administration > Photographies change ou retire une photo, sans redéploiement. Sans ce correctif ou sans photo, l'habillage par défaut est complet. Retour : retirer les photos depuis la page, puis `retour_photos.sql`.
- **Éditeur SQL sous Windows** : il ajoute un retour chariot invisible à chaque ligne. Les textes de la charte en sont débarrassés à l'archivage, sans changer les empreintes. `diagnostic_charte.sql`, en lecture seule, montre l'écart et vérifie qu'un échec du correctif n° 7 n'a rien laissé. Banc : `WINDOWS=1`.
- **Charte (correctif n° 9)** : `correctif_charte.sql`, après `correctif_admission.sql`. Il transmet à « Mon compte » la date d'acceptation, et exige la charte en vigueur pour créer un code de parrainage. `securite.sql` attend alors 635 réussis. Retour : `retour_charte.sql`.
- **Compléments (correctif n° 10)** : `20261229240000_complements.sql`, livré sous le nom `correctif_complements.sql`, après `correctif_charte.sql`. Un complément précis ne reçoit que la réponse demandée. `securite.sql` attend alors 677 réussis. Retour : `retour_complements.sql`. Si `correctif_admission.sql` est relancé, relancer ensuite les correctifs n° 9 et n° 10. La détection d'un fichier identique s'appuie sur l'empreinte (`eTag`) calculée par Supabase Storage : à confirmer sur le projet réel en envoyant deux fois la même image.
