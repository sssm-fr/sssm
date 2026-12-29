-- La Caserne : retour en arrière du correctif n° 5 (bêta). Les correctifs n° 2, 3 et 4 restent en place.
-- Perd l'historique d'acceptation de la charte (la date de dernière acceptation reste) et le registre des durées par message. Redéployez aussi l'ancienne page.
begin;
create or replace function prive.acces_conversations() returns boolean language sql stable security definer set search_path = '' as $$
  select prive.est_membre_actif() and (select ouvert from prive.reglages) $$;
create or replace function public.mon_compte() returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', c.id, 'pseudo', p.pseudo, 'metier', p.metier,
      'statut', case when c.statut = 'suspendu' and c.suspendu_jusqu_a <= now() then 'verifie' else c.statut end,
      'moderateur', c.moderateur or c.administrateur, 'verificateur', c.verificateur or c.administrateur, 'administrateur', c.administrateur, 'habilite', c.habilite, 'motif', c.motif, 'suspendu_jusqu_a', c.suspendu_jusqu_a, 'refuse', c.refuse_le is not null,
      'presence', c.presence, 'departement', c.departement, 'departement_visible', c.departement_visible, 'ouvert', r.ouvert,
      'conservation_jours', r.conservation_jours, 'demande', (select jsonb_build_object('methode', d.methode, 'complement', d.complement, 'cree_le', d.cree_le) from prive.demandes d where d.user_id = c.id))
  from prive.comptes c join public.profils p on p.id = c.id cross join prive.reglages r where c.id = auth.uid() $$;
create or replace function prive.a_l_inscription() returns trigger language plpgsql security definer set search_path = '' as $$
declare m jsonb := coalesce(new.raw_user_meta_data, '{}'); r prive.reglages; i prive.invitations; p text := trim(coalesce(m ->> 'pseudo', ''));
begin
  select * into r from prive.reglages for update; -- sérialise les inscriptions (capacité exacte)
  select * into i from prive.invitations where code_hash = prive.hacher(upper(trim(coalesce(m ->> 'code', '')))) for update;
  if i.id is null or i.revoquee or i.utilise_le is not null or i.expire_le <= now() then raise exception 'Invitation invalide'; end if;
  if i.genre <> 'fondateur' and (not r.inscriptions_ouvertes or (select count(*) from prive.comptes where statut <> 'banni') >= r.capacite) then
    raise exception 'Inscriptions fermées'; end if;
  if coalesce(m ->> 'charte', '') <> 'oui' then raise exception 'Charte non acceptée'; end if;
  if prive.cle_pseudo(p) ~ '^(admin|moderat|sssm|lacaserne|sdis|support|systeme|bspp|bmpm)' then raise exception 'Pseudonyme réservé'; end if;
  insert into prive.comptes (id) values (new.id);
  insert into public.profils (id, pseudo, metier) values (new.id, p, m ->> 'metier');
  update prive.invitations set utilise_par = new.id, utilise_le = now() where id = i.id;
  perform prive.compter('inscriptions');
  update auth.users set raw_user_meta_data = '{}' where id = new.id; -- ni code ni pseudonyme dans les jetons
  return new;
end $$;
create or replace function prive.garder_ref_signalement() returns trigger language plpgsql security definer set search_path = '' as $$
begin new.auteur_ref := coalesce(new.auteur_ref, new.auteur_id); new.par_ref := coalesce(new.par_ref, new.par); new.traite_par_ref := coalesce(new.traite_par_ref, new.traite_par);
  if new.message_le is null and new.message_id is not null then select m.cree_le into new.message_le from public.messages m where m.id = new.message_id; end if; return new; end $$;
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
create or replace function public.lister_preuves() returns table (id bigint, finalite text, motif text, salon text, pieces bigint, ouvert_par text, ouvert_le timestamptz, expire_le timestamptz, judiciaire text, obstacle text, reexamens bigint, reexamen_des timestamptz) language plpgsql stable security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); return query select d.id, d.finalite, d.motif, (select min(x.salon) from prive.preuves x where x.dossier = d.id), (select count(*) from prive.preuves x where x.dossier = d.id),
    coalesce((select p.pseudo from public.profils p where p.id = d.ouvert_par), prive.ancien(d.ouvert_par)), d.ouvert_le, d.expire_le,
    (select j.reference from prive.preservations_judiciaires j where j.dossier = d.id and j.levee_le is null), prive.obstacle_effacement(d.id), (select count(*) from prive.reexamens r where r.dossier = d.id), d.expire_le - interval '30 days'
  from prive.dossiers_preuves d where d.expire_le > now() or prive.obstacle_effacement(d.id) is not null order by d.expire_le; end $$;
revoke all on function public.lister_preuves() from public, anon, authenticated, service_role; grant execute on function public.lister_preuves() to authenticated;
create or replace function public.prolonger_preuve(p_id bigint, p_jours int, p_situation text, p_motif text) returns timestamptz language plpgsql security definer set search_path = '' as $$
declare d prive.dossiers_preuves; e timestamptz; n bigint; begin perform prive.exiger(prive.est_admin()); select * into d from prive.dossiers_preuves where id = p_id for update;
  perform prive.exiger(d.id is not null and (d.expire_le > now() or prive.obstacle_effacement(p_id) is not null));
  e := prive.reexaminer(p_id, null, d.expire_le, p_jours, p_situation, p_motif);
  if e > d.ouvert_le + interval '1 year' and not exists (select 1 from prive.preservations_judiciaires j where j.dossier = p_id and j.levee_le is null) then raise exception 'Un an au maximum, sauf préservation judiciaire active'; end if;
  update prive.dossiers_preuves set expire_le = e where id = p_id; select count(*) into n from prive.reexamens where dossier = p_id;
  perform prive.noter('administration', 'preuve prolongée', null, 'dossier ' || p_id || ', réexamen n° ' || n || ', ' || p_situation || ', du ' || to_char(d.expire_le at time zone 'Europe/Paris', 'DD/MM/YYYY') || ' au ' || to_char(e at time zone 'Europe/Paris', 'DD/MM/YYYY') || ' : ' || trim(p_motif)); return e; end $$;
create or replace function public.lever_preservation_judiciaire(p_id bigint, p_motif text) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); if length(trim(coalesce(p_motif, ''))) < 20 then raise exception 'Expliquez la levée : 20 caractères au moins'; end if;
  perform 1 from prive.dossiers_preuves where id = p_id for update;
  update prive.preservations_judiciaires set levee_le = now(), levee_par = auth.uid(), motif_levee = trim(p_motif) where dossier = p_id and levee_le is null; perform prive.exiger(found);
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
  delete from prive.invitations where expire_le < now() - interval '30 days';
  delete from prive.frequentation where heure < now() - interval '90 days'; delete from prive.journal where le < now() - interval '1 year';
end $$;
drop function if exists public.accepter_charte(int); drop function if exists prive.publier_charte(int, text); drop function if exists prive.charte_acceptee(); drop function if exists prive.charte_en_vigueur();
drop table if exists prive.acceptations; drop table if exists prive.chartes; drop table if exists prive.registre_preuves;
alter table prive.dossiers_preuves drop column if exists message_ref, drop column if exists conserve_depuis; alter table prive.signalements drop column if exists message_ref;
commit;
select 'Retour effectué' as controle, (to_regclass('prive.acceptations') is null)::text as resultat, 'true' as attendu;
