-- La Caserne : correctif n° 3, preuves et départ d'un membre. À exécuter APRÈS le correctif n° 2. N'efface rien. Peut être relancé sans risque.
-- Retour en arrière : retour_preuves.sql.
-- 1. Un signalement et l'auteur d'une décision de l'équipe restent identifiables après la suppression du compte, jusqu'à leur terme.
-- 2. Un administrateur peut préserver un signalement, avec dix messages voisins au plus, avant l'effacement normal. Jamais une conversation entière.
-- 3. Toute conservation pour enquête a une finalité et une date de fin. Les messages ordinaires disparaissent toujours après 7 jours.
begin;
do $$ begin if to_regprocedure('prive.est_preserve(timestamptz,text)') is null then raise exception 'Exécutez d''abord correctif_confidentialite.sql. Rien n''a été modifié.'; end if; end $$;

------------------------------------------------------------------ 1. Après le départ d'un membre
-- Les colonnes « _ref » gardent un identifiant technique, sans lien avec le compte : ni pseudonyme, ni adresse.
alter table prive.signalements add column if not exists auteur_ref uuid, add column if not exists par_ref uuid, add column if not exists traite_par_ref uuid;
alter table prive.journal add column if not exists acteur_ref uuid;
create or replace function prive.garder_ref_signalement() returns trigger language plpgsql set search_path = '' as $$
begin new.auteur_ref := coalesce(new.auteur_ref, new.auteur_id); new.par_ref := coalesce(new.par_ref, new.par); new.traite_par_ref := coalesce(new.traite_par_ref, new.traite_par); return new; end $$;
create or replace function prive.garder_ref_journal() returns trigger language plpgsql set search_path = '' as $$ begin new.acteur_ref := coalesce(new.acteur_ref, new.acteur); return new; end $$;
create or replace trigger garder_ref before insert or update on prive.signalements for each row execute function prive.garder_ref_signalement();
create or replace trigger garder_ref before insert or update on prive.journal for each row execute function prive.garder_ref_journal();
update prive.signalements set auteur_ref = auteur_id where auteur_ref is null and auteur_id is not null; update prive.journal set acteur_ref = acteur where acteur_ref is null and acteur is not null;
-- Supprimer son compte n'efface plus les signalements qui visent la personne
alter table prive.signalements drop constraint if exists signalements_auteur_id_fkey;
alter table prive.signalements add constraint signalements_auteur_id_fkey foreign key (auteur_id) references public.profils on delete set null;
create or replace function prive.ancien(p uuid) returns text language sql immutable set search_path = '' as $$ select 'Ancien membre ' || left(p::text, 8) $$;
create or replace function public.lister_signalements() returns table (id bigint, auteur_id uuid, auteur text, par text, salon text, texte text, motif text, cree_le timestamptz)
language plpgsql stable security definer set search_path = '' as $$ begin perform prive.exiger(prive.est_moderateur());
  return query select s.id, s.auteur_id, coalesce(a.pseudo, prive.ancien(s.auteur_ref)), coalesce(b.pseudo, prive.ancien(s.par_ref)), s.salon, s.texte, s.motif, s.cree_le from prive.signalements s left join public.profils a on a.id = s.auteur_id left join public.profils b on b.id = s.par where s.decision is null order by s.cree_le; end $$;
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
  auteur_ref uuid, texte text not null, ecrit_le timestamptz not null, empreinte text not null
);
create index if not exists preuves_dossier on prive.preuves (dossier);
alter table prive.dossiers_preuves enable row level security; alter table prive.preuves enable row level security;
revoke all on prive.dossiers_preuves, prive.preuves from public, anon, authenticated, service_role;
create or replace function prive.empreinte_preuve(p prive.preuves) returns text language sql stable set search_path = '' as $$
  select prive.hacher(concat_ws('|', p.dossier, p.nature, p.message, p.salon, p.auteur_ref, extract(epoch from p.ecrit_le), p.texte)) $$;
create or replace function prive.sceller_preuve() returns trigger language plpgsql set search_path = '' as $$
begin if tg_op = 'UPDATE' then raise exception 'Une preuve ne se modifie pas'; end if; new.empreinte := prive.empreinte_preuve(new); return new; end $$;
create or replace trigger sceller before insert or update on prive.preuves for each row execute function prive.sceller_preuve();

-- Tout passe par ces cinq fonctions : administrateur, double authentification, motif, inscription au journal
create or replace function public.preserver_signalement(p_signalement bigint, p_finalite text, p_motif text, p_jours int default 90, p_voisins int default 0) returns bigint language plpgsql security definer set search_path = '' as $$
declare s prive.signalements; m public.messages; d bigint; begin
  perform prive.exiger(prive.est_admin()); perform prive.limiter('preserver', 20, '1 day');
  if p_jours is null or p_jours not between 1 and 180 then raise exception 'Durée invalide : 180 jours au maximum'; end if;
  if p_voisins is null or p_voisins not between 0 and 5 then raise exception 'Nombre de messages voisins invalide : 5 au maximum'; end if;
  select * into s from prive.signalements where id = p_signalement for update; perform prive.exiger(s.id is not null);
  if exists (select 1 from prive.dossiers_preuves where signalement = s.id) then raise exception 'Ce signalement est déjà préservé'; end if;
  insert into prive.dossiers_preuves (signalement, finalite, motif, ouvert_par, expire_le) values (s.id, p_finalite, p_motif, auth.uid(), now() + make_interval(days => p_jours)) returning id into d;
  select * into m from public.messages where id = s.message_id;
  insert into prive.preuves (dossier, nature, message, salon, auteur_ref, texte, ecrit_le) values (d, 'signalé', s.message_id, s.salon, s.auteur_ref, s.texte, coalesce(m.cree_le, s.cree_le));
  if m.id is not null then insert into prive.preuves (dossier, nature, message, salon, auteur_ref, texte, ecrit_le)
    select d, 'voisin', v.id, s.salon, v.auteur_id, v.texte, v.cree_le from (
      (select * from public.messages where salon_id = m.salon_id and id < m.id order by id desc limit p_voisins) union all (select * from public.messages where salon_id = m.salon_id and id > m.id order by id limit p_voisins)) v order by v.id; end if;
  perform prive.noter('administration', 'preuve préservée', s.auteur_ref, 'dossier ' || d || ', ' || p_finalite || ', ' || p_jours || ' jours'); return d; end $$;
create or replace function public.lister_preuves() returns table (id bigint, finalite text, motif text, salon text, pieces bigint, ouvert_par text, ouvert_le timestamptz, expire_le timestamptz) language plpgsql stable security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); return query select d.id, d.finalite, d.motif, (select min(x.salon) from prive.preuves x where x.dossier = d.id), (select count(*) from prive.preuves x where x.dossier = d.id),
    coalesce((select p.pseudo from public.profils p where p.id = d.ouvert_par), prive.ancien(d.ouvert_par)), d.ouvert_le, d.expire_le from prive.dossiers_preuves d where d.expire_le > now() order by d.expire_le; end $$;
create or replace function public.consulter_preuve(p_id bigint, p_motif text) returns table (nature text, salon text, auteur text, texte text, ecrit_le timestamptz, intacte boolean) language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); if length(trim(coalesce(p_motif, ''))) < 5 then raise exception 'Indiquez le motif de la consultation'; end if;
  perform prive.exiger(exists (select 1 from prive.dossiers_preuves d where d.id = p_id and d.expire_le > now()));
  perform prive.noter('administration', 'preuve consultée', null, 'dossier ' || p_id || ' : ' || left(p_motif, 150));
  return query select x.nature, x.salon, coalesce((select p.pseudo from public.profils p where p.id = x.auteur_ref), prive.ancien(x.auteur_ref)), x.texte, x.ecrit_le, x.empreinte = prive.empreinte_preuve(x) from prive.preuves x where x.dossier = p_id order by x.message nulls first, x.id; end $$;
create or replace function public.prolonger_preuve(p_id bigint, p_jours int, p_motif text) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); if p_jours is null or p_jours not between 1 and 180 then raise exception 'Durée invalide : 180 jours au maximum'; end if;
  if length(trim(coalesce(p_motif, ''))) < 5 then raise exception 'Indiquez le motif de la prolongation'; end if;
  update prive.dossiers_preuves set expire_le = greatest(expire_le, now() + make_interval(days => p_jours)) where id = p_id and expire_le > now(); perform prive.exiger(found);
  perform prive.noter('administration', 'preuve prolongée', null, 'dossier ' || p_id || ', ' || p_jours || ' jours : ' || left(p_motif, 150)); end $$;
create or replace function public.clore_preuve(p_id bigint, p_motif text) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); if length(trim(coalesce(p_motif, ''))) < 5 then raise exception 'Indiquez le motif de la clôture'; end if;
  delete from prive.dossiers_preuves where id = p_id; perform prive.exiger(found);
  perform prive.noter('administration', 'preuve effacée', null, 'dossier ' || p_id || ' : ' || left(p_motif, 150)); end $$;

------------------------------------------------------------------ 3. Durées
-- Une préservation de traces (correctif n° 2) prend fin elle aussi : 180 jours, prolongeables avec un motif
alter table prive.preservations add column if not exists expire_le timestamptz not null default now() + interval '180 days';
create or replace function prive.est_preserve(p_quand timestamptz, p_contenu text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from prive.preservations p where p.levee_le is null and p.expire_le > now() and p_quand between p.depuis and p.jusqua and (p.compte is null or strpos(p_contenu, p.compte::text) > 0)) $$;
create or replace function prive.prolonger_preservation(p_id bigint, p_jours int, p_motif text) returns void language plpgsql security definer set search_path = '' as $$
begin if p_jours is null or p_jours not between 1 and 180 or length(trim(coalesce(p_motif, ''))) < 5 then raise exception 'Durée (180 jours au maximum) et motif obligatoires'; end if;
  update prive.preservations set expire_le = greatest(expire_le, now() + make_interval(days => p_jours)) where id = p_id and levee_le is null and expire_le > now(); if not found then raise exception 'Préservation introuvable, levée ou expirée'; end if;
  perform prive.noter('administration', 'préservation prolongée', null, 'n° ' || p_id || ', ' || p_jours || ' jours : ' || left(p_motif, 150)); end $$;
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
  delete from prive.dossiers_preuves where expire_le <= now(); -- les pièces partent avec leur dossier
  delete from prive.invitations where expire_le < now() - interval '30 days';
  delete from prive.frequentation where heure < now() - interval '90 days'; delete from prive.journal where le < now() - interval '1 year';
end $$;

do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'prive' and p.proname in ('garder_ref_signalement','garder_ref_journal','ancien','empreinte_preuve','sceller_preuve','prolonger_preservation','est_preserve','proteger_journal','purger') loop
    execute format('revoke all on function %s from public, anon, authenticated, service_role', f); end loop;
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname in ('preserver_signalement','lister_preuves','consulter_preuve','prolonger_preuve','clore_preuve','lister_signalements','lister_journal') loop
    execute format('revoke all on function %s from public, anon, authenticated, service_role', f); execute format('grant execute on function %s to authenticated', f); end loop; end $$;
commit;

-- Contrôle, en lecture seule. N'affiche aucune donnée personnelle.
select 'Signalements conservés au départ de la personne visée' as controle, count(*)::text as resultat, '1' as attendu from pg_constraint where conname = 'signalements_auteur_id_fkey' and confdeltype = 'n'
union all select 'Décisions du journal sans référence de leur auteur', count(*)::text, '0' from prive.journal where acteur is not null and acteur_ref is null
union all select 'Dossiers de preuves lisibles directement par les membres', (has_table_privilege('authenticated', 'prive.preuves', 'select') or has_table_privilege('anon', 'prive.preuves', 'select'))::text, 'false'
union all select 'Fonctions de preuves installées', count(*)::text, '5' from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname in ('preserver_signalement','lister_preuves','consulter_preuve','prolonger_preuve','clore_preuve')
union all select 'Durée de conservation des messages ordinaires, en jours', conservation_jours::text, '7' from prive.reglages;
