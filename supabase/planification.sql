-- Tâches automatiques. À exécuter APRÈS la migration et le déploiement des deux fonctions.
-- Avant : Database > Extensions, activer pg_cron et pg_net. Puis remplacer LA-VALEUR-DE-CASERNE_TACHES ci-dessous
-- dans l'éditeur Supabase uniquement. Ne jamais enregistrer ce fichier rempli dans GitHub.
select vault.create_secret('https://wrhnhvuqykofopwpjhk.supabase.co/functions/v1/', 'caserne_url_fonctions');
select vault.create_secret('LA-VALEUR-DE-CASERNE_TACHES', 'caserne_taches');

select cron.schedule('caserne-minute', '* * * * *', 'select prive.chaque_minute()');
select cron.schedule('caserne-purge', '*/10 * * * *', 'select prive.purger()');
select cron.schedule('caserne-justificatifs', '*/10 * * * *', $$
  select net.http_post(url := (select decrypted_secret from vault.decrypted_secrets where name = 'caserne_url_fonctions') || 'effacer-justificatifs',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-caserne', (select decrypted_secret from vault.decrypted_secrets where name = 'caserne_taches')), body := '{}'::jsonb) $$);
-- E-mails de décision : la fonction n'est appelée que s'il y a quelque chose à envoyer
select cron.schedule('caserne-courriels', '* * * * *', $$
  select net.http_post(url := (select decrypted_secret from vault.decrypted_secrets where name = 'caserne_url_fonctions') || 'envoyer-courriels',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-caserne', (select decrypted_secret from vault.decrypted_secrets where name = 'caserne_taches')), body := '{}'::jsonb)
  where exists (select 1 from prive.courriels where pas_avant <= now() and essais < 5) $$);
-- Le journal de pg_cron grossit sans limite : on garde 3 jours
select cron.schedule('caserne-journal-cron', '17 3 * * *', $$ delete from cron.job_run_details where end_time < now() - interval '3 days' $$);
