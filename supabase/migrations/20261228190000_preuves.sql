-- La Caserne : correctif n° 3, preuves et départ d'un membre. À exécuter APRÈS le correctif n° 2. N'efface rien. Peut être relancé sans risque.
-- Retour en arrière : retour_preuves.sql.
-- 1. Un signalement et l'auteur d'une décision de l'équipe restent identifiables après la suppression du compte, jusqu'à leur terme.
-- 2. Un administrateur peut préserver un signalement, avec dix messages voisins au plus, avant l'effacement normal. Jamais une conversation entière.
--    Un dossier sous préservation judiciaire ne peut être effacé ni par un administrateur, ni à l'échéance. Chaque prolongation est un réexamen motivé.
--    La date du message n'est affichée que si elle a été relevée sur le message lui-même. Sinon elle est « inconnue », jamais estimée.
-- 3. Toute conservation pour enquête a une finalité et une date de fin. Les messages ordinaires disparaissent toujours après 7 jours.
begin;
do $$ begin if to_regprocedure('prive.est_preserve(timestamptz,text)') is null then raise exception 'Exécutez d''abord correctif_confidentialite.sql. Rien n''a été modifié.'; end if;
  if to_regclass('prive.preuves') is not null and to_regclass('prive.reexamens') is null then raise exception 'Une version antérieure de ce correctif est installée. Exécutez d''abord retour_preuves.sql. Rien n''a été modifié.'; end if; end $$;

------------------------------------------------------------------ 1. Après le départ d'un membre
-- Les colonnes « _ref » gardent un identifiant technique, sans lien avec le compte : ni pseudonyme, ni adresse.
alter table prive.signalements add column if not exists auteur_ref uuid, add column if not exists par_ref uuid, add column if not exists traite_par_ref uuid,
  add column if not exists message_le timestamptz; -- date du message lui-même, relevée au signalement ; vide si elle n'a pas pu l'être
alter table prive.journal add column if not exists acteur_ref uuid;
create or replace function prive.garder_ref_signalement() returns trigger language plpgsql security definer set search_path = '' as $$
begin new.auteur_ref := coalesce(new.auteur_ref, new.auteur_id); new.par_ref := coalesce(new.par_ref, new.par); new.traite_par_ref := coalesce(new.traite_par_ref, new.traite_par);
  if new.message_le is null and new.message_id is not null then select m.cree_le into new.message_le from public.messages m where m.id = new.message_id; end if; return new; end $$;
create or replace function prive.garder_ref_journal() returns trigger language plpgsql set search_path = '' as $$ begin new.acteur_ref := coalesce(new.acteur_ref, new.acteur); return new; end $$;
create or replace trigger garder_ref before insert or update on prive.signalements for each row execute function prive.garder_ref_signalement();
create or replace trigger garder_ref before insert or update on prive.journal for each row execute function prive.garder_ref_journal();
update prive.signalements set auteur_ref = auteur_id where auteur_ref is null and auteur_id is not null; update prive.journal set acteur_ref = acteur where acteur_ref is null and acteur is not null;
update prive.signalements s set message_le = m.cree_le from public.messages m where m.id = s.message_id and s.message_le is null; -- message disparu : la date reste vide
-- Supprimer son compte n'efface plus les signalements qui visent la personne
alter table prive.signalements drop constraint if exists signalements_auteur_id_fkey;
alter table prive.signalements add constraint signalements_auteur_id_fkey foreign key (auteur_id) references public.profils on delete set null;
create or replace function prive.ancien(p uuid) returns text language sql immutable set search_path = '' as $$ select 'Ancien membre ' || left(p::text, 8) $$;
drop function if exists public.lister_signalements();
create function public.lister_signalements() returns table (id bigint, auteur_id uuid, auteur text, par text, salon text, texte text, motif text, cree_le timestamptz, message_le timestamptz)
language plpgsql stable security definer set search_path = '' as $$ begin perform prive.exiger(prive.est_moderateur());
  return query select s.id, s.auteur_id, coalesce(a.pseudo, prive.ancien(s.auteur_ref)), coalesce(b.pseudo, prive.ancien(s.par_ref)), s.salon, s.texte, s.motif, s.cree_le, s.message_le from prive.signalements s left join public.profils a on a.id = s.auteur_id left join public.profils b on b.id = s.par where s.decision is null order by s.cree_le; end $$;
create or replace function public.lister_journal() returns table (le timestamptz, acteur text, action text, cible text, detail text) language plpgsql stable security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_moderateur() or prive.est_verificateur()); return query select j.le, coalesce(a.pseudo, prive.ancien(j.acteur_ref)), j.action, c.pseudo, j.detail from prive.journal j left join public.profils a on a.id = j.acteur left join public.profils c on c.id = j.cible
  where prive.est_admin() or (j.domaine = 'moderation' and prive.est_moderateur()) or (j.domaine = 'verification' and prive.est_verificateur()) order by j.id desc limit 200; end $$;

------------------------------------------------------------------ 2. Dossiers de preuves
create table if not exists prive.dossiers_preuves (
  id bigint generated always as identity primary key,
  signalement bigint not null unique,                                  -- point de départ obligatoire : un signalement
  finalite text not null check (finalite in ('patient','operationnel','propos','securite','judiciaire')),
  motif text not null check (length(trim(motif)) between 5 and 200 and motif !~ '@'), -- référence de l'incident, sans nom ni adresse
  ouvert_par uuid not null, ouvert_le timestamptz not null default now(),
  expire_le timestamptz not null check (expire_le > ouvert_le)
);
create table if not exists prive.preuves (
  id bigint generated always as identity primary key,
  dossier bigint not null references prive.dossiers_preuves on delete cascade,
  nature text not null check (nature in ('signalé','voisin')), message bigint, salon text not null,
  auteur_ref uuid, texte text not null,
  source text not null check (source in ('original','copie du signalement')), -- le message existait-il encore au moment de préserver ?
  ecrit_le timestamptz,                                                -- date du message, seulement si elle est certaine
  signale_le timestamptz,                                              -- date du signalement, jamais présentée comme celle du message
  empreinte text not null,
  check (nature = 'signalé' or (ecrit_le is not null and source = 'original')), check ((nature = 'signalé') = (signale_le is not null)), check (source <> 'original' or ecrit_le is not null)
);
-- Préservation judiciaire : tant qu'elle est active, et trois jours après sa levée, rien n'efface le dossier
create table if not exists prive.preservations_judiciaires (
  id bigint generated always as identity primary key, dossier bigint not null references prive.dossiers_preuves on delete cascade,
  reference text not null check (length(trim(reference)) between 5 and 200 and reference !~ '@'),
  posee_par uuid not null, posee_le timestamptz not null default now(),
  levee_par uuid, levee_le timestamptz, motif_levee text, check ((levee_le is null) = (levee_par is null) and (levee_le is null) = (motif_levee is null))
);
create unique index if not exists une_preservation_active on prive.preservations_judiciaires (dossier) where levee_le is null;
-- Une prolongation = un réexamen. Une ligne par décision, jamais modifiée
create table if not exists prive.reexamens (
  id bigint generated always as identity primary key,
  dossier bigint references prive.dossiers_preuves on delete cascade, preservation bigint references prive.preservations on delete cascade, check (num_nonnulls(dossier, preservation) = 1),
  situation text not null check (situation in ('enquete','autorite','procedure','protection')), motif text not null check (length(trim(motif)) between 20 and 300 and motif !~ '@'),
  decide_par uuid, decide_le timestamptz not null default now(), ancienne_echeance timestamptz not null, nouvelle_echeance timestamptz not null, check (nouvelle_echeance > ancienne_echeance)
);
create index if not exists preuves_dossier on prive.preuves (dossier); create index if not exists reexamens_dossier on prive.reexamens (dossier); create index if not exists reexamens_preservation on prive.reexamens (preservation);
alter table prive.dossiers_preuves enable row level security; alter table prive.preuves enable row level security; alter table prive.preservations_judiciaires enable row level security; alter table prive.reexamens enable row level security;
revoke all on prive.dossiers_preuves, prive.preuves, prive.preservations_judiciaires, prive.reexamens from public, anon, authenticated, service_role;
create or replace function prive.empreinte_preuve(p prive.preuves) returns text language sql stable set search_path = '' as $$
  select prive.hacher(concat_ws('|', p.dossier, p.nature, p.message, p.salon, p.auteur_ref, p.source, coalesce(extract(epoch from p.ecrit_le)::text, 'date inconnue'), coalesce(extract(epoch from p.signale_le)::text, '-'), p.texte)) $$;
create or replace function prive.sceller_preuve() returns trigger language plpgsql set search_path = '' as $$
begin if tg_op = 'UPDATE' then raise exception 'Une preuve ne se modifie pas'; end if; new.empreinte := prive.empreinte_preuve(new); return new; end $$;
create or replace trigger sceller before insert or update on prive.preuves for each row execute function prive.sceller_preuve();

-- Ce qui interdit d'effacer un dossier. Vide : l'effacement est possible
create or replace function prive.obstacle_effacement(p_dossier bigint) returns text language sql stable security definer set search_path = '' as $$ select case
  when exists (select 1 from prive.preservations_judiciaires j where j.dossier = p_dossier and j.levee_le is null) then 'Préservation judiciaire active'
  when exists (select 1 from prive.preservations_judiciaires j where j.dossier = p_dossier and j.levee_le > now() - interval '3 days') then 'Préservation judiciaire levée depuis moins de trois jours'
  when exists (select 1 from prive.preuves x join prive.dossiers_preuves d on d.id = x.dossier left join prive.signalements s on s.id = d.signalement
    where x.dossier = p_dossier and (prive.est_preserve(x.ecrit_le, concat_ws(' ', x.auteur_ref, s.par_ref)) or prive.est_preserve(x.signale_le, concat_ws(' ', x.auteur_ref, s.par_ref)))) then 'Période préservée pour une enquête' end $$;
-- Dernier rempart, valable aussi pour l'entretien automatique et l'éditeur SQL
create or replace function prive.proteger_dossier() returns trigger language plpgsql security definer set search_path = '' as $$
declare d bigint; o text; begin d := (to_jsonb(old) ->> case tg_table_name when 'dossiers_preuves' then 'id' else 'dossier' end)::bigint;
  if tg_table_name <> 'dossiers_preuves' and not exists (select 1 from prive.dossiers_preuves where id = d) then return old; end if; -- pièces emportées avec un dossier régulièrement effacé
  if tg_table_name <> 'dossiers_preuves' then raise exception 'Une pièce ne s''efface qu''avec son dossier'; end if;
  o := prive.obstacle_effacement(d); if o is not null then raise exception '% : effacement impossible', o; end if; return old; end $$;
create or replace trigger proteger before delete on prive.dossiers_preuves for each row execute function prive.proteger_dossier();
create or replace trigger proteger before delete on prive.preuves for each row execute function prive.proteger_dossier();
create or replace trigger proteger before delete on prive.preservations_judiciaires for each row execute function prive.proteger_dossier();
create or replace function prive.proteger_reexamen() returns trigger language plpgsql security definer set search_path = '' as $$
begin if tg_op = 'UPDATE' then raise exception 'Un réexamen ne se modifie pas'; end if;
  if exists (select 1 from prive.dossiers_preuves where id = old.dossier) or exists (select 1 from prive.preservations where id = old.preservation) then raise exception 'Un réexamen ne s''efface pas'; end if; return old; end $$;
create or replace trigger proteger before update or delete on prive.reexamens for each row execute function prive.proteger_reexamen();
-- Règles communes à toute prolongation. Renvoie la nouvelle échéance
create or replace function prive.reexaminer(p_dossier bigint, p_preservation bigint, p_echeance timestamptz, p_jours int, p_situation text, p_motif text) returns timestamptz language plpgsql security definer set search_path = '' as $$
declare e timestamptz := now() + make_interval(days => p_jours); begin
  if p_jours is null or p_jours not between 1 and 90 then raise exception 'Durée invalide : 90 jours au maximum par réexamen'; end if;
  if length(trim(coalesce(p_motif, ''))) < 20 then raise exception 'Expliquez pourquoi la conservation reste nécessaire : 20 caractères au moins'; end if;
  if p_echeance > now() + interval '30 days' then raise exception 'Réexamen possible à partir du %, 30 jours avant l''échéance', to_char((p_echeance - interval '30 days') at time zone 'Europe/Paris', 'DD/MM/YYYY'); end if;
  if e <= p_echeance then raise exception 'Cette durée ne prolonge pas l''échéance actuelle'; end if;
  if exists (select 1 from prive.reexamens r where (r.dossier = p_dossier or r.preservation = p_preservation) and lower(trim(r.motif)) = lower(trim(p_motif))) then raise exception 'Ce motif a déjà servi : décrivez la situation d''aujourd''hui'; end if;
  insert into prive.reexamens (dossier, preservation, situation, motif, decide_par, ancienne_echeance, nouvelle_echeance) values (p_dossier, p_preservation, p_situation, trim(p_motif), auth.uid(), p_echeance, e); return e; end $$;

-- Tout passe par ces huit fonctions : administrateur, double authentification, motif, inscription au journal
create or replace function public.preserver_signalement(p_signalement bigint, p_finalite text, p_motif text, p_jours int default 90, p_voisins int default 0) returns bigint language plpgsql security definer set search_path = '' as $$
declare s prive.signalements; m public.messages; d bigint; begin
  perform prive.exiger(prive.est_admin()); perform prive.limiter('preserver', 20, '1 day');
  if p_jours is null or p_jours not between 1 and 180 then raise exception 'Durée invalide : 180 jours au maximum'; end if;
  if p_voisins is null or p_voisins not between 0 and 5 then raise exception 'Nombre de messages voisins invalide : 5 au maximum'; end if;
  select * into s from prive.signalements where id = p_signalement for update; perform prive.exiger(s.id is not null);
  if exists (select 1 from prive.dossiers_preuves where signalement = s.id) then raise exception 'Ce signalement est déjà préservé'; end if;
  insert into prive.dossiers_preuves (signalement, finalite, motif, ouvert_par, expire_le) values (s.id, p_finalite, p_motif, auth.uid(), now() + make_interval(days => p_jours)) returning id into d;
  select * into m from public.messages where id = s.message_id;
  -- La date du signalement ne remplace jamais celle du message
  insert into prive.preuves (dossier, nature, message, salon, auteur_ref, texte, source, ecrit_le, signale_le)
    values (d, 'signalé', s.message_id, s.salon, s.auteur_ref, s.texte, case when m.id is null then 'copie du signalement' else 'original' end, coalesce(m.cree_le, s.message_le), s.cree_le);
  if m.id is not null then insert into prive.preuves (dossier, nature, message, salon, auteur_ref, texte, source, ecrit_le)
    select d, 'voisin', v.id, s.salon, v.auteur_id, v.texte, 'original', v.cree_le from (
      (select * from public.messages where salon_id = m.salon_id and id < m.id order by id desc limit p_voisins) union all (select * from public.messages where salon_id = m.salon_id and id > m.id order by id limit p_voisins)) v order by v.id; end if;
  perform prive.noter('administration', 'preuve préservée', s.auteur_ref, 'dossier ' || d || ', ' || p_finalite || ', ' || p_jours || ' jours');
  if p_finalite = 'judiciaire' then insert into prive.preservations_judiciaires (dossier, reference, posee_par) values (d, p_motif, auth.uid()); perform prive.noter('administration', 'préservation judiciaire posée', null, 'dossier ' || d || ' : ' || p_motif); end if; return d; end $$;
drop function if exists public.lister_preuves();
create function public.lister_preuves() returns table (id bigint, finalite text, motif text, salon text, pieces bigint, ouvert_par text, ouvert_le timestamptz, expire_le timestamptz, judiciaire text, obstacle text, reexamens bigint, reexamen_des timestamptz) language plpgsql stable security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); return query select d.id, d.finalite, d.motif, (select min(x.salon) from prive.preuves x where x.dossier = d.id), (select count(*) from prive.preuves x where x.dossier = d.id),
    coalesce((select p.pseudo from public.profils p where p.id = d.ouvert_par), prive.ancien(d.ouvert_par)), d.ouvert_le, d.expire_le,
    (select j.reference from prive.preservations_judiciaires j where j.dossier = d.id and j.levee_le is null), prive.obstacle_effacement(d.id), (select count(*) from prive.reexamens r where r.dossier = d.id), d.expire_le - interval '30 days'
  from prive.dossiers_preuves d where d.expire_le > now() or prive.obstacle_effacement(d.id) is not null order by d.expire_le; end $$;
drop function if exists public.consulter_preuve(bigint, text);
create function public.consulter_preuve(p_id bigint, p_motif text) returns table (nature text, salon text, auteur text, texte text, ecrit_le timestamptz, signale_le timestamptz, source text, intacte boolean) language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); if length(trim(coalesce(p_motif, ''))) < 5 then raise exception 'Indiquez le motif de la consultation'; end if;
  -- Échéance dépassée sous préservation : gardé, mais illisible tant que le réexamen n'est pas fait
  if exists (select 1 from prive.dossiers_preuves d where d.id = p_id and d.expire_le <= now()) and prive.obstacle_effacement(p_id) is not null then raise exception 'Échéance dépassée : réexaminez d''abord ce dossier'; end if;
  perform prive.exiger(exists (select 1 from prive.dossiers_preuves d where d.id = p_id and d.expire_le > now()));
  perform prive.noter('administration', 'preuve consultée', null, 'dossier ' || p_id || ' : ' || left(p_motif, 150));
  return query select x.nature, x.salon, coalesce((select p.pseudo from public.profils p where p.id = x.auteur_ref), prive.ancien(x.auteur_ref)), x.texte, x.ecrit_le, x.signale_le, x.source, x.empreinte = prive.empreinte_preuve(x) from prive.preuves x where x.dossier = p_id order by x.message nulls first, x.id; end $$;
drop function if exists public.prolonger_preuve(bigint, int, text);
create or replace function public.prolonger_preuve(p_id bigint, p_jours int, p_situation text, p_motif text) returns timestamptz language plpgsql security definer set search_path = '' as $$
declare d prive.dossiers_preuves; e timestamptz; n bigint; begin perform prive.exiger(prive.est_admin()); select * into d from prive.dossiers_preuves where id = p_id for update;
  perform prive.exiger(d.id is not null and (d.expire_le > now() or prive.obstacle_effacement(p_id) is not null));
  e := prive.reexaminer(p_id, null, d.expire_le, p_jours, p_situation, p_motif);
  if e > d.ouvert_le + interval '1 year' and not exists (select 1 from prive.preservations_judiciaires j where j.dossier = p_id and j.levee_le is null) then raise exception 'Un an au maximum, sauf préservation judiciaire active'; end if;
  update prive.dossiers_preuves set expire_le = e where id = p_id; select count(*) into n from prive.reexamens where dossier = p_id;
  perform prive.noter('administration', 'preuve prolongée', null, 'dossier ' || p_id || ', réexamen n° ' || n || ', ' || p_situation || ', du ' || to_char(d.expire_le at time zone 'Europe/Paris', 'DD/MM/YYYY') || ' au ' || to_char(e at time zone 'Europe/Paris', 'DD/MM/YYYY') || ' : ' || trim(p_motif)); return e; end $$;
create or replace function public.lister_reexamens(p_id bigint) returns table (decide_le timestamptz, decide_par text, situation text, motif text, ancienne_echeance timestamptz, nouvelle_echeance timestamptz) language plpgsql stable security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); return query select r.decide_le, coalesce((select p.pseudo from public.profils p where p.id = r.decide_par), prive.ancien(r.decide_par)), r.situation, r.motif, r.ancienne_echeance, r.nouvelle_echeance from prive.reexamens r where r.dossier = p_id order by r.id; end $$;
create or replace function public.poser_preservation_judiciaire(p_id bigint, p_reference text) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); perform 1 from prive.dossiers_preuves where id = p_id and (expire_le > now() or prive.obstacle_effacement(p_id) is not null) for update; perform prive.exiger(found);
  if exists (select 1 from prive.preservations_judiciaires where dossier = p_id and levee_le is null) then raise exception 'Préservation judiciaire déjà active'; end if;
  if length(trim(coalesce(p_reference, ''))) < 5 then raise exception 'Indiquez la référence de la demande'; end if;
  insert into prive.preservations_judiciaires (dossier, reference, posee_par) values (p_id, trim(p_reference), auth.uid()); perform prive.noter('administration', 'préservation judiciaire posée', null, 'dossier ' || p_id || ' : ' || trim(p_reference)); end $$;
create or replace function public.lever_preservation_judiciaire(p_id bigint, p_motif text) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); if length(trim(coalesce(p_motif, ''))) < 20 then raise exception 'Expliquez la levée : 20 caractères au moins'; end if;
  perform 1 from prive.dossiers_preuves where id = p_id for update;
  update prive.preservations_judiciaires set levee_le = now(), levee_par = auth.uid(), motif_levee = trim(p_motif) where dossier = p_id and levee_le is null; perform prive.exiger(found);
  perform prive.noter('administration', 'préservation judiciaire levée', null, 'dossier ' || p_id || ' : ' || left(trim(p_motif), 300)); end $$;
create or replace function public.clore_preuve(p_id bigint, p_motif text) returns void language plpgsql security definer set search_path = '' as $$
declare o text; n bigint; begin perform prive.exiger(prive.est_admin()); if length(trim(coalesce(p_motif, ''))) < 5 then raise exception 'Indiquez le motif de la clôture'; end if;
  perform 1 from prive.dossiers_preuves where id = p_id for update; perform prive.exiger(found); o := prive.obstacle_effacement(p_id); if o is not null then raise exception '% : clôture impossible', o; end if;
  select count(*) into n from prive.preuves where dossier = p_id; delete from prive.dossiers_preuves where id = p_id;
  perform prive.noter('administration', 'preuve effacée', null, 'dossier ' || p_id || ', ' || n || ' pièces : ' || left(p_motif, 150)); end $$;

------------------------------------------------------------------ 3. Durées
-- Une préservation de traces (correctif n° 2) prend fin elle aussi : 180 jours, prolongeables avec un motif
alter table prive.preservations add column if not exists expire_le timestamptz not null default now() + interval '180 days';
create or replace function prive.est_preserve(p_quand timestamptz, p_contenu text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from prive.preservations p where p.levee_le is null and p.expire_le > now() and p_quand between p.depuis and p.jusqua and (p.compte is null or strpos(p_contenu, p.compte::text) > 0)) $$;
create or replace function prive.prolonger_preservation(p_id bigint, p_jours int, p_situation text, p_motif text) returns timestamptz language plpgsql security definer set search_path = '' as $$
declare a timestamptz; e timestamptz; begin select expire_le into a from prive.preservations where id = p_id and levee_le is null and expire_le > now() for update; if not found then raise exception 'Préservation introuvable, levée ou expirée'; end if;
  e := prive.reexaminer(null, p_id, a, p_jours, p_situation, p_motif); update prive.preservations set expire_le = e where id = p_id;
  perform prive.noter('administration', 'préservation prolongée', null, 'n° ' || p_id || ', ' || p_situation || ', jusqu''au ' || to_char(e at time zone 'Europe/Paris', 'DD/MM/YYYY') || ' : ' || trim(p_motif)); return e; end $$;
create or replace function prive.proteger_journal() returns trigger language plpgsql security definer set search_path = '' as $$
begin if prive.est_preserve(old.le, concat_ws(' ', old.acteur_ref, old.cible)) then return null; end if; return old; end $$;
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
  delete from prive.invitations where expire_le < now() - interval '30 days';
  delete from prive.frequentation where heure < now() - interval '90 days'; delete from prive.journal where le < now() - interval '1 year';
end $$;

do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'prive' and p.proname in ('garder_ref_signalement','garder_ref_journal','ancien','empreinte_preuve','sceller_preuve','prolonger_preservation','est_preserve','proteger_journal','purger','obstacle_effacement','proteger_dossier','proteger_reexamen','reexaminer') loop
    execute format('revoke all on function %s from public, anon, authenticated, service_role', f); end loop;
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname in ('preserver_signalement','lister_preuves','consulter_preuve','prolonger_preuve','clore_preuve','lister_reexamens','poser_preservation_judiciaire','lever_preservation_judiciaire','lister_signalements','lister_journal') loop
    execute format('revoke all on function %s from public, anon, authenticated, service_role', f); execute format('grant execute on function %s to authenticated', f); end loop; end $$;
commit;

-- Contrôle, en lecture seule. N'affiche aucune donnée personnelle.
select 'Signalements conservés au départ de la personne visée' as controle, count(*)::text as resultat, '1' as attendu from pg_constraint where conname = 'signalements_auteur_id_fkey' and confdeltype = 'n'
union all select 'Décisions du journal sans référence de leur auteur', count(*)::text, '0' from prive.journal where acteur is not null and acteur_ref is null
union all select 'Dossiers de preuves lisibles directement par les membres', (has_table_privilege('authenticated', 'prive.preuves', 'select') or has_table_privilege('anon', 'prive.preuves', 'select'))::text, 'false'
union all select 'Fonctions de preuves installées', count(*)::text, '8' from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname in ('preserver_signalement','lister_preuves','consulter_preuve','prolonger_preuve','clore_preuve','lister_reexamens','poser_preservation_judiciaire','lever_preservation_judiciaire')
union all select 'Protections contre l''effacement installées', count(*)::text, '4' from pg_trigger where tgname = 'proteger' and tgrelid::regclass::text in ('prive.dossiers_preuves','prive.preuves','prive.preservations_judiciaires','prive.reexamens')
union all select 'Signalements dont la date du message reste inconnue', count(*)::text, 'pour information' from prive.signalements where message_le is null
union all select 'Durée de conservation des messages ordinaires, en jours', conservation_jours::text, '7' from prive.reglages;
