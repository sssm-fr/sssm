-- La Caserne : retour en arrière du correctif n° 6. Redéployez aussi l'ancienne page. La fonction « envoyer-courriels » peut rester.
-- Efface les avis déjà notifiés et les e-mails de modération ou d'alerte encore en attente.
begin;
do $$ begin if to_regclass('prive.confirmations_mail') is not null then raise exception 'Exécutez d''abord retour_admission.sql. Rien n''a été modifié.'; end if; end $$;
create or replace function public.mon_compte() returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', c.id, 'pseudo', p.pseudo, 'metier', p.metier,
      'statut', case when c.statut = 'suspendu' and c.suspendu_jusqu_a <= now() then 'verifie' else c.statut end,
      'moderateur', c.moderateur or c.administrateur, 'verificateur', c.verificateur or c.administrateur, 'administrateur', c.administrateur, 'habilite', c.habilite, 'motif', c.motif, 'suspendu_jusqu_a', c.suspendu_jusqu_a, 'refuse', c.refuse_le is not null,
      'presence', c.presence, 'departement', c.departement, 'departement_visible', c.departement_visible, 'ouvert', r.ouvert,
      'conservation_jours', r.conservation_jours, 'charte', prive.charte_en_vigueur(), 'charte_acceptee', prive.charte_acceptee(), 'demande', (select jsonb_build_object('methode', d.methode, 'complement', d.complement, 'cree_le', d.cree_le) from prive.demandes d where d.user_id = c.id))
  from prive.comptes c join public.profils p on p.id = c.id cross join prive.reglages r where c.id = auth.uid() $$;
create or replace function prive.signaler_message(p_message bigint, p_motif text) returns void language plpgsql security definer set search_path = '' as $$
declare m public.messages; begin perform prive.exiger(prive.acces_conversations()); perform prive.limiter('signaler', 10, '1 hour');
  select * into m from public.messages where id = p_message and not masque; perform prive.exiger(m.id is not null and m.auteur_id <> auth.uid());
  insert into prive.signalements (message_id, auteur_id, par, salon, texte, motif) select m.id, m.auteur_id, auth.uid(), s.nom, m.texte, p_motif from public.salons s where s.id = m.salon_id on conflict do nothing;
  -- Patient identifiable ou information opérationnelle : retrait immédiat, un modérateur tranche ensuite
  if p_motif in ('patient','operationnel') then update public.messages set masque = true where id = m.id; end if; end $$;
drop function if exists public.traiter_signalement(bigint, boolean, text);
create or replace function public.traiter_signalement(p_id bigint, p_retirer boolean) returns void language plpgsql security definer set search_path = '' as $$
declare s prive.signalements; begin perform prive.exiger(prive.est_moderateur() and p_retirer is not null);
  select * into s from prive.signalements where id = p_id and decision is null for update; perform prive.exiger(s.id is not null and s.auteur_id is distinct from auth.uid());
  update prive.signalements set decision = case when p_retirer then 'retire' else 'restaure' end, traite_par = auth.uid(), traite_le = now() where decision is null and (id = p_id or message_id = s.message_id);
  if p_retirer then delete from public.messages where id = s.message_id; else update public.messages set masque = false where id = s.message_id; end if;
  perform prive.noter('moderation', case when p_retirer then 'message retiré' else 'signalement classé' end, s.auteur_id, s.motif); end $$;
create or replace function public.supprimer_message(p_id bigint) returns void language plpgsql security definer set search_path = '' as $$
declare a uuid; begin select auteur_id into a from public.messages where id = p_id;
  perform prive.exiger((a = auth.uid() and prive.acces_conversations()) or prive.est_moderateur());
  if a <> auth.uid() then perform prive.noter('moderation', 'message supprimé', a); end if;
  delete from public.messages where id = p_id; end $$;
create or replace function public.suspendre_membre(p_user uuid, p_heures int, p_motif text) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_moderateur() and prive.sanctionnable(p_user) and p_heures between 1 and 8760);
  update prive.comptes set statut = 'suspendu', suspendu_jusqu_a = now() + make_interval(hours => p_heures), motif = p_motif where id = p_user;
  delete from prive.presences where user_id = p_user; perform prive.noter('moderation', 'membre suspendu', p_user, p_heures || ' h');
  perform prive.diffuser('{}'::jsonb, 'compte', 'membre:' || p_user); perform prive.diffuser('{}'::jsonb, 'presence', 'caserne'); end $$;
create or replace function public.retablir_membre(p_user uuid) returns void language plpgsql security definer set search_path = '' as $$
declare s text; begin select statut into s from prive.comptes where id = p_user;
  perform prive.exiger((s = 'suspendu' and prive.est_moderateur() and prive.sanctionnable(p_user)) or (s = 'banni' and prive.est_admin()));
  -- Un compte banni avant toute vérification repasse par la vérification
  update prive.comptes set statut = case when verifie_le is null then 'en_attente' else 'verifie' end, suspendu_jusqu_a = null, motif = null where id = p_user;
  update prive.empreintes set banni = false where user_id = p_user; perform prive.noter('moderation', 'membre rétabli', p_user); end $$;
create or replace function public.bannir_membre(p_user uuid, p_motif text) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin() and p_user <> auth.uid() and exists (select 1 from prive.comptes where id = p_user and not administrateur));
  insert into prive.fichiers_a_effacer (chemin) select fichier from prive.demandes where user_id = p_user and fichier is not null on conflict do nothing;
  delete from prive.demandes where user_id = p_user;
  update prive.comptes set statut = 'banni', moderateur = false, verificateur = false, habilite = false, suspendu_jusqu_a = null, motif = p_motif where id = p_user;
  update prive.empreintes set banni = true where user_id = p_user; update prive.invitations set revoquee = true where cree_par = p_user and utilise_le is null;
  delete from prive.presences where user_id = p_user;
  begin delete from auth.sessions where user_id = p_user; exception when insufficient_privilege then null; end; -- la lecture est déjà coupée par la RLS
  perform prive.noter('moderation', 'membre banni', p_user, p_motif);
  perform prive.diffuser('{}'::jsonb, 'compte', 'membre:' || p_user); perform prive.diffuser('{}'::jsonb, 'presence', 'caserne'); end $$;
create or replace function public.statistiques(p_jours int default 30) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare j date := prive.jour(); begin perform prive.exiger(prive.est_admin()); p_jours := least(greatest(p_jours, 1), 366);
  return jsonb_build_object(
    'inscrits', (select count(*) from prive.comptes), 'verifies', (select count(*) from prive.comptes where statut = 'verifie'), 'en_attente', (select count(*) from prive.comptes where statut = 'en_attente'),
    'capacite', (select capacite from prive.reglages), 'presents', (select count(*) from prive.presences where vu_le > now() - interval '90 seconds'),
    'jours', (select coalesce(jsonb_agg(to_jsonb(d) - 'temps_reel' - 'courriels' order by d.jour), '[]') from prive.stats_jour d where d.jour > j - p_jours),
    'heures', (select coalesce(jsonb_agg(jsonb_build_object('heure', h.heure, 'maximum', h.maximum) order by h.heure), '[]') from prive.frequentation h where h.heure > now() - interval '1 day'),
    'salons', (select coalesce(jsonb_agg(jsonb_build_object('nom', s.nom, 'visiteurs_par_jour', x.v, 'messages', x.m, 'pic', x.p) order by s.ordre), '[]') from public.salons s
       join (select salon_id, round(avg(visiteurs), 1) v, sum(messages) m, max(pic) p from prive.stats_salon where jour > j - p_jours group by 1) x on x.salon_id = s.id),
    'metiers', (select coalesce(jsonb_object_agg(metier, n), '{}') from (select p.metier, count(*) n from public.profils p join prive.comptes c on c.id = p.id where c.statut = 'verifie' group by 1) x),
    'quotas', jsonb_build_array(
      jsonb_build_object('nom', 'Base de données (Mo)', 'valeur', round(pg_database_size(current_database()) / 1048576.0), 'maximum', 500),
      jsonb_build_object('nom', 'Fichiers (Mo)', 'valeur', (select round(coalesce(sum((metadata ->> 'size')::bigint), 0) / 1048576.0) from storage.objects), 'maximum', 1024),
      jsonb_build_object('nom', 'Connexions simultanées, pic sur 30 jours', 'valeur', (select coalesce(max(pic), 0) from prive.stats_jour where jour > j - 30), 'maximum', 200),
      jsonb_build_object('nom', 'Messages temps réel ce mois, estimation', 'valeur', (select coalesce(sum(temps_reel), 0) from prive.stats_jour where jour >= date_trunc('month', j)), 'maximum', 2000000),
      jsonb_build_object('nom', 'E-mails de La Caserne aujourd’hui', 'valeur', (select coalesce(sum(courriels), 0) from prive.stats_jour where jour = j), 'maximum', 300),
      jsonb_build_object('nom', 'Membres actifs sur 30 jours', 'valeur', (select count(distinct user_id) from prive.activite where jour > j - 30), 'maximum', 50000))); end $$;
create or replace function public.apercu() returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_moderateur() or prive.est_verificateur()); return jsonb_strip_nulls(jsonb_build_object(
  'ouvert', (select ouvert from prive.reglages), 'presents', (select count(*) from prive.presences where vu_le > now() - interval '90 seconds'),
  'membres', (select count(*) from prive.comptes where statut = 'verifie'), 'capacite', (select capacite from prive.reglages),
  'demandes', case when prive.est_verificateur() then (select count(*) from prive.demandes) end,
  'signalements', case when prive.est_moderateur() then (select count(distinct coalesce(message_id, -id)) from prive.signalements where decision is null) end)); end $$;
create or replace function prive.chaque_minute() returns void language plpgsql security definer set search_path = '' as $$
declare n int; begin delete from prive.presences where vu_le < now() - interval '5 minutes';
  select count(*) into n from prive.presences where vu_le > now() - interval '90 seconds';
  update prive.reglages set total_public = case when n >= 5 then n end where id;
  insert into prive.frequentation values (date_trunc('hour', now()), n) on conflict (heure) do update set maximum = greatest(prive.frequentation.maximum, excluded.maximum);
  insert into prive.stats_jour (jour, pic) values (prive.jour(), n) on conflict (jour) do update set pic = greatest(prive.stats_jour.pic, excluded.pic);
  insert into prive.stats_salon (jour, salon_id, pic) select prive.jour(), salon_id, count(*) from prive.presences where vu_le > now() - interval '90 seconds' and salon_id is not null group by salon_id
    on conflict (jour, salon_id) do update set pic = greatest(prive.stats_salon.pic, excluded.pic); end $$;
create or replace function prive.purger() returns void language plpgsql security definer set search_path = '' as $$
begin
  perform prive.agreger(prive.jour() - 1), prive.agreger(prive.jour()); -- les totaux d'abord, l'effacement ensuite
  delete from prive.activite_salon where jour < prive.jour() - 1; delete from prive.activite where jour < prive.jour() - 61;
  delete from public.messages where cree_le <= prive.limite_conservation();
  delete from prive.compteurs where le < now() - interval '1 day';
  delete from prive.codes_mail where expire_le < now(); delete from prive.acces_justificatifs where expire_le < now() - interval '1 day';
  update prive.comptes set statut = 'verifie', suspendu_jusqu_a = null, motif = null where statut = 'suspendu' and suspendu_jusqu_a <= now();
  -- Un justificatif ne vit jamais plus de 7 jours, même sans décision
  insert into prive.fichiers_a_effacer (chemin) select fichier from prive.demandes where fichier is not null and cree_le < now() - interval '7 days' on conflict do nothing;
  delete from prive.demandes where fichier is not null and cree_le < now() - interval '7 days';
  delete from prive.courriels where cree_le < now() - interval '3 days';
  delete from auth.users u using prive.comptes c where c.id = u.id and c.statut = 'en_attente' and (
    (u.email_confirmed_at is null and c.cree_le < now() - interval '2 days') or c.refuse_le < now() - interval '7 days'
    or (c.cree_le < now() - interval '30 days' and not exists (select 1 from prive.demandes d where d.user_id = c.id)));
  -- Signalement classé sans suite : 30 jours. Message retiré : 6 mois. Non traité : 6 mois. Sauf préservation en cours.
  delete from prive.signalements s where (case when s.decision = 'restaure' then s.traite_le < now() - interval '30 days' when s.decision = 'retire' then s.traite_le < now() - interval '6 months' else s.cree_le < now() - interval '6 months' end)
    and not prive.est_preserve(s.cree_le, concat_ws(' ', s.auteur_ref, s.par_ref));
  delete from prive.dossiers_preuves d where d.expire_le <= now() and prive.obstacle_effacement(d.id) is null; -- les pièces partent avec leur dossier
  delete from prive.empreintes where user_id is null and not banni; -- adresse institutionnelle d'un ancien membre : plus aucune utilité
  delete from prive.registre_preuves g where not exists (select 1 from prive.signalements s where s.message_ref = g.message_ref) and not exists (select 1 from prive.dossiers_preuves d where d.message_ref = g.message_ref) and not exists (select 1 from public.messages m where m.id = g.message_ref); -- plus rien à recopier
  delete from prive.invitations where expire_le < now() - interval '30 days';
  delete from prive.frequentation where heure < now() - interval '90 days'; delete from prive.journal where le < now() - interval '1 year';
end $$;
create or replace function public.je_tape(p_salon uuid) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger_salon(p_salon); perform prive.limiter('saisie', 20, '1 minute');
  perform prive.diffuser(jsonb_build_object('qui', auth.uid()), 'saisie', 'salon:' || p_salon); end $$;
create or replace function public.battre(p_salon uuid) returns void language plpgsql security definer set search_path = '' as $$
declare avant prive.presences; begin perform prive.exiger_salon(p_salon); perform prive.limiter('battre', 30, '1 minute');
  select * into avant from prive.presences where user_id = auth.uid();
  insert into prive.presences (user_id, salon_id) values (auth.uid(), p_salon) on conflict (user_id) do update set salon_id = excluded.salon_id, vu_le = now();
  insert into prive.activite values (prive.jour(), auth.uid()) on conflict do nothing;
  insert into prive.activite_salon values (prive.jour(), p_salon, auth.uid()) on conflict do nothing;
  if avant.user_id is null or avant.salon_id is distinct from p_salon or avant.vu_le < now() - interval '90 seconds' then perform prive.diffuser('{}'::jsonb, 'presence', 'caserne'); end if; end $$;
create or replace function public.quitter() returns void language plpgsql security definer set search_path = '' as $$
begin delete from prive.presences where user_id = auth.uid(); if found then perform prive.diffuser('{}'::jsonb, 'presence', 'caserne'); end if; end $$;
do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'prive' and p.proname in ('motif_moderation','exiger_motif','texte_avis','aviser','avis_en_direct','quotas','alerter','signaler_message','chaque_minute','purger') loop execute format('revoke all on function %s from public, anon, authenticated, service_role', f); end loop;
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname in ('traiter_signalement','supprimer_message','suspendre_membre','bannir_membre','retablir_membre','je_tape','battre','quitter','apercu','statistiques','mon_compte') loop
    execute format('revoke all on function %s from public, anon, authenticated, service_role', f); execute format('grant execute on function %s to authenticated', f); end loop; end $$;
grant execute on function prive.signaler_message(bigint, text) to authenticated; -- appelée par signaler(), avec les droits du membre
drop function if exists public.mes_avis(); drop function if exists prive.alerter(); drop function if exists prive.quotas(); drop function if exists prive.affluence(); drop function if exists prive.aviser(uuid, text, text, text, timestamptz); drop function if exists prive.texte_avis(prive.avis);
drop table if exists prive.avis; drop table if exists prive.alertes; drop function if exists prive.exiger_motif(text); drop function if exists prive.motif_moderation(text);
delete from prive.courriels where genre in ('moderation','alerte'); alter table prive.courriels drop constraint if exists courriels_genre_check; alter table prive.courriels add constraint courriels_genre_check check (genre in ('acceptation','refus','complement'));
commit;
select 'Retour effectué' as controle, (to_regclass('prive.avis') is null)::text as resultat, 'true' as attendu;
