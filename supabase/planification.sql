-- La Caserne : tâches automatiques. À exécuter APRÈS le déploiement des trois fonctions. Peut être relancé sans risque.
-- Aucun secret à écrire ici. Avant de lancer ce script, créez dans Supabase > Integrations > Vault un secret
--   nom : caserne_taches        valeur : exactement celle du secret CASERNE_TACHES des Edge Functions
create extension if not exists pg_cron;
create extension if not exists pg_net;

do $$ begin
  if not exists (select 1 from vault.decrypted_secrets where name = 'caserne_taches' and length(decrypted_secret) >= 32) then
    raise exception 'Secret « caserne_taches » absent du Vault, ou plus court que 32 caractères. Créez-le, puis relancez ce script.'; end if;
end $$;

-- Appelle une fonction serveur avec le secret lu dans le Vault. Le secret n'apparaît ni dans les tâches, ni dans leurs journaux.
create or replace function prive.appeler(p_fonction text) returns bigint language plpgsql security definer set search_path = '' as $$
begin
  if p_fonction not in ('envoyer-courriels', 'effacer-justificatifs') then raise exception 'Fonction inconnue'; end if;
  return net.http_post(url := 'https://wrhnhvuqyfkofopwpjhk.supabase.co/functions/v1/' || p_fonction, body := '{}'::jsonb,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-caserne', (select decrypted_secret from vault.decrypted_secrets where name = 'caserne_taches')),
    timeout_milliseconds := 30000);
end $$;
revoke all on function prive.appeler(text) from public, anon, authenticated, service_role;

select cron.schedule('caserne-minute', '* * * * *', 'select prive.chaque_minute()');
select cron.schedule('caserne-purge', '*/10 * * * *', 'select prive.purger()');
-- Les fonctions ne sont appelées que s'il y a du travail
select cron.schedule('caserne-justificatifs', '*/10 * * * *', $$select prive.appeler('effacer-justificatifs') where exists (select 1 from public.serveur_fichiers_a_effacer())$$);
select cron.schedule('caserne-courriels', '* * * * *', $$select prive.appeler('envoyer-courriels') where exists (select 1 from prive.courriels where pas_avant <= now() and essais < 5)$$);
-- Traces d'Auth : 30 jours au plus, et rien pour un compte disparu (correctif n° 2)
select cron.schedule('caserne-journal-auth', '37 3 * * *', 'select prive.purger_journal_auth()');
-- Le journal de pg_cron grossit sans limite : on garde 3 jours
select cron.schedule('caserne-journal-cron', '17 3 * * *', $$delete from cron.job_run_details where end_time < now() - interval '3 days'$$);

-- Attendu : cinq lignes, toutes actives
select jobname as tache, schedule as rythme, active from cron.job where jobname like 'caserne-%' order by jobname;
