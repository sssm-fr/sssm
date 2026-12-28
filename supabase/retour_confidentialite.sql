-- La Caserne : retour en arrière du correctif de confidentialité, version 1 ou 2. Peut être relancé sans risque.
-- Retire la règle de nettoyage, l'effacement programmé des traces et les fonctions associées. N'efface aucun compte ni aucune trace.
-- Après ce script, les nouvelles inscriptions laissent de nouveau une copie dans auth.identities, et les traces de sécurité sont gardées SANS limite.
-- Ce qu'il ne peut pas rétablir : les copies déjà retirées de auth.identities, et les traces déjà effacées par la tâche quotidienne.
begin;
do $$ declare j text; begin
  if to_regprocedure('cron.unschedule(text)') is not null then
    for j in execute 'select jobname from cron.job where jobname in (''caserne-traces'', ''caserne-journal-auth'')' loop perform cron.unschedule(j); end loop; end if;
end $$;
drop function if exists prive.nettoyer_identite() cascade;   -- « cascade » ne retire que la règle caserne_identite
drop function if exists prive.purger_traces(); drop function if exists prive.purger_journal_auth();
drop function if exists prive.consulter_traces(text, timestamptz, timestamptz, uuid);
-- Le registre des préservations et la protection du journal applicatif restent en place : les retirer pourrait faire perdre des preuves.
-- Rétablit la fonction d'origine, que la version 1 modifiait
create or replace function prive.avant_depart() returns trigger language plpgsql security definer set search_path = '' as $$
begin insert into prive.fichiers_a_effacer (chemin) select fichier from prive.demandes where user_id = old.id and fichier is not null on conflict do nothing;
  perform prive.compter('departs'); return old; end $$;
commit;
select 'Règle de nettoyage' as controle, count(*)::text as resultat, '0' as attendu from pg_trigger where tgname = 'caserne_identite'
union all select 'Fonctions d''effacement des traces', count(*)::text, '0' from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'prive' and p.proname in ('purger_traces', 'purger_journal_auth')
union all select 'Préservations actives', case when to_regclass('prive.preservations') is null then '0' else (xpath('/row/n/text()', query_to_xml('select count(*) n from prive.preservations where levee_le is null', false, true, '')))[1]::text end, 'inchangé';
