-- La Caserne : état du compte administrateur et absence de résidu des tests. LECTURE SEULE.
-- N'affiche ni pseudonyme, ni adresse e-mail, ni identifiant, ni code.
with a as (select c.*, u.email_confirmed_at, u.encrypted_password, u.raw_user_meta_data from prive.comptes c join auth.users u on u.id = c.id where c.administrateur),
r(n, controle, resultat, attendu) as (
  select 1, 'Administrateurs', count(*)::text, '1' from a
  union all select 2, 'Statut', coalesce(string_agg(statut, ', '), 'aucun'), 'verifie' from a
  union all select 3, 'Habilité aux justificatifs', coalesce(bool_and(habilite)::text, 'aucun'), 'true' from a
  union all select 4, 'Vérifié comme fondateur', coalesce(bool_and(methode = 'fondateur' and verifie_le is not null)::text, 'aucun'), 'true' from a
  union all select 5, 'E-mail confirmé et mot de passe présent', coalesce(bool_and(email_confirmed_at is not null and encrypted_password <> '')::text, 'aucun'), 'true' from a
  union all select 6, 'Fiche de membre présente', count(*)::text, '1' from a join public.profils p on p.id = a.id
  union all select 7, 'Double authentification active', count(distinct a.id)::text, '1' from a join auth.mfa_factors f on f.user_id = a.id and f.factor_type = 'totp' and f.status = 'verified'
  union all select 8, 'Invitation du fondateur utilisée par ce compte', count(*)::text, '1' from a join prive.invitations i on i.utilise_par = a.id and i.genre = 'fondateur'
  union all select 9, 'Ni suspension ni motif', coalesce(bool_and(suspendu_jusqu_a is null and motif is null)::text, 'aucun'), 'true' from a
  union all select 10, 'Comptes sans fiche ou sans statut', (select count(*) from auth.users u left join prive.comptes c on c.id = u.id left join public.profils p on p.id = u.id where c.id is null or p.id is null)::text, '0'
  union all select 11, 'Résidus des tests', ((select count(*) from pg_namespace where nspname = 'essai') + (select count(*) from auth.users where email like '%@essai.invalid')
    + (select count(*) from public.salons where code like 'essai-%') + (select count(*) from prive.domaines where domaine like '%.example') + (select count(*) from pg_class where relname = 'essai_rls_auto')
    + (select count(*) from prive.stats_jour where jour < '2026-01-01'))::text, '0'
  union all select 12, 'La Caserne', case when ouvert then 'ouverte' else 'fermée' end, 'fermée' from prive.reglages)
select controle, resultat, attendu, case when resultat = attendu then 'OK' else 'À VOIR' end as avis from r order by n;
