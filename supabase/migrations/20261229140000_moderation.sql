-- La Caserne : correctif n° 6, modération motivée et équipe allégée. À exécuter après le correctif n° 5.
-- ORDRE : redéployez d'abord la fonction « envoyer-courriels », puis ce script, puis la page.
-- A. Chaque décision de modération est notifiée à la personne concernée, avec un motif prédéfini. Jamais l'identité, le motif choisi ni le nombre des personnes qui ont signalé.
-- B. L'équipe reçoit un e-mail pour un signalement urgent, et un seul récapitulatif par jour, seulement s'il y a quelque chose à faire.
-- C. Un modérateur suspend sept jours au plus. Au-delà : administrateur.
-- N'efface rien. Peut être relancé sans risque. Retour en arrière : retour_moderation.sql.
begin;
do $$ begin if to_regclass('prive.acceptations') is null then raise exception 'Exécutez d''abord correctif_beta.sql. Rien n''a été modifié.'; end if; end $$;

------------------------------------------------------------------ A. Motifs et avis
create or replace function prive.motif_moderation(p text) returns text language sql immutable set search_path = '' as $$ select case p
  when 'patient' then 'information permettant de reconnaître un patient ou une victime (charte, article 2)' when 'operationnel' then 'information opérationnelle (charte, article 2)'
  when 'tiers' then 'donnée personnelle sur un collègue ou un tiers (charte, article 2)' when 'propos' then 'propos irrespectueux ou injurieux (charte, article 3)'
  when 'harcelement' then 'harcèlement, menace ou propos discriminatoire (charte, article 3)' when 'spam' then 'publicité, démarchage ou messages répétés (charte, article 3)'
  when 'compte' then 'compte partagé ou informations d''inscription inexactes (charte, article 1)' when 'recidive' then 'manquements répétés malgré une première décision (charte, article 5)' end $$;
create or replace function prive.exiger_motif(p text) returns void language plpgsql set search_path = '' as $$ begin if prive.motif_moderation(p) is null then raise exception 'Choisissez un motif dans la liste'; end if; end $$;
-- Ni texte du message, ni nom : seulement de quoi comprendre et contester
create table if not exists prive.avis (
  id bigint generated always as identity primary key, membre uuid not null references prive.comptes on delete cascade,
  genre text not null check (genre in ('masque','retire','restaure','suspension','bannissement','retablissement','signalement_suivi','signalement_classe')),
  motif text check (motif is null or prive.motif_moderation(motif) is not null), salon text, date_utile timestamptz, -- date du message, ou fin de la suspension
  cree_le timestamptz not null default now(), lu_le timestamptz, courriel boolean not null default false
);
create index if not exists avis_membre on prive.avis (membre, id desc); alter table prive.avis enable row level security; revoke all on prive.avis from public, anon, authenticated, service_role;
create or replace function prive.texte_avis(a prive.avis) returns text language sql stable set search_path = '' as $$
  select case a.genre
    when 'masque' then m || ' est masqué à titre provisoire.' || q || ' Ce masquage est automatique pour ce motif. Une personne de l''équipe va l''examiner et vous connaîtrez sa décision.'
    when 'retire' then m || ' a été supprimé définitivement.' || q || ' La décision a été prise par une personne de l''équipe, à la suite d''un signalement.' || r
    when 'restaure' then 'Après examen, ' || lower(left(m, 1)) || substr(m, 2) || ' est de nouveau visible. Aucun manquement n''a été retenu.'
    when 'suspension' then 'Votre accès à La Caserne est suspendu jusqu''au ' || to_char(a.date_utile at time zone 'Europe/Paris', 'DD/MM/YYYY à HH24:MI') || '. Vous ne pouvez ni lire ni écrire d''ici là.' || q || ' La décision a été prise par une personne de l''équipe.' || r
    when 'bannissement' then 'Votre accès à La Caserne est fermé définitivement.' || q || ' La décision a été prise par une personne de l''équipe.' || r
    when 'retablissement' then 'Votre accès à La Caserne est rétabli.'
    when 'signalement_suivi' then 'Votre signalement a été examiné par une personne de l''équipe : le message a été supprimé. Merci.'
    when 'signalement_classe' then 'Votre signalement a été examiné par une personne de l''équipe : aucun manquement à la charte n''a été retenu.' end
  from (select 'Votre message' || coalesce(' du ' || to_char(a.date_utile at time zone 'Europe/Paris', 'DD/MM/YYYY à HH24:MI'), '') || coalesce(' dans « ' || a.salon || ' »', '') as m, coalesce(' Motif : ' || prive.motif_moderation(a.motif) || '.', '') as q,
    ' Pour contester, écrivez à contact@sssm.fr en citant la référence D-' || a.id || '. Vous pouvez aussi saisir la justice.' as r) x $$;
create or replace function prive.aviser(p_membre uuid, p_genre text, p_motif text default null, p_salon text default null, p_date timestamptz default null) returns void language plpgsql security definer set search_path = '' as $$
declare a prive.avis; c boolean; begin if not exists (select 1 from prive.comptes where id = p_membre) then return; end if; -- compte supprimé
  -- Par e-mail : les décisions sur l'accès, toujours ; les messages supprimés, un e-mail par jour au plus. Le reste se lit sur la page
  c := p_genre in ('suspension','bannissement','retablissement') or (p_genre = 'retire' and not exists (select 1 from prive.avis v where v.membre = p_membre and v.genre = 'retire' and v.courriel and v.cree_le > now() - interval '1 day'));
  insert into prive.avis (membre, genre, motif, salon, date_utile, courriel) values (p_membre, p_genre, p_motif, p_salon, p_date, c) returning * into a;
  if c then insert into prive.courriels (user_id, genre, motif) values (p_membre, 'moderation', prive.texte_avis(a)); end if;
  perform prive.diffuser('{}'::jsonb, 'compte', 'membre:' || p_membre); end $$;
alter table prive.courriels drop constraint if exists courriels_genre_check; alter table prive.courriels add constraint courriels_genre_check check (genre in ('acceptation','refus','complement','moderation','alerte'));
-- Ouvert aussi aux comptes suspendus ou bannis : c'est justement eux que cela concerne
create or replace function public.mes_avis() returns table (reference text, texte text, cree_le timestamptz, nouveau boolean) language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(auth.uid() is not null); return query select 'D-' || a.id, prive.texte_avis(a), a.cree_le, a.lu_le is null from prive.avis a where a.membre = auth.uid() order by a.id desc limit 30;
  update prive.avis set lu_le = now() where membre = auth.uid() and lu_le is null; end $$;
create or replace function public.mon_compte() returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', c.id, 'pseudo', p.pseudo, 'metier', p.metier,
      'statut', case when c.statut = 'suspendu' and c.suspendu_jusqu_a <= now() then 'verifie' else c.statut end,
      'moderateur', c.moderateur or c.administrateur, 'verificateur', c.verificateur or c.administrateur, 'administrateur', c.administrateur, 'habilite', c.habilite, 'motif', c.motif, 'suspendu_jusqu_a', c.suspendu_jusqu_a, 'refuse', c.refuse_le is not null,
      'presence', c.presence, 'departement', c.departement, 'departement_visible', c.departement_visible, 'ouvert', r.ouvert,
      'conservation_jours', r.conservation_jours, 'charte', prive.charte_en_vigueur(), 'charte_acceptee', prive.charte_acceptee(), 'avis', (select count(*) from prive.avis a where a.membre = c.id and a.lu_le is null), 'demande', (select jsonb_build_object('methode', d.methode, 'complement', d.complement, 'cree_le', d.cree_le) from prive.demandes d where d.user_id = c.id))
  from prive.comptes c join public.profils p on p.id = c.id cross join prive.reglages r where c.id = auth.uid() $$;
create or replace function prive.signaler_message(p_message bigint, p_motif text) returns void language plpgsql security definer set search_path = '' as $$
declare m public.messages; begin perform prive.exiger(prive.acces_conversations()); perform prive.limiter('signaler', 10, '1 hour');
  select * into m from public.messages where id = p_message and not masque; perform prive.exiger(m.id is not null and m.auteur_id <> auth.uid());
  insert into prive.signalements (message_id, auteur_id, par, salon, texte, motif) select m.id, m.auteur_id, auth.uid(), s.nom, m.texte, p_motif from public.salons s where s.id = m.salon_id on conflict do nothing;
  -- Patient identifiable ou information opérationnelle : retrait immédiat, un modérateur tranche ensuite
  if p_motif in ('patient','operationnel') then update public.messages set masque = true where id = m.id;
    perform prive.aviser(m.auteur_id, 'masque', p_motif, (select nom from public.salons where id = m.salon_id), m.cree_le); end if; end $$;
drop function if exists public.traiter_signalement(bigint, boolean);
create or replace function public.traiter_signalement(p_id bigint, p_retirer boolean, p_motif text default null) returns void language plpgsql security definer set search_path = '' as $$
declare s prive.signalements; cache boolean; q uuid; begin perform prive.exiger(prive.est_moderateur() and p_retirer is not null);
  select * into s from prive.signalements where id = p_id and decision is null for update; perform prive.exiger(s.id is not null and s.auteur_id is distinct from auth.uid());
  p_motif := coalesce(p_motif, s.motif); perform prive.exiger_motif(p_motif); select masque into cache from public.messages where id = s.message_id;
  -- La personne qui a signalé apprend la suite donnée. L'auteur du message n'apprend jamais qui a signalé
  for q in select distinct par from prive.signalements where decision is null and par is not null and (id = p_id or message_id = s.message_id) loop perform prive.aviser(q, case when p_retirer then 'signalement_suivi' else 'signalement_classe' end); end loop;
  update prive.signalements set decision = case when p_retirer then 'retire' else 'restaure' end, traite_par = auth.uid(), traite_le = now() where decision is null and (id = p_id or message_id = s.message_id);
  if p_retirer then delete from public.messages where id = s.message_id; else update public.messages set masque = false where id = s.message_id; end if;
  perform prive.noter('moderation', case when p_retirer then 'message retiré' else 'signalement classé' end, s.auteur_id, p_motif);
  if p_retirer then perform prive.aviser(s.auteur_id, 'retire', p_motif, s.salon, s.message_le);
  elsif cache then perform prive.aviser(s.auteur_id, 'restaure', null, s.salon, s.message_le); end if; end $$;
create or replace function public.supprimer_message(p_id bigint) returns void language plpgsql security definer set search_path = '' as $$
declare a uuid; begin select auteur_id into a from public.messages where id = p_id;
  perform prive.exiger((a = auth.uid() and prive.acces_conversations()) or prive.est_moderateur());
  if a is distinct from auth.uid() then raise exception 'Signalez ce message, puis traitez le signalement : la décision doit être motivée'; end if;
  delete from public.messages where id = p_id; end $$;
create or replace function public.suspendre_membre(p_user uuid, p_heures int, p_motif text) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_moderateur() and prive.sanctionnable(p_user) and p_heures between 1 and 8760); perform prive.exiger_motif(p_motif);
  if p_heures > 168 and not prive.est_admin() then raise exception 'Sept jours au maximum. Au-delà, un administrateur décide'; end if;
  update prive.comptes set statut = 'suspendu', suspendu_jusqu_a = now() + make_interval(hours => p_heures), motif = prive.motif_moderation(p_motif) where id = p_user;
  delete from prive.presences where user_id = p_user; perform prive.noter('moderation', 'membre suspendu', p_user, p_heures || ' h, ' || p_motif); perform prive.aviser(p_user, 'suspension', p_motif, null, now() + make_interval(hours => p_heures));
  perform prive.diffuser('{}'::jsonb, 'compte', 'membre:' || p_user); perform prive.diffuser('{}'::jsonb, 'presence', 'caserne'); end $$;
create or replace function public.retablir_membre(p_user uuid) returns void language plpgsql security definer set search_path = '' as $$
declare s text; begin select statut into s from prive.comptes where id = p_user;
  perform prive.exiger((s = 'suspendu' and prive.est_moderateur() and prive.sanctionnable(p_user)) or (s = 'banni' and prive.est_admin()));
  -- Un compte banni avant toute vérification repasse par la vérification
  update prive.comptes set statut = case when verifie_le is null then 'en_attente' else 'verifie' end, suspendu_jusqu_a = null, motif = null where id = p_user;
  update prive.empreintes set banni = false where user_id = p_user; perform prive.noter('moderation', 'membre rétabli', p_user); perform prive.aviser(p_user, 'retablissement'); end $$;
create or replace function public.bannir_membre(p_user uuid, p_motif text) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin() and p_user <> auth.uid() and exists (select 1 from prive.comptes where id = p_user and not administrateur)); perform prive.exiger_motif(p_motif);
  insert into prive.fichiers_a_effacer (chemin) select fichier from prive.demandes where user_id = p_user and fichier is not null on conflict do nothing;
  delete from prive.demandes where user_id = p_user;
  update prive.comptes set statut = 'banni', moderateur = false, verificateur = false, habilite = false, suspendu_jusqu_a = null, motif = prive.motif_moderation(p_motif) where id = p_user;
  update prive.empreintes set banni = true where user_id = p_user; update prive.invitations set revoquee = true where cree_par = p_user and utilise_le is null;
  delete from prive.presences where user_id = p_user;
  begin delete from auth.sessions where user_id = p_user; exception when insufficient_privilege then null; end; -- la lecture est déjà coupée par la RLS
  perform prive.noter('moderation', 'membre banni', p_user, p_motif); perform prive.aviser(p_user, 'bannissement', p_motif);
  perform prive.diffuser('{}'::jsonb, 'compte', 'membre:' || p_user); perform prive.diffuser('{}'::jsonb, 'presence', 'caserne'); end $$;

------------------------------------------------------------------ B. Équipe : alertes ciblées
create table if not exists prive.alertes (cle text primary key, le timestamptz not null); alter table prive.alertes enable row level security; revoke all on prive.alertes from public, anon, authenticated, service_role;
create or replace function prive.quotas() returns jsonb language sql stable security definer set search_path = '' as $$ select jsonb_build_array(
      jsonb_build_object('nom', 'Base de données (Mo)', 'valeur', round(pg_database_size(current_database()) / 1048576.0), 'maximum', 500),
      jsonb_build_object('nom', 'Fichiers (Mo)', 'valeur', (select round(coalesce(sum((metadata ->> 'size')::bigint), 0) / 1048576.0) from storage.objects), 'maximum', 1024),
      jsonb_build_object('nom', 'Connexions simultanées, pic sur 30 jours', 'valeur', (select coalesce(max(pic), 0) from prive.stats_jour where jour > prive.jour() - 30), 'maximum', 200),
      jsonb_build_object('nom', 'Messages temps réel ce mois, estimation', 'valeur', (select coalesce(sum(temps_reel), 0) from prive.stats_jour where jour >= date_trunc('month', prive.jour())), 'maximum', 2000000),
      jsonb_build_object('nom', 'E-mails de La Caserne aujourd’hui', 'valeur', (select coalesce(sum(courriels), 0) from prive.stats_jour where jour = prive.jour()), 'maximum', 300),
      jsonb_build_object('nom', 'Membres actifs sur 30 jours', 'valeur', (select count(distinct user_id) from prive.activite where jour > prive.jour() - 30), 'maximum', 50000)) $$;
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
    'quotas', prive.quotas()); end $$;
create or replace function public.apercu() returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_moderateur() or prive.est_verificateur()); return jsonb_strip_nulls(jsonb_build_object(
  'ouvert', (select ouvert from prive.reglages), 'presents', (select count(*) from prive.presences where vu_le > now() - interval '90 seconds'),
  'membres', (select count(*) from prive.comptes where statut = 'verifie'), 'capacite', (select capacite from prive.reglages),
  'demandes', case when prive.est_verificateur() then (select count(*) from prive.demandes) end,
  'signalements', case when prive.est_moderateur() then (select count(distinct coalesce(message_id, -id)) from prive.signalements where decision is null) end,
  'preuves', case when prive.est_admin() then (select count(*) from prive.dossiers_preuves d where d.expire_le < now() + interval '15 days') end)); end $$;
create or replace function prive.alerter() returns void language plpgsql security definer set search_path = '' as $$
declare n int; dem int; sig int; pre int; att int; q text; h timestamp := now() at time zone 'Europe/Paris'; begin
  -- Urgent : patient identifiable ou information opérationnelle. Un e-mail par heure au plus, à ceux qui peuvent agir
  select count(distinct coalesce(message_id, -id)) into n from prive.signalements where decision is null and motif in ('patient','operationnel') and cree_le > coalesce((select le from prive.alertes where cle = 'urgent'), '-infinity');
  if n > 0 and not exists (select 1 from prive.alertes where cle = 'urgent' and le > now() - interval '1 hour') then
    insert into prive.courriels (user_id, genre, motif) select id, 'alerte', n || case when n > 1 then ' messages signalés comme sensibles attendent' else ' message signalé comme sensible attend' end || ' une décision. Ils sont déjà masqués : aucune urgence à la minute.' from prive.comptes where statut = 'verifie' and (moderateur or administrateur);
    insert into prive.alertes values ('urgent', now()) on conflict (cle) do update set le = now(); end if;
  -- Récapitulatif, une fois par jour après 8 h, et seulement s'il y a quelque chose à faire
  if h::time < '08:00' or exists (select 1 from prive.alertes where cle = 'quotidien' and (le at time zone 'Europe/Paris')::date = h::date) then return; end if;
  insert into prive.alertes values ('quotidien', now()) on conflict (cle) do update set le = now();
  select count(*) into dem from prive.demandes where complement is null; select count(distinct coalesce(message_id, -id)) into sig from prive.signalements where decision is null;
  select count(*) into pre from prive.dossiers_preuves where expire_le < now() + interval '15 days'; select count(*) into att from prive.courriels where essais >= 5;
  select string_agg((x ->> 'nom') || ' : ' || round(100 * (x ->> 'valeur')::numeric / (x ->> 'maximum')::numeric) || ' %', ', ') into q from jsonb_array_elements(prive.quotas()) x where (x ->> 'valeur')::numeric >= .8 * (x ->> 'maximum')::numeric;
  insert into prive.courriels (user_id, genre, motif) select id, 'alerte', t from (select c.id, concat_ws(E'\n',
      case when dem > 0 and (c.verificateur or c.administrateur) then '- Demandes d''inscription à examiner : ' || dem end, case when sig > 0 and (c.moderateur or c.administrateur) then '- Signalements à traiter : ' || sig end,
      case when pre > 0 and c.administrateur then '- Dossiers de preuves arrivant à échéance sous 15 jours : ' || pre end, case when att > 0 and c.administrateur then '- E-mails que Brevo refuse d''envoyer : ' || att end,
      case when q is not null and c.administrateur then '- Limites de l''offre à surveiller : ' || q end) as t from prive.comptes c where c.statut = 'verifie' and (c.moderateur or c.verificateur or c.administrateur)) y where t <> ''; end $$;
create or replace function prive.chaque_minute() returns void language plpgsql security definer set search_path = '' as $$
declare n int; begin delete from prive.presences where vu_le < now() - interval '5 minutes';
  select count(*) into n from prive.presences where vu_le > now() - interval '90 seconds';
  update prive.reglages set total_public = case when n >= 5 then n end where id;
  insert into prive.frequentation values (date_trunc('hour', now()), n) on conflict (heure) do update set maximum = greatest(prive.frequentation.maximum, excluded.maximum);
  insert into prive.stats_jour (jour, pic) values (prive.jour(), n) on conflict (jour) do update set pic = greatest(prive.stats_jour.pic, excluded.pic);
  insert into prive.stats_salon (jour, salon_id, pic) select prive.jour(), salon_id, count(*) from prive.presences where vu_le > now() - interval '90 seconds' and salon_id is not null group by salon_id
    on conflict (jour, salon_id) do update set pic = greatest(prive.stats_salon.pic, excluded.pic); 
  begin perform prive.alerter(); exception when others then raise warning 'Alertes : %', sqlerrm; end; end $$;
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
  delete from prive.avis where cree_le < now() - interval '6 months';
  delete from prive.registre_preuves g where not exists (select 1 from prive.signalements s where s.message_ref = g.message_ref) and not exists (select 1 from prive.dossiers_preuves d where d.message_ref = g.message_ref) and not exists (select 1 from public.messages m where m.id = g.message_ref); -- plus rien à recopier
  delete from prive.invitations where expire_le < now() - interval '30 days';
  delete from prive.frequentation where heure < now() - interval '90 days'; delete from prive.journal where le < now() - interval '1 year';
end $$;

------------------------------------------------------------------ C. Coût du temps réel
-- Chaque annonce est facturée autant de fois qu'il y a de présents. Au-delà de 50, les entrées, sorties et « écrit… » ne sont plus annoncées : la page relit les présences chaque minute.
-- Les messages, les retraits, les changements de statut et les coupures d'accès restent immédiats.
create or replace function prive.affluence() returns boolean language sql stable security definer set search_path = '' as $$ select count(*) > 50 from prive.presences where vu_le > now() - interval '90 seconds' $$;
create or replace function public.battre(p_salon uuid) returns void language plpgsql security definer set search_path = '' as $$
declare avant prive.presences; begin perform prive.exiger_salon(p_salon); perform prive.limiter('battre', 30, '1 minute');
  select * into avant from prive.presences where user_id = auth.uid();
  insert into prive.presences (user_id, salon_id) values (auth.uid(), p_salon) on conflict (user_id) do update set salon_id = excluded.salon_id, vu_le = now();
  insert into prive.activite values (prive.jour(), auth.uid()) on conflict do nothing;
  insert into prive.activite_salon values (prive.jour(), p_salon, auth.uid()) on conflict do nothing;
  if avant.user_id is null or avant.salon_id is distinct from p_salon or avant.vu_le < now() - interval '90 seconds' then if not prive.affluence() then perform prive.diffuser('{}'::jsonb, 'presence', 'caserne'); end if; end if; end $$;
create or replace function public.quitter() returns void language plpgsql security definer set search_path = '' as $$
begin delete from prive.presences where user_id = auth.uid(); if found and not prive.affluence() then perform prive.diffuser('{}'::jsonb, 'presence', 'caserne'); end if; end $$;
create or replace function public.je_tape(p_salon uuid) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger_salon(p_salon); if prive.affluence() then return; end if; -- au-delà, « écrit… » coûterait plus que les messages
  perform prive.limiter('saisie', 20, '1 minute');
  perform prive.diffuser(jsonb_build_object('qui', auth.uid()), 'saisie', 'salon:' || p_salon); end $$;

do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'prive' and p.proname in ('motif_moderation','exiger_motif','texte_avis','aviser','avis_en_direct','quotas','alerter','affluence','signaler_message','chaque_minute','purger') loop execute format('revoke all on function %s from public, anon, authenticated, service_role', f); end loop;
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname in ('traiter_signalement','supprimer_message','suspendre_membre','bannir_membre','retablir_membre','je_tape','battre','quitter','apercu','statistiques','mon_compte','mes_avis') loop
    execute format('revoke all on function %s from public, anon, authenticated, service_role', f); execute format('grant execute on function %s to authenticated', f); end loop; end $$;
grant execute on function prive.signaler_message(bigint, text) to authenticated; -- appelée par signaler(), avec les droits du membre
-- Les textes changent (notifications, avis de modération) : version 2, à accepter de nouveau
insert into prive.chartes (version, empreinte) values (2, '631e686fc681a5f36634e22d42b4f61c84065a4c4eae62de20dfb560e651803c') on conflict (version) do nothing;
commit;

-- Contrôle, en lecture seule
select 'Version de la charte en vigueur' as controle, prive.charte_en_vigueur()::text as resultat, '2' as attendu
union all select 'Motifs prédéfinis' as controle, count(prive.motif_moderation(m))::text as resultat, '8' as attendu from unnest(array['patient','operationnel','tiers','propos','harcelement','spam','compte','recidive']) m
union all select 'Avis fermés à la lecture directe', (not has_table_privilege('authenticated', 'prive.avis', 'select'))::text, 'true'
union all select 'Avis fermés aux visiteurs', (not has_function_privilege('anon', 'public.mes_avis()', 'execute'))::text, 'true'
union all select 'Une seule version de traiter_signalement', count(*)::text, '1' from pg_proc where proname = 'traiter_signalement';
