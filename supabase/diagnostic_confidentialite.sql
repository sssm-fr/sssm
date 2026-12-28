-- La Caserne : état des lieux AVANT correctif_confidentialite.sql. LECTURE SEULE, une seule requête.
-- N'affiche ni pseudonyme, ni adresse, ni code, ni identifiant : seulement des totaux et des noms de rubriques.
with t as (select a.created_at, a.payload ->> 'action' as action, a.payload ->> 'actor_id' as acteur, a.ip_address, exists (select 1 from auth.users u where u.id::text = a.payload ->> 'actor_id') as connu from auth.audit_log_entries a),
i as (select * from auth.identities)
select rubrique, controle, resultat from (
  select 1 as n, 'Préalable' as rubrique, 'Version 1 du correctif déjà exécutée' as controle, case when to_regprocedure('prive.purger_journal_auth()') is null then 'non' else 'OUI : arrêtez-vous et écrivez-moi' end as resultat
  union all select 2, 'Préalable', 'Droits nécessaires présents', case when has_table_privilege('auth.identities', 'TRIGGER') and has_table_privilege('auth.identities', 'UPDATE') and has_table_privilege('auth.audit_log_entries', 'SELECT') and has_table_privilege('auth.audit_log_entries', 'DELETE') then 'oui' else 'NON' end
  union all select 3, 'A. Données redondantes', 'Identités contenant une copie à effacer', (select count(*) from i where identity_data ?| array['pseudo', 'metier', 'code', 'charte']) || ' sur ' || (select count(*) from i)
  union all select 4, 'A. Données redondantes', 'Rubriques présentes dans les identités', coalesce((select string_agg(distinct k, ', ' order by k) from i, jsonb_object_keys(identity_data) k), 'aucune')
  union all select 5, 'A. Données redondantes', 'Le pseudonyme et la profession restent dans nos tables', (select count(*) from i join public.profils p on p.id = i.user_id where p.pseudo <> '' and p.metier <> '') || ' sur ' || (select count(*) from i)
  union all select 6, 'Preuve de la charte', 'Comptes avec date d''acceptation', (select count(charte_acceptee_le) || ' sur ' || count(*) from prive.comptes)
  union all select 7, 'Preuve de la charte', 'Date proche de la création du compte', (select count(*) filter (where abs(extract(epoch from c.charte_acceptee_le - u.created_at)) < 60) || ' sur ' || count(*) from prive.comptes c join auth.users u on u.id = c.id)
  union all select 10, 'B. Traces de sécurité', 'Total, période et place occupée', (select count(*) || ', du ' || coalesce(to_char(min(created_at) at time zone 'Europe/Paris', 'DD/MM/YYYY'), '-') || ' au ' || coalesce(to_char(max(created_at) at time zone 'Europe/Paris', 'DD/MM/YYYY'), '-') from t) || ', ' || pg_size_pretty(pg_total_relation_size('auth.audit_log_entries'))
  union all select 11, 'B. Traces de sécurité', 'Par type d''événement', coalesce((select string_agg(action || ' : ' || nb, ', ' order by nb desc, action) from (select coalesce(action, '(sans type)') action, count(*) nb from t group by 1) x), 'aucun')
  union all select 12, 'B. Traces de sécurité', 'Sans acteur indiqué', (select count(*)::text from t where coalesce(acteur, '') = '')
  union all select 13, 'B. Traces de sécurité', 'Acteur ne correspondant à aucun compte actuel', (select count(*)::text from t where coalesce(acteur, '') <> '' and not connu)
  union all select 14, 'B. Traces de sécurité', 'Que la version 1 aurait effacées aussitôt', (select count(*)::text from t where not connu or created_at < now() - interval '30 days')
  union all select 15, 'B. Traces de sécurité', 'Que la version 2 effacerait à sa première nuit', (select count(*)::text from t where created_at < now() - case when action = 'token_refreshed' then interval '30 days' else interval '6 months' end)
  union all select 16, 'B. Traces de sécurité', 'Comportant une adresse IP', (select count(*)::text from t where ip_address <> '')
  union all select 17, 'B. Traces de sécurité', 'Rôles pouvant les lire', (select string_agg(rolname, ', ' order by rolname) from pg_roles where rolname in ('anon', 'authenticated', 'service_role', 'dashboard_user', 'postgres') and has_table_privilege(oid, 'auth.audit_log_entries', 'select'))
  union all select 18, 'B. Traces de sécurité', 'Protection par ligne active', (select case when relrowsecurity then 'oui' else 'non' end from pg_class where oid = 'auth.audit_log_entries'::regclass)
  union all select 20, 'C. Journal applicatif', 'Entrées, plus ancienne', (select count(*) || ', ' || coalesce(to_char(min(le) at time zone 'Europe/Paris', 'DD/MM/YYYY'), '-') from prive.journal)
) x order by n;
