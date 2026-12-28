-- La Caserne : créer le premier administrateur. Exécutez UNE étape à la fois (sélectionnez la ligne, puis Run).

-- ÉTAPE A. Code d'invitation, valable 2 jours, utilisable une seule fois. Copiez-le, il n'est affiché qu'ici.
select prive.premiere_invitation() as code_invitation;

-- Inscrivez-vous sur la page d'essai avec ce code, puis confirmez votre e-mail avec le code reçu.
-- N'allez pas plus loin dans la page : l'écran « Choisir un mode de vérification » ne concerne pas le fondateur.

-- ÉTAPE B. Remplacez VotrePseudo par votre pseudonyme exact, puis exécutez. Attendu : « ... est administrateur ».
select prive.nommer_premier_admin('VotrePseudo') as resultat;

-- ÉTAPE C. Vérification, en lecture seule. Attendu : une ligne, verifie, true, true.
select p.pseudo, c.statut, c.administrateur, c.habilite from prive.comptes c join public.profils p on p.id = c.id;
