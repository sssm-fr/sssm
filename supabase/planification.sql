-- Tâches automatiques. À exécuter APRÈS la migration et le déploiement des deux fonctions.
-- Avant : Database > Extensions, activer pg_cron et pg_net. Puis remplacer les deux valeurs ci-dessous
-- dans l'éditeur Supabase uniquement. Ne jamais enregistrer ce fichier rempli dans GitHub.
select vault.create_secret('https://VOTRE-PROJET.supabase.co/functions/v1/effacer-justificatifs', 'caserne_url_effacement');
select vault.create_secret('LA-VALEUR-DE-CASERNE_TACHES', 'caserne_taches');

select cron.schedule('caserne-minute', '* * * * *', 'select prive.chaque_minute()');
select cron.schedule('caserne-purge', '*/10 * * * *', 'select prive.purger()');
select cron.schedule('caserne-justificatifs', '*/10 * * * *', $$
  select net.http_post(url := (select decrypted_secret from vault.decrypted_secrets where name = 'caserne_url_effacement'),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-caserne', (select decrypted_secret from vault.decrypted_secrets where name = 'caserne_taches')), body := '{}'::jsonb) $$);
-- Le journal de pg_cron grossit sans limite : on garde 3 jours
select cron.schedule('caserne-journal-cron', '17 3 * * *', $$ delete from cron.job_run_details where end_time < now() - interval '3 days' $$);
