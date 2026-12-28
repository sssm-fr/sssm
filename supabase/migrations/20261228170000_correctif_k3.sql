-- La Caserne : correctif n° 1, pour la base DÉJÀ installée. Ne supprime ni ne recrée rien. Peut être relancé sans risque.
-- K3 : l'option Supabase « Enable automatic RLS » a ajouté public.rls_auto_enable(), que l'API laisse exécuter à tous.
-- On retire seulement ce droit. La protection automatique continue : Postgres ne vérifie pas ce droit quand il la déclenche.
do $$ begin
  if to_regprocedure('public.rls_auto_enable()') is not null then
    revoke execute on function public.rls_auto_enable() from public, anon, authenticated;
  end if;
end $$;

-- Contrôle, en lecture seule. Attendu : « presents_total » sur la première ligne.
select 'Fonctions ouvertes aux anonymes' as controle, coalesce(string_agg(p.proname, ', ' order by p.proname), 'aucune') as resultat
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname in ('public', 'prive') and has_function_privilege('anon', p.oid, 'execute') and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
union all
select 'Protection automatique des nouvelles tables', coalesce((select case evtenabled when 'D' then 'désactivée' else 'active' end from pg_event_trigger where evtname = 'ensure_rls'), 'non installée (sans gravité)')
union all
select 'Partitions du temps réel', count(*)::text || case when count(*) = 0 then ' : normal tant qu''aucun navigateur ne s''est connecté' else '' end
  from pg_inherits where inhparent = to_regclass('realtime.messages');
