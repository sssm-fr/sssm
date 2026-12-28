-- La Caserne : corrige l'adresse du projet dans prive.appeler. Ne touche ni aux données, ni aux cinq tâches, ni au secret du Vault.
-- Les tâches appellent cette fonction par son nom : elles prennent la correction au passage suivant. Peut être relancé sans risque.
create or replace function prive.appeler(p_fonction text) returns bigint language plpgsql security definer set search_path = '' as $$
begin
  if p_fonction not in ('envoyer-courriels', 'effacer-justificatifs') then raise exception 'Fonction inconnue'; end if;
  return net.http_post(url := 'https://wrhnhvuqyfkofopwpjhk.supabase.co/functions/v1/' || p_fonction, body := '{}'::jsonb,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-caserne', (select decrypted_secret from vault.decrypted_secrets where name = 'caserne_taches')),
    timeout_milliseconds := 30000);
end $$;
revoke all on function prive.appeler(text) from public, anon, authenticated, service_role;

-- Contrôle : attendu « true » et 5
select pg_get_functiondef('prive.appeler(text)'::regprocedure) like '%https://wrhnhvuqyfkofopwpjhk.supabase.co/functions/v1/%' as adresse_corrigee,
  (select count(*) from cron.job where jobname like 'caserne-%' and active) as taches_actives;
