# La Caserne

- `index.html`, `app.js`, `configuration.js` : application reliée à Supabase. Aucun droit n'est décidé par la page.
- `charte.html`, `confidentialite.html`, `mentions-legales.html` : textes, encore à l'état de projet.
- Aucune image de décor : portes, enseigne et pictogrammes sont en HTML, CSS et SVG. Vraies photographies à venir dans `photos/` (voir `configuration.js`). Police : Figtree (licence OFL).
- `maquette/` : maquette cliquable, sans réseau. **Tout y est fictif.** À ne pas publier.
- `supabase/tests/banc/` (à la racine du dépôt) : essai complet de la page contre le vrai schéma.
Adresse prévue : `sssm.fr/caserne/`. Branche `feature/la-caserne`, ne pas fusionner sans l'accord du Dr Beikbaghban.

Pour la maquette, ouvrir `maquette/index.html`, ou lancer `python3 -m http.server` à la racine puis `/caserne/`.
Écrans : `#accueil`, `#salons`, `#admin`.

## Décisions validées le 28 décembre 2026
- Bêta fermée sur invitation, 15 à 30 personnes ; codes contrôlés côté serveur.
- Conservation de 7 jours, réglable.
- Salons activables un par un. Bêta avec cinq salons : Le café du SSSM, Infirmiers, Médecins, Autres professions de santé,
  Formation et pratiques professionnelles. Pharmaciens, Vétérinaires et Psychologues sont prêts mais fermés.
- Validation humaine obligatoire, deux personnes habilitées au plus pour les justificatifs, BSPP et BMPM admis.
- Ni messagerie privée, ni fichiers, ni salons vocaux au départ.
- Département facultatif, masqué par défaut, et jamais affiché avec le statut « De garde ».
- Communauté indépendante, sans lien officiel avec les SDIS.
- Éditeur responsable, conservation légale et confidentialité à régler avant la bêta.

Le socle technique (base, droits, tests, fonctions) est dans `supabase/`, à installer avec `supabase/CONFIGURATION.md`.
La présence passe par la base et non par « Presence » de Supabase, qu'un navigateur peut falsifier.

## Accès privé (décidé le 28 décembre 2026)
Réservé aux personnels de santé des services d'incendie et de secours. L'inscription n'ouvre aucun salon.

| Statut | Son profil et sa demande | Salons, messages, présence | Écrire |
| --- | --- | --- | --- |
| `en_attente` | oui | non | non |
| `verifie` | oui | oui | oui |
| `suspendu` | oui, avec motif et date de fin | non | non |
| `banni` | motif seulement | non | non |

Règles à appliquer dans Supabase, jamais seulement dans la page :
- Une fonction `est_membre_actif()` lit le statut **dans la table** à chaque requête, pas dans le jeton de session.
  Toutes les politiques RLS des salons, messages, profils et de `realtime.messages` l'utilisent. Refus par défaut.
- Seules des fonctions serveur changent un statut ou un rôle. Un membre ne peut pas modifier le sien.
- Canaux temps réel privés uniquement (accès public désactivé). Ils ne portent que des identifiants opaques.
- L'accueil public n'affiche aucun chiffre de présence.
- Table `verifications` séparée des profils, lisible par les seuls modérateurs habilités (double authentification),
  chaque consultation étant inscrite au journal.

Preuves acceptées, avec décision d'un modérateur dans tous les cas :
1. **E-mail institutionnel** : adresse individuelle, domaine approuvé en correspondance exacte, code à 6 chiffres
   (les messageries d'entreprise ouvrent parfois les liens à la place du destinataire). On garde le domaine et une
   empreinte HMAC de l'adresse. Cet e-mail prouve le rattachement au service, pas la profession de santé.
2. **Carte professionnelle** : espace de stockage privé, adresse de lecture de courte durée. Effacée dès la décision, 7 jours au plus.
3. **Parrainage** : code à usage unique, 7 jours, trois en cours au plus par parrain. Le parrain ne peut pas valider son filleul.
   Attendre un délai (par exemple 30 jours) avant qu'un membre parrainé puisse parrainer.

Après décision, on ne garde que : méthode, date, modérateur, résultat.
**Matricule : non collecté**, et à masquer sur la carte. Nous n'avons aucun moyen de le contrôler, un collègue peut le connaître,
et il relie un pseudonyme à une personne.

Tests obligatoires avant la bêta : pour chaque statut, tenter lecture, écriture, abonnement temps réel et lecture d'une preuve
directement par l'API, sans passer par la page.

## Version 2 (28 décembre 2026)
- **Présence publique** : avant connexion, une seule fonction serveur renvoie un entier, le total des présents, mis en cache une minute.
  Aucun détail par salon n'est transmis à la page. Sous 5 présents, le nombre n'est pas affiché.
- **Rôles** : membre, modérateur, administrateur. Le modérateur traite demandes, signalements et suspensions.
  L'administrateur ajoute bannissement, rôles, domaines, invitations, salons et réglages. Droit séparé, à deux personnes au plus,
  pour ouvrir un justificatif. Chaque action est contrôlée par la base ; masquer un bouton n'est pas une protection.
- **Salons créés par les membres (plus tard)** : la table `salons` prévoit dès le départ `type` (permanent, temporaire),
  `etat` (propose, ouvert, ferme, refuse), `propose_par`, `valide_par`, `ferme_le`. Un salon proposé n'est visible que de son auteur
  et des administrateurs. Un salon temporaire se ferme seul à `ferme_le`.
- **Notifications** : éteintes par défaut, réglables par appareil, sans son, sans vibration ni texte du message, muettes « De garde ».
  D'abord page ouverte seulement. L'autorisation du navigateur n'est demandée qu'à l'activation.
- **Clavier mobile** : la page suit `visualViewport`. À vérifier sur de vrais iPhone et Android.
- **Déconnexion** : ferme la session et vide les messages gardés en mémoire.

## Bannissement : couper la lecture (à construire et à mesurer)
Le canal temps réel ne transporte que l'identifiant du nouveau message, jamais son texte. Chaque client
relit le texte dans la base, où la politique RLS vérifie à chaque lecture que le compte est vérifié et actif (même règle pour une suspension).
Un banni connecté au canal ne reçoit donc aucun texte postérieur au bannissement.
Ses sessions sont aussi révoquées. Contrepartie : une lecture de plus par message et par présent.
Test prévu : bannir un compte connecté pendant un envoi continu, relever le dernier texte reçu, 20 essais.

## Données
Aucune donnée personnelle, sauvegarde ou clé secrète dans ce dépôt, qui est public.
Sauvegardes chiffrées hors dépôt, avec un essai de restauration avant la bêta.

Polices Inter et Fraunces : licence SIL Open Font License 1.1.
