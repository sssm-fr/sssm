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
Edge Functions : créez `code-institutionnel`, `envoyer-courriels` et `effacer-justificatifs` avec le contenu de `functions/`, vérification JWT de la passerelle désactivée
(chaque fonction contrôle elle-même l'accès). Secrets à créer :

| Nom | Valeur |
| --- | --- |
| `BREVO_API_KEY` | clé API Brevo |
| `CASERNE_EXPEDITEUR` | contact@sssm.fr |
| `CASERNE_HMAC` | 40 caractères aléatoires, à ne plus jamais changer |
| `CASERNE_TACHES` | 40 autres caractères aléatoires |

## 7. Tâches automatiques
Activez les extensions `pg_cron` et `pg_net`, puis exécutez `planification.sql` après y avoir mis la valeur de `CASERNE_TACHES`.

## 8. Premier administrateur (après essai de la page)
1. SQL Editor : `select prive.premiere_invitation();` donne un code valable deux jours.
2. Inscrivez-vous avec ce code et confirmez votre e-mail.
3. SQL Editor : `select prive.nommer_premier_admin('VotrePseudo');`
4. Connectez-vous et activez la double authentification. Les commandes d'administration restent bloquées tant que ce n'est pas fait.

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
- [ ] Responsable de traitement nommé ; charte, confidentialité et conservation légale validées ; mentions légales de sssm.fr corrigées
- [ ] Politique de confidentialité : Cloudflare Turnstile cité ; mesure d'audience décrite (une ligne par membre et par jour, 61 jours, puis totaux seulement)
- [ ] Droits « Modération » et « Vérification » attribués séparément ; deux personnes habilitées, avec double authentification
- [ ] Accord explicite du Dr Beikbaghban
