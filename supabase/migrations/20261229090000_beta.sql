-- La Caserne : correctif n° 5, préparation de la bêta. À exécuter après les correctifs n° 2, 3 et 4.
-- A. Preuves : la durée maximale suit le MESSAGE, plus le dossier. Clore puis recréer, ou passer par un autre signalement du même message, ne la remet pas à zéro.
-- B. Charte : la version acceptée est enregistrée pour chaque compte. Sans la version en vigueur, pas d'accès aux salons.
-- N'efface rien. Peut être relancé sans risque. Retour en arrière : retour_beta.sql.
-- EFFET IMMÉDIAT : tous les comptes existants devront accepter la charte à leur prochaine visite. Déployez la nouvelle page aussitôt après.
begin;
do $$ begin if to_regclass('prive.reexamens') is null then raise exception 'Exécutez d''abord correctif_preuves.sql. Rien n''a été modifié.'; end if; end $$;

------------------------------------------------------------------ A. Preuves
-- Registre sans contenu ni identité : un numéro de message et une date
create table if not exists prive.registre_preuves (message_ref bigint primary key, depuis timestamptz not null default now(), ouvertures int not null default 1);
alter table prive.registre_preuves enable row level security; revoke all on prive.registre_preuves from public, anon, authenticated, service_role;
-- Le numéro du message survit à son effacement. Négatif : message disparu avant ce correctif, les copies identiques partagent le même numéro
alter table prive.signalements add column if not exists message_ref bigint;
create or replace function prive.garder_ref_signalement() returns trigger language plpgsql security definer set search_path = '' as $$
begin new.auteur_ref := coalesce(new.auteur_ref, new.auteur_id); new.par_ref := coalesce(new.par_ref, new.par); new.traite_par_ref := coalesce(new.traite_par_ref, new.traite_par);
  new.message_ref := coalesce(new.message_ref, new.message_id, -new.id);
  if new.message_le is null and new.message_id is not null then select m.cree_le into new.message_le from public.messages m where m.id = new.message_id; end if; return new; end $$;
update prive.signalements s set message_ref = coalesce(s.message_id, x.ref) from (select id, coalesce(max(message_id) over w, -min(id) over w) as ref from prive.signalements window w as (partition by auteur_ref, salon, message_le, texte)) x where x.id = s.id and s.message_ref is null;
alter table prive.signalements alter column message_ref set not null;
alter table prive.dossiers_preuves add column if not exists message_ref bigint, add column if not exists conserve_depuis timestamptz;
update prive.dossiers_preuves d set message_ref = coalesce(d.message_ref, (select s.message_ref from prive.signalements s where s.id = d.signalement), (select max(p.message) from prive.preuves p where p.dossier = d.id and p.nature = 'signalé'), -d.signalement), conserve_depuis = coalesce(d.conserve_depuis, d.ouvert_le) where d.message_ref is null or d.conserve_depuis is null;
alter table prive.dossiers_preuves alter column message_ref set not null, alter column conserve_depuis set not null, alter column conserve_depuis set default now();
insert into prive.registre_preuves (message_ref, depuis) select message_ref, min(conserve_depuis) from prive.dossiers_preuves group by 1 on conflict do nothing;
-- Limite : un dossier clos AVANT ce correctif n'a laissé aucune date exploitable. Pour son message, la durée part de la prochaine préservation.
create index if not exists dossiers_message on prive.dossiers_preuves (message_ref); create index if not exists signalements_message on prive.signalements (message_ref);
create or replace function public.preserver_signalement(p_signalement bigint, p_finalite text, p_motif text, p_jours int default 90, p_voisins int default 0) returns bigint language plpgsql security definer set search_path = '' as $$
declare s prive.signalements; m public.messages; d bigint; depuis timestamptz; deja boolean; begin
  perform prive.exiger(prive.est_admin()); perform prive.limiter('preserver', 20, '1 day');
  if p_jours is null or p_jours not between 1 and 180 then raise exception 'Durée invalide : 180 jours au maximum'; end if;
  if p_voisins is null or p_voisins not between 0 and 5 then raise exception 'Nombre de messages voisins invalide : 5 au maximum'; end if;
  select * into s from prive.signalements where id = p_signalement for update; perform prive.exiger(s.id is not null);
  -- Le registre verrouille le message : deux signalements du même message ne donnent jamais deux dossiers
  insert into prive.registre_preuves as g (message_ref) values (s.message_ref) on conflict (message_ref) do update set ouvertures = g.ouvertures + 1 returning g.depuis, g.ouvertures > 1 into depuis, deja;
  if exists (select 1 from prive.dossiers_preuves x where x.message_ref = s.message_ref) then raise exception 'Ce message est déjà préservé dans un autre dossier'; end if;
  -- Clore puis rouvrir ne remet pas la durée à zéro : elle court depuis la toute première préservation
  if deja and p_finalite <> 'judiciaire' and now() + make_interval(days => p_jours) > depuis + interval '180 days' then
    if depuis + interval '180 days' < now() + interval '1 day' then raise exception 'Durée maximale atteinte pour ce message, préservé depuis le %. Seule la demande d''une autorité permet de le préserver à nouveau', to_char(depuis at time zone 'Europe/Paris', 'DD/MM/YYYY'); end if;
    raise exception 'Ce message a déjà été préservé à partir du %. Durée possible aujourd''hui : % jours au plus', to_char(depuis at time zone 'Europe/Paris', 'DD/MM/YYYY'), floor(extract(epoch from depuis + interval '180 days' - now()) / 86400); end if;
  insert into prive.dossiers_preuves (signalement, message_ref, conserve_depuis, finalite, motif, ouvert_par, expire_le) values (s.id, s.message_ref, depuis, p_finalite, p_motif, auth.uid(), now() + make_interval(days => p_jours)) returning id into d;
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
create or replace function public.lister_preuves() returns table (id bigint, finalite text, motif text, salon text, pieces bigint, ouvert_par text, ouvert_le timestamptz, expire_le timestamptz, judiciaire text, obstacle text, reexamens bigint, reexamen_des timestamptz, conserve_depuis timestamptz) language plpgsql stable security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); return query select d.id, d.finalite, d.motif, (select min(x.salon) from prive.preuves x where x.dossier = d.id), (select count(*) from prive.preuves x where x.dossier = d.id),
    coalesce((select p.pseudo from public.profils p where p.id = d.ouvert_par), prive.ancien(d.ouvert_par)), d.ouvert_le, d.expire_le,
    (select j.reference from prive.preservations_judiciaires j where j.dossier = d.id and j.levee_le is null), prive.obstacle_effacement(d.id), (select count(*) from prive.reexamens r where r.dossier = d.id), d.expire_le - interval '30 days', d.conserve_depuis
  from prive.dossiers_preuves d where d.expire_le > now() or prive.obstacle_effacement(d.id) is not null order by d.expire_le; end $$;
create or replace function public.prolonger_preuve(p_id bigint, p_jours int, p_situation text, p_motif text) returns timestamptz language plpgsql security definer set search_path = '' as $$
declare d prive.dossiers_preuves; e timestamptz; n bigint; begin perform prive.exiger(prive.est_admin()); select * into d from prive.dossiers_preuves where id = p_id for update;
  perform prive.exiger(d.id is not null and (d.expire_le > now() or prive.obstacle_effacement(p_id) is not null));
  e := prive.reexaminer(p_id, null, d.expire_le, p_jours, p_situation, p_motif);
  if e > d.conserve_depuis + interval '1 year' and not exists (select 1 from prive.preservations_judiciaires j where j.dossier = p_id and j.levee_le is null) then raise exception 'Un an au maximum, sauf préservation judiciaire active'; end if;
  update prive.dossiers_preuves set expire_le = e where id = p_id; select count(*) into n from prive.reexamens where dossier = p_id;
  perform prive.noter('administration', 'preuve prolongée', null, 'dossier ' || p_id || ', réexamen n° ' || n || ', ' || p_situation || ', du ' || to_char(d.expire_le at time zone 'Europe/Paris', 'DD/MM/YYYY') || ' au ' || to_char(e at time zone 'Europe/Paris', 'DD/MM/YYYY') || ' : ' || trim(p_motif)); return e; end $$;
create or replace function public.lever_preservation_judiciaire(p_id bigint, p_motif text) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); if length(trim(coalesce(p_motif, ''))) < 20 then raise exception 'Expliquez la levée : 20 caractères au moins'; end if;
  perform 1 from prive.dossiers_preuves where id = p_id for update;
  update prive.preservations_judiciaires set levee_le = now(), levee_par = auth.uid(), motif_levee = trim(p_motif) where dossier = p_id and levee_le is null; perform prive.exiger(found);
  -- Sans préservation judiciaire, la limite d'un an s'applique de nouveau
  update prive.dossiers_preuves set expire_le = greatest(conserve_depuis + interval '1 year', now() + interval '3 days') where id = p_id and expire_le > greatest(conserve_depuis + interval '1 year', now() + interval '3 days');
  perform prive.noter('administration', 'préservation judiciaire levée', null, 'dossier ' || p_id || ' : ' || left(trim(p_motif), 300)); end $$;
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

------------------------------------------------------------------ B. Charte
create table if not exists prive.chartes (version int primary key check (version > 0), en_vigueur_le timestamptz not null default now(), empreinte text not null check (empreinte ~ '^[0-9a-f]{64}$')); -- empreinte SHA-256 des textes publiés
create table if not exists prive.acceptations (compte uuid not null references prive.comptes on delete cascade, version int not null references prive.chartes, acceptee_le timestamptz not null default now(), primary key (compte, version));
alter table prive.chartes enable row level security; alter table prive.acceptations enable row level security; revoke all on prive.chartes, prive.acceptations from public, anon, authenticated, service_role;
insert into prive.chartes (version, empreinte) values (1, 'e86e2dd91312085fc2e998df1a1ae27a6e0546af2ecbba60d131363cc79b5361') on conflict (version) do nothing;
create or replace function prive.charte_en_vigueur() returns int language sql stable security definer set search_path = '' as $$ select max(version) from prive.chartes $$;
create or replace function prive.charte_acceptee() returns boolean language sql stable security definer set search_path = '' as $$ select exists (select 1 from prive.acceptations a where a.compte = auth.uid() and a.version = prive.charte_en_vigueur()) $$;
create or replace function prive.acces_conversations() returns boolean language sql stable security definer set search_path = '' as $$
  select prive.est_membre_actif() and prive.charte_acceptee() and (select ouvert from prive.reglages) $$;
create or replace function public.mon_compte() returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', c.id, 'pseudo', p.pseudo, 'metier', p.metier,
      'statut', case when c.statut = 'suspendu' and c.suspendu_jusqu_a <= now() then 'verifie' else c.statut end,
      'moderateur', c.moderateur or c.administrateur, 'verificateur', c.verificateur or c.administrateur, 'administrateur', c.administrateur, 'habilite', c.habilite, 'motif', c.motif, 'suspendu_jusqu_a', c.suspendu_jusqu_a, 'refuse', c.refuse_le is not null,
      'presence', c.presence, 'departement', c.departement, 'departement_visible', c.departement_visible, 'ouvert', r.ouvert,
      'conservation_jours', r.conservation_jours, 'charte', prive.charte_en_vigueur(), 'charte_acceptee', prive.charte_acceptee(), 'demande', (select jsonb_build_object('methode', d.methode, 'complement', d.complement, 'cree_le', d.cree_le) from prive.demandes d where d.user_id = c.id))
  from prive.comptes c join public.profils p on p.id = c.id cross join prive.reglages r where c.id = auth.uid() $$;
create or replace function prive.a_l_inscription() returns trigger language plpgsql security definer set search_path = '' as $$
declare m jsonb := coalesce(new.raw_user_meta_data, '{}'); r prive.reglages; i prive.invitations; p text := trim(coalesce(m ->> 'pseudo', ''));
begin
  select * into r from prive.reglages for update; -- sérialise les inscriptions (capacité exacte)
  select * into i from prive.invitations where code_hash = prive.hacher(upper(trim(coalesce(m ->> 'code', '')))) for update;
  if i.id is null or i.revoquee or i.utilise_le is not null or i.expire_le <= now() then raise exception 'Invitation invalide'; end if;
  if i.genre <> 'fondateur' and (not r.inscriptions_ouvertes or (select count(*) from prive.comptes where statut <> 'banni') >= r.capacite) then
    raise exception 'Inscriptions fermées'; end if;
  if coalesce(m ->> 'charte', '') <> prive.charte_en_vigueur()::text then raise exception 'Charte non acceptée'; end if;
  if prive.cle_pseudo(p) ~ '^(admin|moderat|sssm|lacaserne|sdis|support|systeme|bspp|bmpm)' then raise exception 'Pseudonyme réservé'; end if;
  insert into prive.comptes (id) values (new.id);
  insert into prive.acceptations (compte, version) values (new.id, prive.charte_en_vigueur());
  insert into public.profils (id, pseudo, metier) values (new.id, p, m ->> 'metier');
  update prive.invitations set utilise_par = new.id, utilise_le = now() where id = i.id;
  perform prive.compter('inscriptions');
  update auth.users set raw_user_meta_data = '{}' where id = new.id; -- ni code ni pseudonyme dans les jetons
  return new;
end $$;
create or replace function public.accepter_charte(p_version int) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(exists (select 1 from prive.comptes where id = auth.uid() and statut <> 'banni'));
  if p_version is distinct from prive.charte_en_vigueur() then raise exception 'La charte vient de changer : rechargez la page pour lire la version en vigueur'; end if;
  insert into prive.acceptations (compte, version) values (auth.uid(), p_version) on conflict do nothing; update prive.comptes set charte_acceptee_le = now() where id = auth.uid(); end $$;
-- Publier une nouvelle version, depuis l'éditeur SQL seulement, APRÈS avoir déployé la page qui la contient
create or replace function prive.publier_charte(p_version int, p_empreinte text) returns void language plpgsql security definer set search_path = '' as $$
begin if p_version is distinct from prive.charte_en_vigueur() + 1 then raise exception 'La prochaine version est la %', prive.charte_en_vigueur() + 1; end if;
  insert into prive.chartes (version, empreinte) values (p_version, lower(p_empreinte)); perform prive.noter('administration', 'charte publiée', null, 'version ' || p_version); perform prive.diffuser('{}'::jsonb, 'arret', 'caserne'); end $$;

do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'prive' and p.proname in ('garder_ref_signalement','purger','a_l_inscription','charte_en_vigueur','charte_acceptee','publier_charte') loop
    execute format('revoke all on function %s from public, anon, authenticated, service_role', f); end loop;
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname in ('preserver_signalement','lister_preuves','prolonger_preuve','lever_preservation_judiciaire','accepter_charte') loop
    execute format('revoke all on function %s from public, anon, authenticated, service_role', f); execute format('grant execute on function %s to authenticated', f); end loop; end $$;
commit;

-- Contrôle, en lecture seule. N'affiche aucune donnée personnelle.
select 'Version de la charte en vigueur' as controle, prive.charte_en_vigueur()::text as resultat, '1 ou plus' as attendu
union all select 'Comptes devant accepter la charte à leur prochaine visite', count(*)::text, 'pour information' from prive.comptes c where not exists (select 1 from prive.acceptations a where a.compte = c.id and a.version = prive.charte_en_vigueur())
union all select 'Signalements sans numéro de message', count(*)::text, '0' from prive.signalements where message_ref is null
union all select 'Messages présents dans plusieurs dossiers', count(*)::text, '0' from (select 1 from prive.dossiers_preuves group by message_ref having count(*) > 1) x
union all select 'Acceptation de la charte ouverte aux visiteurs', has_function_privilege('anon', 'public.accepter_charte(int)', 'execute')::text, 'false'
union all select 'Tables nouvelles fermées aux membres', (not has_table_privilege('authenticated', 'prive.acceptations', 'select') and not has_table_privilege('authenticated', 'prive.registre_preuves', 'select'))::text, 'true';
