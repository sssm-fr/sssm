-- La Caserne : état des lieux pendant les essais réels. LECTURE SEULE, à relancer autant que nécessaire.
-- N'affiche ni pseudonyme, ni adresse, ni message, ni code.
with f as (select count(*) n from storage.objects where bucket_id = 'justificatifs')
select controle, resultat from (
  select 1 as n, 'La Caserne' as controle, case when ouvert then 'ouverte' else 'FERMÉE' end || ', inscriptions ' || case when inscriptions_ouvertes then 'ouvertes' else 'fermées' end || ', conservation ' || conservation_jours || ' jours' as resultat from prive.reglages
  union all select 2, 'Comptes', coalesce((select string_agg(statut || ' : ' || nb, ', ' order by statut) from (select statut, count(*) nb from prive.comptes group by 1) x), 'aucun')
  union all select 3, 'Demandes à examiner', count(*)::text from prive.demandes
  union all select 4, 'Photos de carte dans le stockage', n::text from f
  union all select 5, 'Photos en attente d''effacement', count(*)::text from prive.fichiers_a_effacer
  union all select 6, 'E-mails de décision non partis', count(*) || case when bool_or(essais > 0) then ', dont au moins un déjà tenté' else '' end from prive.courriels
  union all select 7, 'Signalements non traités', count(*)::text from prive.signalements where decision is null
  union all select 8, 'Messages enregistrés', count(*)::text from public.messages
  union all select 9, 'Sessions encore ouvertes de membres bannis (attendu 0)', count(*)::text from auth.sessions s join prive.comptes c on c.id = s.user_id where c.statut = 'banni'
  union all select 10, 'Pseudonyme, profession ou code gardés par Auth (attendu 0)', ((select count(*) from auth.identities where identity_data ?| array['pseudo', 'metier', 'code', 'charte']) + (select count(*) from auth.users where raw_user_meta_data ?| array['pseudo', 'metier', 'code', 'charte']))::text
  union all select 11, 'Traces de sécurité, dont comptes supprimés ou acteur non identifié', (select count(*) || ', dont ' || count(*) filter (where not exists (select 1 from auth.users u where u.id::text = a.payload ->> 'actor_id')) from auth.audit_log_entries a)
  union all select 12, 'Tâches automatiques en échec depuis une heure (attendu 0)', count(*)::text from cron.job_run_details where status = 'failed' and start_time > now() - interval '1 hour'
  union all select 13, 'Appels de fonctions en échec depuis une heure (attendu 0)', count(*)::text from net._http_response where created > now() - interval '1 hour' and (status_code is distinct from 200)
  union all select 14, 'Dossiers de preuves en cours, prochaine échéance', count(*) || coalesce(', ' || to_char(min(expire_le) at time zone 'Europe/Paris', 'DD/MM/YYYY'), '') from prive.dossiers_preuves where expire_le > now()
  union all select 15, 'Dossiers de preuves échus depuis plus de 20 minutes (attendu 0)', count(*)::text from prive.dossiers_preuves where expire_le < now() - interval '20 minutes' and prive.obstacle_effacement(id) is null
  union all select 16, 'Dossiers sous préservation, échéance dépassée : à réexaminer (attendu 0)', count(*)::text from prive.dossiers_preuves where expire_le <= now() and prive.obstacle_effacement(id) is not null
) x order by n;
