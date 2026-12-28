# La Caserne (maquette)

Maquette cliquable, sans réseau ni base de données. **Tout est fictif** (`donnees-fictives.js`).
Adresse prévue : `sssm.fr/caserne/`. Branche `feature/la-caserne`, ne pas fusionner sans l'accord du Dr Beikbaghban.

Ouvrir `index.html`, ou lancer `python3 -m http.server` à la racine puis `/caserne/`.
Écrans : `#accueil`, `#salons`, `#admin`.

## Décisions validées le 28 décembre 2026
- Bêta fermée sur invitation, 15 à 30 personnes ; codes contrôlés côté serveur.
- Conservation de 7 jours, réglable.
- Salons activables un par un. « Pratiques professionnelles » remplace « Retours d'expérience ».
- Ni messagerie privée, ni fichiers, ni salons vocaux au départ.
- Département facultatif, masqué par défaut, et jamais affiché avec le statut « De garde ».
- Communauté indépendante, sans lien officiel avec les SDIS.
- Éditeur responsable, conservation légale et confidentialité à régler avant la bêta.

## Bannissement : couper la lecture (à construire et à mesurer)
Le canal temps réel ne transporte que l'identifiant du nouveau message, jamais son texte. Chaque client
relit le texte dans la base, où la politique RLS vérifie à chaque lecture que le compte est actif.
Un banni connecté au canal ne reçoit donc aucun texte postérieur au bannissement.
Ses sessions sont aussi révoquées. Contrepartie : une lecture de plus par message et par présent.
Test prévu : bannir un compte connecté pendant un envoi continu, relever le dernier texte reçu, 20 essais.

## Données
Aucune donnée personnelle, sauvegarde ou clé secrète dans ce dépôt, qui est public.
Sauvegardes chiffrées hors dépôt, avec un essai de restauration avant la bêta.

Polices Inter et Fraunces : licence SIL Open Font License 1.1.
