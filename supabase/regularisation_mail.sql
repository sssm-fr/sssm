-- La Caserne : régularisation des comptes validés autrefois par simple e-mail. Après correctif_admission.sql, inscriptions fermées.
-- Étape 1, sans rien modifier : exécutez ce fichier tel quel et lisez le tableau. Votre compte doit y figurer « jamais touché ».
-- Étape 2, pour agir : remplacez « non » par « oui » dans la ligne ci-dessous, puis exécutez de nouveau.
-- Effet : ces comptes repassent « en attente », gardent pseudonyme et compte, perdent l'accès aux salons et leurs droits d'équipe, et reçoivent un e-mail.
--         Ils ont 30 jours pour présenter un justificatif ou un parrainage. Ensuite, le compte est effacé.
-- Sécurité : si un seul compte administrateur changeait, tout serait annulé. Un compte suspendu n'est pas touché ici : à la fin de sa sanction, il repassera de lui-même par l'admission. Un compte banni aussi, si le bannissement est levé.
do $regul$
declare agir text := 'non';
  avant jsonb; apres jsonb; n int; begin
  perform set_config('caserne.regularises', 'aucun : simple lecture', false);
  if agir <> 'oui' then return; end if;
  if (select inscriptions_ouvertes from prive.reglages) then raise exception 'Fermez d''abord les inscriptions : Administration > Réglages. Rien n''a été modifié.'; end if;
  if not exists (select 1 from prive.comptes c join auth.mfa_factors f on f.user_id = c.id and f.status = 'verified' where c.administrateur and c.statut = 'verifie' and c.methode is distinct from 'mail') then
    raise exception 'Aucun administrateur actif avec double authentification et admission régulière. Rien n''a été modifié.'; end if;
  select jsonb_agg(to_jsonb(c) order by c.id) into avant from prive.comptes c where c.administrateur;
  n := prive.regulariser_comptes_mail();
  select jsonb_agg(to_jsonb(c) order by c.id) into apres from prive.comptes c where c.administrateur;
  if avant is distinct from apres then raise exception 'Un compte administrateur aurait changé. Tout est annulé.'; end if;
  perform set_config('caserne.regularises', n::text, false);
end $regul$;
select compte, situation, effet from (
  select 0 as rang, 'Comptes régularisés à l''instant' as compte, current_setting('caserne.regularises', true) as situation, '' as effet
  union all select 1, p.pseudo, 'administrateur, ' || c.statut || ', admis par : ' || coalesce(c.methode, 'inconnu') || case when exists (select 1 from auth.mfa_factors f where f.user_id = c.id and f.status = 'verified') then ', double authentification active' else ', SANS double authentification' end, 'jamais touché'
    from prive.comptes c join public.profils p on p.id = c.id where c.administrateur
  union all select 2, p.pseudo, c.statut || ', admis par e-mail' || case when c.moderateur or c.verificateur then ', avec droits d''équipe' else '' end, case when c.statut = 'verifie' then 'repasse en attente' || case when c.moderateur or c.verificateur then ', droits à rendre à la main' else '' end else 'passera en attente à la fin de sa suspension' end
    from prive.comptes c join public.profils p on p.id = c.id where c.methode = 'mail' and not c.administrateur and c.statut in ('verifie','suspendu')
) t order by rang, compte;
