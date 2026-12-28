-- La Caserne : correctif n° 4, « UPDATE requires a WHERE clause ». Indépendant des correctifs n° 2 et 3 : peut être exécuté avant ou après eux.
-- Cause : l'API de Supabase charge l'extension safeupdate, qui refuse tout UPDATE ou DELETE sans WHERE, y compris à l'intérieur des fonctions.
-- L'éditeur SQL ne la charge pas : le défaut n'apparaissait donc que depuis la page. La protection reste active, ce sont les fonctions qui s'y conforment.
-- N'efface rien, ne change aucun réglage ni aucun droit. Peut être relancé sans risque.
begin;
do $$ begin if to_regprocedure('public.changer_reglages(jsonb)') is null or to_regprocedure('prive.chaque_minute()') is null then raise exception 'La Caserne n''est pas installée. Rien n''a été modifié.'; end if; end $$;

-- « where id » : la table des réglages n'a qu'une ligne, dont la clé vaut toujours vrai
create or replace function public.changer_reglages(p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare avant boolean; begin perform prive.exiger(prive.est_admin()); select ouvert into avant from prive.reglages for update;
  update prive.reglages set ouvert = coalesce((p ->> 'ouvert')::boolean, ouvert), inscriptions_ouvertes = coalesce((p ->> 'inscriptions_ouvertes')::boolean, inscriptions_ouvertes),
    conservation_jours = coalesce((p ->> 'conservation_jours')::int, conservation_jours), capacite = coalesce((p ->> 'capacite')::int, capacite), messages_par_minute = coalesce((p ->> 'messages_par_minute')::int, messages_par_minute)
    where id;
  perform prive.noter('administration', 'réglages modifiés', null, left(p::text, 200));
  if (p ->> 'ouvert')::boolean is distinct from avant and p ? 'ouvert' then
    if avant then delete from prive.presences where user_id is not null; update prive.reglages set total_public = null where id; end if;
    perform prive.diffuser('{}'::jsonb, case when avant then 'arret' else 'ouverture' end, 'caserne'); end if; end $$;

-- Tâche planifiée : elle passe hors de l'API et fonctionnait. Mise en conformité par précaution.
create or replace function prive.chaque_minute() returns void language plpgsql security definer set search_path = '' as $$
declare n int; begin delete from prive.presences where vu_le < now() - interval '5 minutes';
  select count(*) into n from prive.presences where vu_le > now() - interval '90 seconds';
  update prive.reglages set total_public = case when n >= 5 then n end where id;
  insert into prive.frequentation values (date_trunc('hour', now()), n) on conflict (heure) do update set maximum = greatest(prive.frequentation.maximum, excluded.maximum);
  insert into prive.stats_jour (jour, pic) values (prive.jour(), n) on conflict (jour) do update set pic = greatest(prive.stats_jour.pic, excluded.pic);
  insert into prive.stats_salon (jour, salon_id, pic) select prive.jour(), salon_id, count(*) from prive.presences where vu_le > now() - interval '90 seconds' and salon_id is not null group by salon_id
    on conflict (jour, salon_id) do update set pic = greatest(prive.stats_salon.pic, excluded.pic); end $$;
commit;

-- Contrôle, en lecture seule. N'affiche aucune donnée personnelle.
select 'Fonctions contenant un UPDATE ou un DELETE sans WHERE' as controle, coalesce(string_agg(distinct p.oid::regprocedure::text, ', '), 'aucune') as resultat, 'aucune' as attendu
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace, regexp_matches(regexp_replace(p.prosrc, '--[^\n]*', '', 'g'), '(\mupdate\s+(?:only\s+)?[\w.]+(?:\s+(?:as\s+)?\w+)?\s+set\M[^;]*|\mdelete\s+from\M[^;]*)', 'gi') m
  where n.nspname in ('public', 'prive') and m[1] !~* '\mwhere\M'
union all select 'Protection Supabase toujours active sur l''API', case when exists (select 1 from pg_roles where rolname = 'authenticator' and array_to_string(rolconfig, ',') like '%safeupdate%') then 'oui' else 'non' end, 'oui'
union all select 'Réglages modifiables par un visiteur', has_function_privilege('anon', 'public.changer_reglages(jsonb)', 'execute')::text, 'false'
union all select 'Réglages lisibles ou modifiables directement', (has_table_privilege('authenticated', 'prive.reglages', 'select') or has_table_privilege('authenticated', 'prive.reglages', 'update'))::text, 'false'
union all select 'Une seule ligne de réglages', count(*)::text, '1' from prive.reglages;
