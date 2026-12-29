-- La Caserne : régularisation des comptes validés autrefois par simple e-mail. À exécuter SEULEMENT si vous l'avez décidé, après correctif_admission.sql.
-- Étape 1, sans rien modifier : exécutez ce fichier tel quel. Il compte les comptes concernés.
-- Étape 2, pour agir : retirez les deux tirets devant « select prive.regulariser_comptes_mail() » et exécutez de nouveau.
-- Effet : ces comptes repassent « en attente », gardent pseudonyme et compte, perdent l'accès aux salons et leurs droits d'équipe, et reçoivent un e-mail. Ils ont 30 jours pour présenter un justificatif ou un parrainage. Ensuite, le compte est effacé.
-- Les comptes administrateurs ne sont jamais touchés, ni les comptes suspendus : relancez après la fin de la suspension.
-- select prive.regulariser_comptes_mail() as "Comptes régularisés";
select 'Comptes vérifiés par e-mail seul' as controle, count(*) as nombre from prive.comptes where statut = 'verifie' and methode = 'mail' and not administrateur
union all select 'dont membres de l''équipe : droits à rendre à la main', count(*) from prive.comptes where statut = 'verifie' and methode = 'mail' and not administrateur and (moderateur or verificateur)
union all select 'Suspendus, à revoir plus tard', count(*) from prive.comptes where statut = 'suspendu' and methode = 'mail'
union all select 'Administrateurs, à examiner à la main', count(*) from prive.comptes where methode = 'mail' and administrateur;
