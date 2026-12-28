-- La Caserne : vérifie que la base joint les fonctions serveur. N'envoie aucun e-mail et n'efface aucun fichier utile.
-- 1. Exécutez cette ligne seule :
select prive.appeler('effacer-justificatifs'), prive.appeler('envoyer-courriels');

-- 2. Attendez 10 secondes, puis exécutez celle-ci seule :
select status_code as statut, left(content, 80) as reponse, error_msg as erreur, created as heure from net._http_response order by created desc limit 2;
-- Attendu : deux fois 200, réponse 0.   401 : les deux valeurs de CASERNE_TACHES diffèrent, ou la vérification JWT est restée activée.
-- 404 : nom de fonction différent.      500 « Non configuré » : BREVO_API_KEY absente.      500 « Erreur base » : écrivez-moi.
