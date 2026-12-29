-- La Caserne : correctif n° 7, admission. À exécuter après le correctif n° 6.
-- ORDRE : redéployez d'abord les fonctions « envoyer-courriels » et « code-institutionnel », puis ce script, puis la page.
-- A. Une adresse e-mail professionnelle ne permet plus JAMAIS une admission à elle seule. Il faut un justificatif ou un parrainage, contrôlé par une personne.
--    Un membre admis autrefois par e-mail ne peut plus parrainer tant qu'il n'a rien présenté d'autre.
-- B. Preuves : un message gardé comme contexte compte dans la même durée maximale que s'il est signalé ensuite.
-- C. Domaines : source et date de vérification obligatoires, importation groupée.
-- D. Charte : le texte exact de chaque version est archivé et lié à son empreinte.
-- NE TOUCHE PAS aux comptes déjà validés par e-mail : voir regularisation_mail.sql, à lancer séparément, sur votre décision.
-- Peut être relancé sans risque. Retour en arrière : retour_admission.sql.
begin;
do $$ begin if to_regclass('prive.avis') is null then raise exception 'Exécutez d''abord correctif_moderation.sql. Rien n''a été modifié.'; end if; end $$;

------------------------------------------------------------------ A. Admission
create table if not exists prive.confirmations_mail (user_id uuid primary key references prive.comptes on delete cascade, domaine text not null, nominatif boolean not null, confirme_le timestamptz not null default now()); -- élément complémentaire, jamais une preuve suffisante
alter table prive.confirmations_mail enable row level security; revoke all on prive.confirmations_mail from public, anon, authenticated, service_role;
alter table prive.demandes add column if not exists nature text, add column if not exists complement_le timestamptz;
alter table prive.demandes drop constraint if exists demandes_nature_check; alter table prive.demandes add constraint demandes_nature_check check (nature in ('carte','attestation','arrete','autre'));
alter table prive.verifications add column if not exists nature text, add column if not exists controles text[], add column if not exists courriel_confirme boolean;
alter table prive.demandes add column if not exists complement_attendu text; alter table prive.demandes drop constraint if exists demandes_attendu_check; alter table prive.demandes add constraint demandes_attendu_check check (complement_attendu in ('justificatif','courriel'));
update prive.demandes set complement_attendu = 'justificatif' where complement is not null and complement_attendu is null; -- dans le doute, un document est attendu
alter table prive.comptes add column if not exists a_prouver_depuis timestamptz;
alter table prive.courriels add column if not exists contexte text;
-- Demandes en attente fondées sur le seul e-mail : la confirmation est gardée, la personne est invitée à présenter une preuve
insert into prive.confirmations_mail (user_id, domaine, nominatif, confirme_le) select user_id, coalesce(domaine, 'inconnu'), coalesce(nominatif, false), cree_le from prive.demandes where methode = 'mail' on conflict do nothing;
insert into prive.courriels (user_id, genre, motif) select user_id, 'complement', 'Votre adresse professionnelle est bien confirmée, mais elle ne suffit plus à elle seule : elle ne prouve ni la profession, ni l''appartenance au service de santé. Présentez un justificatif professionnel ou un parrainage.' from prive.demandes where methode = 'mail';
update prive.comptes set a_prouver_depuis = now() where id in (select user_id from prive.demandes where methode = 'mail');
delete from prive.demandes where methode = 'mail';
alter table prive.demandes drop constraint if exists demandes_methode_check; alter table prive.demandes add constraint demandes_methode_check check (methode in ('carte','parrain'));
-- Dernier rempart : aucune écriture, même depuis l'éditeur SQL, ne valide un compte sur la foi d'un e-mail
create or replace function prive.exiger_preuve() returns trigger language plpgsql set search_path = '' as $$
begin if new.statut = 'verifie' and (tg_op = 'INSERT' or old.statut <> 'verifie') and coalesce(new.methode, '') not in ('carte','parrain','fondateur')
    or new.methode = 'mail' and (tg_op = 'INSERT' or old.methode is distinct from 'mail') then
    raise exception 'Une adresse e-mail ne suffit pas : il faut un justificatif professionnel ou un parrainage'; end if; return new; end $$;
create or replace function prive.admission_prouvee(p_methode text) returns boolean language sql immutable set search_path = '' as $$ select coalesce(p_methode in ('carte','parrain','fondateur'), false) $$;
create or replace trigger exiger_preuve before insert or update of statut, methode on prive.comptes for each row execute function prive.exiger_preuve();
create or replace function prive.peut_parrainer(p uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from prive.comptes c where c.id = p and (c.statut = 'verifie' or (c.statut = 'suspendu' and c.suspendu_jusqu_a <= now())) and coalesce(c.methode, '') <> 'mail') $$;
create or replace function prive.controles_attendus(p_methode text) returns text[] language sql immutable set search_path = '' as $$ select case p_methode when 'carte' then array['identite','profession','appartenance','authenticite'] when 'parrain' then array['attestation','coherence'] end $$;
create or replace function prive.demande_a_examiner(d prive.demandes) returns boolean language sql stable security definer set search_path = '' as $$
  -- Un e-mail confirmé ne répond qu'à une demande d'e-mail. Un justificatif demandé exige un nouveau dépôt, qui efface la demande de complément
  select d.complement is null or (coalesce(d.complement_attendu = 'courriel', false) and exists (select 1 from prive.confirmations_mail x where x.user_id = d.user_id and x.confirme_le > d.complement_le)) $$;
-- Fin d'une suspension, levée d'un bannissement : sans preuve d'admission, l'accès ne revient pas de lui-même
create or replace function prive.est_membre_actif() returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from prive.comptes c where c.id = auth.uid() and (c.statut = 'verifie' or (c.statut = 'suspendu' and c.suspendu_jusqu_a <= now() and prive.admission_prouvee(c.methode)))) $$;
create or replace function prive.regulariser_compte(p uuid, p_texte text) returns void language plpgsql security definer set search_path = '' as $$
declare equipe boolean; begin select moderateur or verificateur into equipe from prive.comptes where id = p and not administrateur for update; if not found then return; end if; -- jamais un administrateur
  update prive.comptes set statut = 'en_attente', verifie_le = null, methode = null, moderateur = false, verificateur = false, habilite = false, suspendu_jusqu_a = null, motif = null, a_prouver_depuis = now() where id = p; delete from prive.presences where user_id = p;
  update prive.invitations set revoquee = true where cree_par = p and utilise_le is null;
  insert into prive.courriels (user_id, genre, motif) values (p, 'complement', p_texte || ' Pour protéger tous les membres, chacun présente désormais un justificatif professionnel ou un parrainage. Votre compte et votre pseudonyme sont conservés pendant 30 jours.');
  perform prive.noter('verification', 'compte à régulariser', p, case when equipe then 'droits d''équipe retirés' end); perform prive.diffuser('{}'::jsonb, 'compte', 'membre:' || p); end $$;
create or replace function prive.deposer(p_user uuid, p_methode text, p_domaine text, p_nominatif boolean, p_fichier text, p_parrain uuid) returns void language plpgsql security definer set search_path = '' as $$
begin if p_methode is null or p_methode not in ('carte','parrain') then raise exception 'Il faut un justificatif professionnel ou un parrainage'; end if;
  if exists (select 1 from prive.demandes d where d.user_id = p_user and d.complement is not null and d.methode = p_methode and d.fichier is not distinct from p_fichier and d.parrain is not distinct from p_parrain) then raise exception 'Cette preuve est déjà dans votre dossier : présentez-en une autre'; end if;
  insert into prive.fichiers_a_effacer (chemin) select fichier from prive.demandes where user_id = p_user and fichier is not null and fichier is distinct from p_fichier on conflict do nothing;
  insert into prive.demandes (user_id, methode, domaine, nominatif, fichier, parrain) values (p_user, p_methode, p_domaine, p_nominatif, p_fichier, p_parrain)
  on conflict (user_id) do update set methode = excluded.methode, domaine = excluded.domaine, nominatif = excluded.nominatif, fichier = excluded.fichier, parrain = excluded.parrain, complement = null, complement_le = null, complement_attendu = null, nature = null, cree_le = now();
  update prive.comptes set refuse_le = null, motif = null where id = p_user;
end $$;
-- Confirmer son adresse professionnelle complète un dossier. Cela ne crée plus de demande
create or replace function public.confirmer_code(p_code text) returns boolean language plpgsql security definer set search_path = '' as $$
declare c prive.codes_mail;
begin
  perform prive.exiger_en_attente(auth.uid());
  update prive.codes_mail set essais = essais + 1 where user_id = auth.uid() and expire_le > now() and essais < 5 returning * into c;
  if c.user_id is null or c.code_hash <> prive.hacher(auth.uid() || ':' || regexp_replace(coalesce(p_code, ''), '\s', '', 'g')) then return false; end if;
  insert into prive.empreintes (empreinte, user_id) values (c.empreinte, auth.uid())
    on conflict (empreinte) do update set user_id = excluded.user_id where not prive.empreintes.banni and (prive.empreintes.user_id is null or prive.empreintes.user_id = excluded.user_id);
  if not exists (select 1 from prive.empreintes where empreinte = c.empreinte and user_id = auth.uid() and not banni) then return false; end if;
  insert into prive.confirmations_mail (user_id, domaine, nominatif) values (auth.uid(), c.domaine, c.nominatif) on conflict (user_id) do update set domaine = excluded.domaine, nominatif = excluded.nominatif, confirme_le = now();
  delete from prive.codes_mail where user_id = auth.uid();
  return true;
end $$;
drop function if exists public.demander_par_carte(text);
create or replace function public.demander_par_carte(p_fichier text, p_nature text default 'carte') returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger_en_attente(auth.uid()); if p_nature is null or p_nature not in ('carte','attestation','arrete','autre') then raise exception 'Choisissez la nature du document'; end if;
  perform prive.exiger(p_fichier like auth.uid() || '/%' and exists (select 1 from storage.objects where bucket_id = 'justificatifs' and name = p_fichier));
  perform prive.deposer(auth.uid(), 'carte', null, null, p_fichier, null); update prive.demandes set nature = p_nature where user_id = auth.uid(); end $$;
create or replace function public.demander_par_parrainage(p_code text) returns void language plpgsql security definer set search_path = '' as $$
declare i prive.invitations;
begin perform prive.exiger_en_attente(auth.uid()); perform prive.limiter('code_parrain', 5, '1 day');
  select * into i from prive.invitations where code_hash = prive.hacher(upper(trim(coalesce(p_code, '')))) and genre = 'parrainage' and not revoquee
    and ((utilise_le is null and expire_le > now()) or utilise_par = auth.uid()) for update;
  if i.id is null or i.cree_par is null or not prive.peut_parrainer(i.cree_par) then raise exception 'Code de parrainage invalide'; end if;
  update prive.invitations set utilise_par = auth.uid(), utilise_le = coalesce(utilise_le, now()) where id = i.id;
  perform prive.deposer(auth.uid(), 'parrain', null, null, null, i.cree_par); end $$;
create or replace function public.creer_parrainage(p_atteste boolean) returns text language plpgsql security definer set search_path = '' as $$
declare v text := prive.nouveau_code('PAR');
begin perform prive.exiger(prive.est_membre_actif() and p_atteste is true);
  if not prive.peut_parrainer(auth.uid()) then raise exception 'Vous pourrez parrainer après avoir présenté vous-même un justificatif professionnel ou un parrainage'; end if;
  perform pg_advisory_xact_lock(hashtextextended(auth.uid()::text || 'parrainage', 0));
  if exists (select 1 from prive.comptes where id = auth.uid() and methode = 'parrain' and verifie_le > now() - interval '30 days') then raise exception 'Vous pourrez parrainer 30 jours après votre propre vérification'; end if;
  if (select count(*) from prive.invitations i where i.cree_par = auth.uid() and i.genre = 'parrainage' and not i.revoquee and ((i.utilise_le is null and i.expire_le > now())
      or exists (select 1 from prive.comptes c where c.id = i.utilise_par and c.statut = 'en_attente'))) >= 3 then raise exception 'Trois parrainages au maximum en même temps'; end if;
  insert into prive.invitations (code_hash, genre, cree_par, expire_le) values (prive.hacher(v), 'parrainage', auth.uid(), now() + interval '7 days');
  perform prive.noter('verification', 'parrainage créé'); return v; end $$;
drop function if exists public.lister_demandes();
create function public.lister_demandes() returns table (user_id uuid, pseudo text, metier text, methode text, nature text, courriel text, nominatif boolean, parrain text, complement text, complete boolean, cree_le timestamptz, peut_decider boolean, blocage text)
language plpgsql stable security definer set search_path = '' as $$ begin perform prive.exiger(prive.est_verificateur());
  return query select d.user_id, p.pseudo, p.metier, d.methode, d.nature, x.domaine, x.nominatif, q.pseudo, d.complement, prive.demande_a_examiner(d), d.cree_le, b.raison is null, b.raison
  from prive.demandes d join public.profils p on p.id = d.user_id left join public.profils q on q.id = d.parrain left join prive.confirmations_mail x on x.user_id = d.user_id
  cross join lateral (select case when d.parrain = auth.uid() then 'Vous êtes son parrain : une autre personne décide' when d.methode = 'carte' and not prive.est_habilite() then 'Réservé aux personnes habilitées à voir les justificatifs' end as raison) b
  order by prive.demande_a_examiner(d) desc, d.cree_le; end $$;
drop function if exists public.demander_complement(uuid, text);
create or replace function public.demander_complement(p_user uuid, p_texte text, p_attendu text default 'justificatif') returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_verificateur()); if length(trim(coalesce(p_texte, ''))) not between 10 and 300 then raise exception 'Précisez le complément attendu : entre 10 et 300 caractères'; end if;
  if p_attendu is null or p_attendu not in ('justificatif','courriel') then raise exception 'Précisez ce que vous attendez : un justificatif ou la confirmation de l''e-mail'; end if;
  if p_attendu = 'courriel' and exists (select 1 from prive.confirmations_mail x where x.user_id = p_user) then raise exception 'Son e-mail professionnel est déjà confirmé'; end if;
  update prive.demandes set complement = trim(p_texte), complement_le = now(), complement_attendu = p_attendu where user_id = p_user; perform prive.exiger(found);
  insert into prive.courriels (user_id, genre, motif) values (p_user, 'complement', p_texte);
  perform prive.noter('verification', 'complément demandé', p_user); perform prive.diffuser('{}'::jsonb, 'compte', 'membre:' || p_user); end $$;
drop function if exists public.decider_demande(uuid, boolean, text);
create or replace function public.decider_demande(p_user uuid, p_accepter boolean, p_motif text default null, p_controles text[] default null) returns void language plpgsql security definer set search_path = '' as $$
declare d prive.demandes; begin perform prive.exiger(prive.est_verificateur() and p_user <> auth.uid() and p_accepter is not null); perform prive.exiger_en_attente(p_user);
  select * into d from prive.demandes where user_id = p_user for update; perform prive.exiger(d.user_id is not null);
  if d.parrain = auth.uid() then raise exception 'Le parrain ne peut pas valider son filleul' using errcode = '42501'; end if;
  if p_accepter and d.methode not in ('carte','parrain') then raise exception 'Une adresse e-mail ne suffit pas : il faut un justificatif professionnel ou un parrainage'; end if;
  if p_accepter and not prive.demande_a_examiner(d) then raise exception 'Le complément demandé n’a pas été reçu : attendez la réponse du candidat, ou refusez la demande'; end if;
  if d.methode = 'parrain' and p_accepter and (d.parrain is null or not prive.peut_parrainer(d.parrain)) then raise exception 'Le parrain n’est plus membre vérifié'; end if;
  if d.methode = 'carte' then perform prive.exiger(prive.est_habilite());
    if p_accepter and not exists (select 1 from prive.acces_justificatifs where lecteur = auth.uid() and fichier = d.fichier) then raise exception 'Ouvrez d’abord le justificatif'; end if; end if;
  if p_accepter and not coalesce(p_controles @> prive.controles_attendus(d.methode), false) then raise exception 'Confirmez chaque point de contrôle avant de valider'; end if;
  if not p_accepter and length(trim(coalesce(p_motif, ''))) not between 10 and 300 then raise exception 'Expliquez le refus : entre 10 et 300 caractères'; end if;
  if p_accepter then update prive.comptes set statut = 'verifie', verifie_le = now(), methode = d.methode, motif = null, refuse_le = null where id = p_user;
  else update prive.comptes set refuse_le = now(), motif = p_motif where id = p_user; end if;
  insert into prive.verifications (user_id, methode, nature, accepte, motif, moderateur, controles, courriel_confirme) values (p_user, d.methode, d.nature, p_accepter, p_motif, auth.uid(), case when p_accepter then prive.controles_attendus(d.methode) end, exists (select 1 from prive.confirmations_mail x where x.user_id = p_user));
  if p_accepter then delete from prive.confirmations_mail where user_id = p_user; end if;
  if d.fichier is not null then insert into prive.fichiers_a_effacer (chemin) values (d.fichier) on conflict do nothing; delete from prive.acces_justificatifs where fichier = d.fichier; end if;
  delete from prive.demandes where user_id = p_user;
  insert into prive.courriels (user_id, genre, contexte, motif) values (p_user, case when p_accepter then 'acceptation' else 'refus' end, d.methode, case when not p_accepter then p_motif end);
  perform prive.compter(case when p_accepter then 'acceptees' else 'refusees' end);
  perform prive.noter('verification', case when p_accepter then 'demande validée' else 'demande refusée' end, p_user, d.methode); perform prive.diffuser('{}'::jsonb, 'compte', 'membre:' || p_user); end $$;
create or replace function public.mon_compte() returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', c.id, 'pseudo', p.pseudo, 'metier', p.metier,
      'statut', case when c.statut = 'suspendu' and c.suspendu_jusqu_a <= now() and prive.admission_prouvee(c.methode) then 'verifie' else c.statut end,
      'moderateur', c.moderateur or c.administrateur, 'verificateur', c.verificateur or c.administrateur, 'administrateur', c.administrateur, 'habilite', c.habilite, 'motif', c.motif, 'suspendu_jusqu_a', c.suspendu_jusqu_a, 'refuse', c.refuse_le is not null,
      'presence', c.presence, 'departement', c.departement, 'departement_visible', c.departement_visible, 'ouvert', r.ouvert,
      'conservation_jours', r.conservation_jours, 'charte', prive.charte_en_vigueur(), 'charte_acceptee', prive.charte_acceptee(), 'avis', (select count(*) from prive.avis a where a.membre = c.id and a.lu_le is null), 'courriel_confirme', (select x.domaine from prive.confirmations_mail x where x.user_id = c.id), 'demande', (select jsonb_build_object('methode', d.methode, 'nature', d.nature, 'complement', d.complement, 'complement_attendu', d.complement_attendu, 'complement_recu', d.complement is not null and prive.demande_a_examiner(d), 'cree_le', d.cree_le) from prive.demandes d where d.user_id = c.id))
  from prive.comptes c join public.profils p on p.id = c.id cross join prive.reglages r where c.id = auth.uid() $$;
create or replace function public.apercu() returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_moderateur() or prive.est_verificateur()); return jsonb_strip_nulls(jsonb_build_object(
  'ouvert', (select ouvert from prive.reglages), 'presents', (select count(*) from prive.presences where vu_le > now() - interval '90 seconds'),
  'membres', (select count(*) from prive.comptes where statut = 'verifie'), 'capacite', (select capacite from prive.reglages),
  'demandes', case when prive.est_verificateur() then (select count(*) from prive.demandes d where prive.demande_a_examiner(d)) end, 'en_complement', case when prive.est_verificateur() then (select count(*) from prive.demandes d where not prive.demande_a_examiner(d)) end,
  'signalements', case when prive.est_moderateur() then (select count(distinct coalesce(message_id, -id)) from prive.signalements where decision is null) end,
  'urgents', case when prive.est_moderateur() then (select count(distinct coalesce(message_id, -id)) from prive.signalements where decision is null and motif in ('patient','operationnel')) end,
  'a_regulariser', case when prive.est_admin() then (select count(*) from prive.comptes where statut in ('verifie','suspendu') and methode = 'mail') end,
  'preuves', case when prive.est_admin() then (select count(*) from prive.dossiers_preuves d where d.expire_le < now() + interval '15 days') end)); end $$;
-- Régularisation des comptes admis autrefois par e-mail. N'est appelée par rien : seulement par regularisation_mail.sql, sur décision du responsable
create or replace function prive.regulariser_comptes_mail() returns int language plpgsql security definer set search_path = '' as $$
declare c record; n int := 0; begin for c in select id from prive.comptes where statut = 'verifie' and methode = 'mail' and not administrateur for update loop
    n := n + 1; perform prive.regulariser_compte(c.id, 'Votre accès avait été validé sur la seule foi de votre adresse professionnelle.'); end loop; return n; end $$;
-- Rétablir ne rend l'accès qu'à un compte admis sur preuve. Les autres repassent par l'admission
create or replace function public.retablir_membre(p_user uuid) returns void language plpgsql security definer set search_path = '' as $$
declare s text; sans_preuve boolean; begin select statut, verifie_le is not null and not prive.admission_prouvee(methode) into s, sans_preuve from prive.comptes where id = p_user;
  perform prive.exiger((s = 'suspendu' and prive.est_moderateur() and prive.sanctionnable(p_user)) or (s = 'banni' and prive.est_admin()));
  if sans_preuve then update prive.empreintes set banni = false where user_id = p_user; perform prive.noter('moderation', 'membre rétabli', p_user, 'admission à régulariser');
    perform prive.regulariser_compte(p_user, 'La sanction qui visait votre compte est levée. Votre accès reste à confirmer : il avait été validé sur la seule foi de votre adresse professionnelle.'); return; end if;
  -- Un compte banni avant toute vérification repasse par la vérification
  update prive.comptes set statut = case when verifie_le is null then 'en_attente' else 'verifie' end, suspendu_jusqu_a = null, motif = null where id = p_user;
  update prive.empreintes set banni = false where user_id = p_user; perform prive.noter('moderation', 'membre rétabli', p_user); perform prive.aviser(p_user, 'retablissement'); end $$;
drop function if exists public.serveur_courriels_a_envoyer();
create function public.serveur_courriels_a_envoyer() returns table (id bigint, adresse text, pseudo text, genre text, motif text, contexte text) language plpgsql security definer set search_path = '' as $$
begin if (select coalesce(sum(courriels), 0) from prive.stats_jour where jour = prive.jour()) >= 250 then return; end if; -- garde une marge pour les mots de passe oubliés
  return query with lot as (select c.id from prive.courriels c where c.pas_avant <= now() and c.essais < 5 order by c.id limit 20 for update skip locked),
    pris as (update prive.courriels c set essais = c.essais + 1, pas_avant = now() + interval '5 minutes' from lot where c.id = lot.id returning c.*)
    select p.id, u.email::text, pr.pseudo, p.genre, p.motif, p.contexte from pris p join auth.users u on u.id = p.user_id join public.profils pr on pr.id = p.user_id; end $$;
create or replace function prive.alerter() returns void language plpgsql security definer set search_path = '' as $$
declare n int; dem int; sig int; pre int; att int; q text; h timestamp := now() at time zone 'Europe/Paris'; begin
  -- Urgent : patient identifiable ou information opérationnelle. Un e-mail par heure au plus, à ceux qui peuvent agir
  select count(distinct coalesce(message_id, -id)) into n from prive.signalements where decision is null and motif in ('patient','operationnel') and cree_le > coalesce((select le from prive.alertes where cle = 'urgent'), '-infinity');
  if n > 0 and not exists (select 1 from prive.alertes where cle = 'urgent' and le > now() - interval '1 hour') then
    insert into prive.courriels (user_id, genre, contexte, motif) select id, 'alerte', 'urgent', n || case when n > 1 then ' messages signalés comme sensibles attendent' else ' message signalé comme sensible attend' end || ' une décision. Ils sont déjà masqués : aucune urgence à la minute.' from prive.comptes where statut = 'verifie' and (moderateur or administrateur);
    insert into prive.alertes values ('urgent', now()) on conflict (cle) do update set le = now(); end if;
  -- Récapitulatif, une fois par jour après 8 h, et seulement s'il y a quelque chose à faire
  if h::time < '08:00' or exists (select 1 from prive.alertes where cle = 'quotidien' and (le at time zone 'Europe/Paris')::date = h::date) then return; end if;
  insert into prive.alertes values ('quotidien', now()) on conflict (cle) do update set le = now();
  select count(*) into dem from prive.demandes d where prive.demande_a_examiner(d); select count(distinct coalesce(message_id, -id)) into sig from prive.signalements where decision is null;
  select count(*) into pre from prive.dossiers_preuves where expire_le < now() + interval '15 days'; select count(*) into att from prive.courriels where essais >= 5;
  select string_agg((x ->> 'nom') || ' : ' || round(100 * (x ->> 'valeur')::numeric / (x ->> 'maximum')::numeric) || ' %', ', ') into q from jsonb_array_elements(prive.quotas()) x where (x ->> 'valeur')::numeric >= .8 * (x ->> 'maximum')::numeric;
  insert into prive.courriels (user_id, genre, contexte, motif) select id, 'alerte', 'quotidien', t from (select c.id, concat_ws(E'\n',
      case when dem > 0 and (c.verificateur or c.administrateur) then '- Demandes d''inscription à examiner : ' || dem end, case when sig > 0 and (c.moderateur or c.administrateur) then '- Signalements à traiter : ' || sig end,
      case when pre > 0 and c.administrateur then '- Dossiers de preuves arrivant à échéance sous 15 jours : ' || pre end, case when att > 0 and c.administrateur then '- E-mails que Brevo refuse d''envoyer : ' || att end,
      case when q is not null and c.administrateur then '- Limites de l''offre à surveiller : ' || q end) as t from prive.comptes c where c.statut = 'verifie' and (c.moderateur or c.verificateur or c.administrateur)) y where t <> ''; end $$;
create or replace function prive.purger() returns void language plpgsql security definer set search_path = '' as $$
begin
  perform prive.agreger(prive.jour() - 1), prive.agreger(prive.jour()); -- les totaux d'abord, l'effacement ensuite
  delete from prive.activite_salon where jour < prive.jour() - 1; delete from prive.activite where jour < prive.jour() - 61;
  delete from public.messages where cree_le <= prive.limite_conservation();
  delete from prive.compteurs where le < now() - interval '1 day';
  delete from prive.codes_mail where expire_le < now(); delete from prive.acces_justificatifs where expire_le < now() - interval '1 day';
  perform prive.regulariser_compte(c.id, 'Votre suspension est terminée. Votre accès reste à confirmer : il avait été validé sur la seule foi de votre adresse professionnelle.') from prive.comptes c where c.statut = 'suspendu' and c.suspendu_jusqu_a <= now() and not c.administrateur and not prive.admission_prouvee(c.methode);
  update prive.comptes set statut = 'verifie', suspendu_jusqu_a = null, motif = null where statut = 'suspendu' and suspendu_jusqu_a <= now() and prive.admission_prouvee(methode);
  -- Un justificatif ne vit jamais plus de 7 jours, même sans décision
  insert into prive.fichiers_a_effacer (chemin) select fichier from prive.demandes where fichier is not null and cree_le < now() - interval '7 days' on conflict do nothing;
  delete from prive.demandes where fichier is not null and cree_le < now() - interval '7 days';
  delete from prive.courriels where cree_le < now() - interval '3 days';
  delete from auth.users u using prive.comptes c where c.id = u.id and c.statut = 'en_attente' and (
    (u.email_confirmed_at is null and c.cree_le < now() - interval '2 days') or c.refuse_le < now() - interval '7 days'
    or (greatest(c.cree_le, c.a_prouver_depuis) < now() - interval '30 days' and not exists (select 1 from prive.demandes d where d.user_id = c.id)));
  -- Signalement classé sans suite : 30 jours. Message retiré : 6 mois. Non traité : 6 mois. Sauf préservation en cours.
  delete from prive.signalements s where (case when s.decision = 'restaure' then s.traite_le < now() - interval '30 days' when s.decision = 'retire' then s.traite_le < now() - interval '6 months' else s.cree_le < now() - interval '6 months' end)
    and not prive.est_preserve(s.cree_le, concat_ws(' ', s.auteur_ref, s.par_ref));
  delete from prive.dossiers_preuves d where d.expire_le <= now() and prive.obstacle_effacement(d.id) is null; -- les pièces partent avec leur dossier
  delete from prive.confirmations_mail x using prive.comptes c where c.id = x.user_id and c.statut <> 'en_attente'; -- n'a plus d'utilité après la décision
  delete from prive.empreintes where user_id is null and not banni; -- adresse institutionnelle d'un ancien membre : plus aucune utilité
  delete from prive.avis where cree_le < now() - interval '6 months';
  delete from prive.registre_preuves g where not exists (select 1 from prive.signalements s where s.message_ref = g.message_ref) and not exists (select 1 from prive.dossiers_preuves d where d.message_ref = g.message_ref) and not exists (select 1 from public.messages m where m.id = g.message_ref) and not exists (select 1 from prive.preuves x where x.message = g.message_ref); -- plus rien à recopier
  delete from prive.invitations where expire_le < now() - interval '30 days';
  delete from prive.frequentation where heure < now() - interval '90 days'; delete from prive.journal where le < now() - interval '1 year';
end $$;

------------------------------------------------------------------ B. Preuves
create or replace function prive.exiger_reference(p text) returns void language plpgsql immutable set search_path = '' as $$
begin if length(trim(coalesce(p, ''))) not between 5 and 200 then raise exception 'Référence de l''incident : entre 5 et 200 caractères'; end if; if p ~ '@' then raise exception 'La référence ne doit contenir aucune adresse e-mail'; end if; end $$;
alter table prive.dossiers_preuves add column if not exists pieces_initiales int;
update prive.dossiers_preuves d set pieces_initiales = (select count(*) from prive.preuves x where x.dossier = d.id) where pieces_initiales is null;
-- Messages voisins déjà copiés : inscrits au registre à la date de leur premier dossier
insert into prive.registre_preuves as g (message_ref, depuis) select x.message, min(d.ouvert_le) from prive.preuves x join prive.dossiers_preuves d on d.id = x.dossier where x.message is not null group by 1
  on conflict (message_ref) do update set depuis = excluded.depuis where g.depuis > excluded.depuis;
update prive.dossiers_preuves d set conserve_depuis = r.depuis from (select x.dossier, min(g.depuis) as depuis from prive.preuves x join prive.registre_preuves g on g.message_ref = x.message group by 1) r where r.dossier = d.id and r.depuis < d.conserve_depuis;
create or replace function public.preserver_signalement(p_signalement bigint, p_finalite text, p_motif text, p_jours int default 90, p_voisins int default 0) returns bigint language plpgsql security definer set search_path = '' as $$
declare s prive.signalements; m public.messages; d bigint; depuis timestamptz; voisins bigint[]; dv timestamptz; autre bigint; begin
  perform prive.exiger(prive.est_admin()); perform prive.limiter('preserver', 20, '1 day');
  if p_finalite is null or p_finalite not in ('patient','operationnel','propos','securite','judiciaire') then raise exception 'Choisissez une finalité dans la liste'; end if;
  perform prive.exiger_reference(p_motif);
  if p_jours is null or p_jours not between 1 and 180 then raise exception 'Durée invalide : 180 jours au maximum'; end if;
  if p_voisins is null or p_voisins not between 0 and 5 then raise exception 'Nombre de messages voisins invalide : 5 au maximum'; end if;
  select * into s from prive.signalements where id = p_signalement for update; perform prive.exiger(s.id is not null);
  -- Le registre verrouille le message : deux signalements du même message ne donnent jamais deux dossiers
  insert into prive.registre_preuves as g (message_ref) values (s.message_ref) on conflict (message_ref) do update set ouvertures = g.ouvertures + 1 returning g.depuis into depuis;
  select x.id into autre from prive.dossiers_preuves x where x.message_ref = s.message_ref; if autre is not null then raise exception 'Ce message est déjà préservé dans le dossier %', autre; end if;
  -- Clore puis rouvrir ne remet pas la durée à zéro : elle court depuis la toute première préservation
  if p_finalite <> 'judiciaire' and now() + make_interval(days => p_jours) > depuis + interval '180 days' then
    if depuis + interval '180 days' < now() + interval '1 day' then raise exception 'Durée maximale atteinte pour ce message, préservé depuis le %. Seule la demande d''une autorité permet de le préserver à nouveau', to_char(depuis at time zone 'Europe/Paris', 'DD/MM/YYYY'); end if;
    raise exception 'Ce message a déjà été préservé à partir du %. Durée possible aujourd''hui : % jours au plus', to_char(depuis at time zone 'Europe/Paris', 'DD/MM/YYYY'), floor(extract(epoch from depuis + interval '180 days' - now()) / 86400); end if;
  select * into m from public.messages where id = s.message_id;
  -- Les messages voisins sont inscrits au registre eux aussi : garder un message comme contexte, puis comme message signalé, ne double pas sa durée
  if m.id is not null and p_voisins > 0 then
    select array_agg(v.id order by v.id) into voisins from ((select id from public.messages where salon_id = m.salon_id and id < m.id order by id desc limit p_voisins) union all (select id from public.messages where salon_id = m.salon_id and id > m.id order by id limit p_voisins)) v;
    insert into prive.registre_preuves (message_ref) select v from unnest(voisins) v order by v on conflict (message_ref) do nothing;
    select min(g.depuis) into dv from prive.registre_preuves g where g.message_ref = any (voisins);
    if p_finalite <> 'judiciaire' and now() + make_interval(days => p_jours) > dv + interval '180 days' then raise exception 'Un message voisin est déjà conservé depuis le %. Choisissez % jours au plus, ou préservez sans message voisin', to_char(dv at time zone 'Europe/Paris', 'DD/MM/YYYY'), greatest(floor(extract(epoch from dv + interval '180 days' - now()) / 86400), 0); end if;
    depuis := least(depuis, dv); end if;
  insert into prive.dossiers_preuves (signalement, message_ref, conserve_depuis, finalite, motif, ouvert_par, expire_le) values (s.id, s.message_ref, depuis, p_finalite, p_motif, auth.uid(), now() + make_interval(days => p_jours)) returning id into d;
  -- La date du signalement ne remplace jamais celle du message
  insert into prive.preuves (dossier, nature, message, salon, auteur_ref, texte, source, ecrit_le, signale_le)
    values (d, 'signalé', s.message_id, s.salon, s.auteur_ref, s.texte, case when m.id is null then 'copie du signalement' else 'original' end, coalesce(m.cree_le, s.message_le), s.cree_le);
  if m.id is not null then insert into prive.preuves (dossier, nature, message, salon, auteur_ref, texte, source, ecrit_le)
    select d, 'voisin', v.id, s.salon, v.auteur_id, v.texte, 'original', v.cree_le from public.messages v where v.id = any (voisins) order by v.id; end if;
  update prive.dossiers_preuves set pieces_initiales = (select count(*) from prive.preuves x where x.dossier = d) where id = d;
  perform prive.noter('administration', 'preuve préservée', s.auteur_ref, 'dossier ' || d || ', ' || p_finalite || ', ' || p_jours || ' jours');
  if p_finalite = 'judiciaire' then insert into prive.preservations_judiciaires (dossier, reference, posee_par) values (d, p_motif, auth.uid()); perform prive.noter('administration', 'préservation judiciaire posée', null, 'dossier ' || d || ' : ' || p_motif); end if; return d; end $$;
create or replace function public.poser_preservation_judiciaire(p_id bigint, p_reference text) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); perform 1 from prive.dossiers_preuves where id = p_id and (expire_le > now() or prive.obstacle_effacement(p_id) is not null) for update; perform prive.exiger(found);
  if exists (select 1 from prive.preservations_judiciaires where dossier = p_id and levee_le is null) then raise exception 'Préservation judiciaire déjà active'; end if;
  perform prive.exiger_reference(p_reference);
  insert into prive.preservations_judiciaires (dossier, reference, posee_par) values (p_id, trim(p_reference), auth.uid()); perform prive.noter('administration', 'préservation judiciaire posée', null, 'dossier ' || p_id || ' : ' || trim(p_reference)); end $$;
drop function if exists public.lister_preuves();
create function public.lister_preuves() returns table (id bigint, finalite text, motif text, salon text, pieces bigint, pieces_initiales int, ouvert_par text, ouvert_le timestamptz, expire_le timestamptz, judiciaire text, judiciaire_depuis timestamptz, obstacle text, effacable_le timestamptz, reexamens bigint, reexamen_des timestamptz, conserve_depuis timestamptz) language plpgsql stable security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); return query select d.id, d.finalite, d.motif, (select min(x.salon) from prive.preuves x where x.dossier = d.id), (select count(*) from prive.preuves x where x.dossier = d.id), d.pieces_initiales,
    coalesce((select p.pseudo from public.profils p where p.id = d.ouvert_par), prive.ancien(d.ouvert_par)), d.ouvert_le, d.expire_le, j.reference, j.posee_le, prive.obstacle_effacement(d.id),
    -- Fin des trois jours de protection après une levée. Vide si rien ne bloque, ou si la date dépend d'une décision à venir
    case when j.id is null then (select max(k.levee_le) + interval '3 days' from prive.preservations_judiciaires k where k.dossier = d.id and k.levee_le > now() - interval '3 days') end,
    (select count(*) from prive.reexamens r where r.dossier = d.id), d.expire_le - interval '30 days', d.conserve_depuis
  from prive.dossiers_preuves d left join prive.preservations_judiciaires j on j.dossier = d.id and j.levee_le is null where d.expire_le > now() or prive.obstacle_effacement(d.id) is not null order by d.expire_le; end $$;
drop function if exists public.consulter_preuve(bigint, text);
create function public.consulter_preuve(p_id bigint, p_motif text) returns table (nature text, salon text, auteur text, texte text, ecrit_le timestamptz, signale_le timestamptz, source text, intacte boolean, aussi bigint[]) language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); if length(trim(coalesce(p_motif, ''))) < 5 then raise exception 'Indiquez le motif de la consultation : 5 caractères au moins'; end if;
  -- Échéance dépassée sous préservation : gardé, mais illisible tant que le réexamen n'est pas fait
  if exists (select 1 from prive.dossiers_preuves d where d.id = p_id and d.expire_le <= now()) and prive.obstacle_effacement(p_id) is not null then raise exception 'Échéance dépassée : réexaminez d''abord ce dossier'; end if;
  perform prive.exiger(exists (select 1 from prive.dossiers_preuves d where d.id = p_id and d.expire_le > now()));
  perform prive.noter('administration', 'preuve consultée', null, 'dossier ' || p_id || ' : ' || left(p_motif, 150));
  return query select x.nature, x.salon, coalesce((select p.pseudo from public.profils p where p.id = x.auteur_ref), prive.ancien(x.auteur_ref)), x.texte, x.ecrit_le, x.signale_le, x.source, x.empreinte = prive.empreinte_preuve(x),
    (select array_agg(distinct y.dossier order by y.dossier) from prive.preuves y where y.message = x.message and y.dossier <> x.dossier) from prive.preuves x where x.dossier = p_id order by x.ecrit_le nulls first, x.message, x.id; end $$;
drop function if exists public.lister_signalements();
create function public.lister_signalements() returns table (id bigint, auteur_id uuid, auteur text, par text, salon text, texte text, motif text, cree_le timestamptz, message_le timestamptz, urgent boolean, dossier bigint)
language plpgsql stable security definer set search_path = '' as $$ begin perform prive.exiger(prive.est_moderateur());
  return query select s.id, s.auteur_id, coalesce(a.pseudo, prive.ancien(s.auteur_ref)), coalesce(b.pseudo, prive.ancien(s.par_ref)), s.salon, s.texte, s.motif, s.cree_le, s.message_le, s.motif in ('patient','operationnel'),
    case when prive.est_admin() then (select d.id from prive.dossiers_preuves d where d.message_ref = s.message_ref) end
  from prive.signalements s left join public.profils a on a.id = s.auteur_id left join public.profils b on b.id = s.par where s.decision is null order by s.motif in ('patient','operationnel') desc, s.cree_le; end $$;

------------------------------------------------------------------ C. Domaines de messagerie
alter table prive.domaines add column if not exists service text, add column if not exists source text, add column if not exists verifie_le date;
create or replace function prive.ajouter_domaine(p_domaine text, p_service text, p_source text, p_verifie_le date) returns text language plpgsql security definer set search_path = '' as $$
declare d text := lower(trim(coalesce(p_domaine, ''))); neuf boolean; begin
  if d !~ '^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$' or length(d) > 253 then raise exception 'Domaine invalide'; end if;
  if d ~ '^((gmail|googlemail|outlook|hotmail|live|msn|yahoo|ymail|icloud|me|aol|gmx|proton|protonmail|pm|orange|wanadoo|free|sfr|neuf|bbox|laposte|numericable)\.[a-z.]+)$' then raise exception 'Messagerie grand public'; end if;
  if length(trim(coalesce(p_service, ''))) not between 3 and 120 then raise exception 'Indiquez le service : entre 3 et 120 caractères'; end if;
  if coalesce(trim(p_source), '') !~* '^https://[^\s/]+\.[^\s]+$' or length(p_source) > 500 then raise exception 'Indiquez l''adresse de la page qui montre ce domaine, en https://'; end if;
  if p_verifie_le is null or p_verifie_le > prive.jour() or p_verifie_le < prive.jour() - 730 then raise exception 'Date de vérification manquante, à venir ou trop ancienne'; end if;
  neuf := not exists (select 1 from prive.domaines where domaine = d);
  insert into prive.domaines (domaine, ajoute_par, service, source, verifie_le) values (d, auth.uid(), trim(p_service), trim(p_source), p_verifie_le) on conflict (domaine) do update set service = excluded.service, source = excluded.source, verifie_le = excluded.verifie_le;
  return case when neuf then 'ajouté' else 'mis à jour' end; end $$;
drop function if exists public.approuver_domaine(text);
create or replace function public.approuver_domaine(p_domaine text, p_service text, p_source text, p_verifie_le date) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); perform prive.ajouter_domaine(p_domaine, p_service, p_source, p_verifie_le); perform prive.noter('administration', 'domaine approuvé', null, lower(trim(p_domaine))); end $$;
-- Une ligne refusée n'empêche pas les autres. Rien n'est complété ni deviné
create or replace function public.importer_domaines(p_lignes jsonb) returns table (domaine text, resultat text, accepte boolean) language plpgsql security definer set search_path = '' as $$
declare l jsonb; n int := 0; begin perform prive.exiger(prive.est_admin()); if jsonb_typeof(p_lignes) is distinct from 'array' or jsonb_array_length(p_lignes) not between 1 and 300 then raise exception 'Entre 1 et 300 lignes par importation'; end if;
  for l in select value from jsonb_array_elements(p_lignes) loop domaine := left(coalesce(l ->> 'domaine', ''), 253);
    begin resultat := prive.ajouter_domaine(l ->> 'domaine', l ->> 'service', l ->> 'source', (l ->> 'verifie_le')::date); accepte := true; n := n + 1;
    exception when raise_exception then resultat := sqlerrm; accepte := false; when data_exception then resultat := 'Date de vérification invalide'; accepte := false; end; return next; end loop;
  perform prive.noter('administration', 'domaines importés', null, n || ' sur ' || jsonb_array_length(p_lignes)); end $$;
drop function if exists public.lister_domaines();
create function public.lister_domaines() returns table (domaine text, service text, source text, verifie_le date, ajoute_le timestamptz) language plpgsql stable security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); return query select d.domaine, d.service, d.source, d.verifie_le, d.ajoute_le from prive.domaines d order by d.source is not null, 1; end $$;

------------------------------------------------------------------ D. Archive des textes
alter table prive.chartes add column if not exists charte text, add column if not exists confidentialite text;
alter table prive.chartes drop constraint if exists texte_conforme; alter table prive.chartes add constraint texte_conforme check (num_nulls(charte, confidentialite) = 2 or (num_nulls(charte, confidentialite) = 0 and empreinte = encode(sha256(convert_to(charte || confidentialite, 'UTF8')), 'hex')));
drop function if exists prive.publier_charte(int, text);
create or replace function prive.publier_charte(p_version int, p_charte text, p_confidentialite text) returns void language plpgsql security definer set search_path = '' as $$
declare c text := replace(p_charte, chr(13), ''); d text := replace(p_confidentialite, chr(13), ''); -- fins de ligne de l'éditeur Windows : l'empreinte reste celle du fichier publié
begin if p_version is distinct from prive.charte_en_vigueur() + 1 then raise exception 'La prochaine version est la %', prive.charte_en_vigueur() + 1; end if;
  if length(coalesce(c, '')) < 500 or length(coalesce(d, '')) < 500 then raise exception 'Fournissez le texte complet de la charte et de la politique de confidentialité'; end if;
  insert into prive.chartes (version, empreinte, charte, confidentialite) values (p_version, encode(sha256(convert_to(c || d, 'UTF8')), 'hex'), c, d);
  perform prive.noter('administration', 'charte publiée', null, 'version ' || p_version); perform prive.diffuser('{}'::jsonb, 'arret', 'caserne'); end $$;
create or replace function prive.figer_charte() returns trigger language plpgsql set search_path = '' as $$
begin if tg_op = 'DELETE' or old.charte is not null or new.version <> old.version or new.empreinte <> old.empreinte then raise exception 'Une version publiée ne se modifie pas'; end if; return new; end $$;
create or replace trigger figer before update or delete on prive.chartes for each row execute function prive.figer_charte();
-- L'éditeur SQL ouvert sous Windows ajoute un retour chariot invisible à chaque fin de ligne. Il est retiré ici, car le texte publié n'en contient aucun.
-- Les empreintes déjà enregistrées ne changent pas, et le contrôle « texte_conforme » reste actif : tout autre écart, même d'un signe, annule l'installation.
update prive.chartes set charte = replace($texte$<!DOCTYPE html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Charte de La Caserne, La Caserne</title>
<meta name="referrer" content="no-referrer">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'self'; font-src 'self'; img-src 'self'; base-uri 'none'; form-action 'none'">
<meta name="robots" content="noindex, nofollow">
<link rel="icon" href="logo.webp">
<link rel="stylesheet" href="caserne.css">
</head>
<body class="texte-legal">
<header class="rideau-page"><a href="./"><img src="logo.webp" alt="" width="40" height="40"><span>La Caserne</span></a></header>
<main>
<h1>Charte de La Caserne</h1>
<p class="version">Version 1, projet du 29 décembre 2026. En attente de validation juridique.</p>
<p>La Caserne est un espace de discussion privé entre personnels de santé des services d’incendie et de secours. Elle est indépendante : ce n’est pas un service des SDIS, de la BSPP, du BMPM ni du ministère de l’Intérieur. En acceptant cette charte, vous acceptez ses règles.</p>
<h2>1. Qui peut entrer</h2>
<p>Les médecins, infirmiers, pharmaciens, vétérinaires, psychologues et autres professionnels de santé d’un service d’incendie et de secours, volontaires, professionnels ou militaires. L’accès se fait sur invitation, après vérification par une personne habilitée. Un seul compte par personne, jamais prêté.</p>
<h2>2. Ce qui ne s’écrit jamais ici</h2>
<ul>
<li><b>Aucune information permettant de reconnaître un patient ou une victime</b> : nom, âge précis avec un lieu, date et commune d’une intervention, détail rare, photo. Le secret professionnel s’applique ici comme ailleurs, y compris entre soignants.</li>
<li><b>Aucune information opérationnelle</b> : intervention en cours, position, effectif, moyens engagés, procédure à diffusion restreinte, faille de sécurité.</li>
<li><b>Aucune demande d’avis pour un patient réel.</b> La Caserne n’est ni un outil de régulation, ni une téléconsultation, ni un dossier médical.</li>
<li>Aucune donnée personnelle sur un tiers ou un collègue.</li>
</ul>
<h2>3. Le ton de la maison</h2>
<p>Le respect, quels que soient la profession, le grade, le statut ou l’ancienneté. Sont interdits les injures, le harcèlement, les menaces, les propos discriminatoires, la publicité, le démarchage et tout contenu illégal. Les échanges confraternels ne remplacent ni un protocole, ni une décision médicale, ni votre hiérarchie.</p>
<h2>4. Votre pseudonyme et vos devoirs</h2>
<p>Votre pseudonyme protège votre vie privée, pas votre responsabilité : vous répondez de ce que vous écrivez. Vos obligations de discrétion, de réserve et de secret professionnel restent entières. Ne copiez pas et ne publiez pas ailleurs les messages des autres membres.</p>
<h2>5. Signaler et modérer</h2>
<ul>
<li>Chaque membre peut signaler un message. Signalé pour « patient identifiable » ou « information opérationnelle », il est masqué aussitôt, puis examiné par une personne.</li>
<li>L’équipe peut supprimer un message, suspendre un compte pour une durée donnée ou le bannir, selon la gravité. Aucune décision n’est automatique, à l’exception de ce masquage immédiat.</li>
<li>Le motif d’une suspension ou d’un bannissement est affiché à la personne concernée. Elle peut contester en écrivant à <b>contact@sssm.fr</b>.</li>
<li>Un modérateur n’examine jamais un signalement qui le vise.</li>
<li>Les menaces contre la vie ou la sécurité d’une personne peuvent être transmises aux autorités.</li>
</ul>
<h2>6. Ce que deviennent les messages</h2>
<p>Ils s’effacent après sept jours. Un message signalé peut être conservé plus longtemps, dans les conditions décrites par la <a href="confidentialite.html">politique de confidentialité</a>.</p>
<h2>7. Une bêta</h2>
<p>Le service est gratuit, en test, et peut être interrompu à tout moment, en particulier pour des raisons de sécurité. Ne l’utilisez jamais pour une urgence : composez le 15, le 18 ou le 112.</p>
<h2>8. Partir</h2>
<p>Vous pouvez supprimer votre compte à tout moment, depuis « Mon compte ». L’effet est immédiat.</p>
<h2>9. Quand la charte change</h2>
<p>Chaque version porte un numéro et une date. À chaque changement, votre accord est demandé de nouveau avant d’entrer dans les salons. Vous pouvez refuser et supprimer votre compte. La version acceptée et sa date sont enregistrées.</p>
<nav class="voisins" aria-label="Autres textes"><a href="charte.html">Charte</a><a href="confidentialite.html">Politique de confidentialité</a><a href="mentions-legales.html">Mentions légales</a><a href="./">Revenir à La Caserne</a></nav>
</main>
</body>
</html>
$texte$, chr(13), ''), confidentialite = replace($texte$<!DOCTYPE html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Politique de confidentialité, La Caserne</title>
<meta name="referrer" content="no-referrer">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'self'; font-src 'self'; img-src 'self'; base-uri 'none'; form-action 'none'">
<meta name="robots" content="noindex, nofollow">
<link rel="icon" href="logo.webp">
<link rel="stylesheet" href="caserne.css">
</head>
<body class="texte-legal">
<header class="rideau-page"><a href="./"><img src="logo.webp" alt="" width="40" height="40"><span>La Caserne</span></a></header>
<main>
<h1>Politique de confidentialité</h1>
<p class="version">Version 1, projet du 29 décembre 2026. En attente de validation juridique.</p>
<p>L’essentiel : vos messages s’effacent après sept jours, votre carte professionnelle dès la décision, et rien n’est vendu ni utilisé pour de la publicité.</p>
<h2>1. Qui est responsable de vos données</h2>
<p><mark>[À compléter : nom ou dénomination du responsable de traitement, adresse]</mark>. Contact : <b>contact@sssm.fr</b>. <mark>[À compléter : délégué à la protection des données, ou mention « aucun délégué n’a été désigné »]</mark></p>
<h2>2. Ce que nous enregistrons, pourquoi, et combien de temps</h2>
<div class="tableau" tabindex="0"><table>
<thead><tr><th>Donnée</th><th>Pourquoi</th><th>Fondement proposé</th><th>Durée</th></tr></thead>
<tbody>
<tr><td>Adresse e-mail et mot de passe chiffré</td><td>Vous connecter</td><td>Contrat (charte)</td><td>Jusqu’à la suppression du compte</td></tr>
<tr><td>Pseudonyme, profession, statut, département facultatif</td><td>Vous présenter aux autres membres. Le département n’est jamais montré quand vous êtes « De garde »</td><td>Contrat</td><td>Jusqu’à la suppression du compte</td></tr>
<tr><td>Photo de la carte professionnelle, après masquage par vos soins</td><td>Vérifier votre appartenance</td><td>Intérêt légitime : réserver l’espace aux professionnels</td><td>Illisible dès la décision, effacée dans les minutes qui suivent. Sept jours au plus sans décision</td></tr>
<tr><td>Adresse institutionnelle, si vous choisissez ce mode</td><td>Vous envoyer un code</td><td>Intérêt légitime</td><td>L’adresse n’est pas gardée. Restent le domaine, le temps de la demande, et une empreinte chiffrée contre les doublons, jusqu’à votre départ ; sans limite fixée à ce jour en cas de bannissement</td></tr>
<tr><td>Messages</td><td>Faire vivre les salons</td><td>Contrat</td><td>Sept jours, ou jusqu’à la suppression du compte</td></tr>
<tr><td>Signalements, avec copie du message</td><td>Protéger les membres et les patients</td><td>Intérêt légitime</td><td>30 jours s’ils sont classés sans suite, six mois sinon</td></tr>
<tr><td>Dossiers de preuves : message signalé et dix messages voisins au plus</td><td>Établir un incident grave ou répondre à une autorité</td><td>Intérêt légitime ou obligation légale</td><td>90 jours en général, 180 au plus sans réexamen, un an au total. Au-delà, seulement sur demande d’une autorité</td></tr>
<tr><td>Traces de connexion, avec l’adresse e-mail et parfois l’adresse IP</td><td>Détecter les intrusions</td><td>Intérêt légitime <mark>[À compléter : ou obligation légale, selon l’avis du juriste]</mark></td><td>Six mois, 30 jours pour les renouvellements de session</td></tr>
<tr><td>Journal des décisions de l’équipe</td><td>Contrôler la modération</td><td>Intérêt légitime</td><td>Un an</td></tr>
<tr><td>Jours de présence : une ligne par jour, sans heure ni contenu</td><td>Compter les membres actifs</td><td>Intérêt légitime</td><td>61 jours, puis totaux anonymes</td></tr>
<tr><td>Version de la charte acceptée et date</td><td>Prouver votre accord</td><td>Intérêt légitime</td><td>Jusqu’à la suppression du compte</td></tr>
</tbody></table></div>
<h2>3. Qui peut les voir</h2>
<ul>
<li>Les membres vérifiés voient votre pseudonyme, votre profession, votre présence et vos messages. Jamais votre e-mail, votre nom ou vos justificatifs.</li>
<li>Deux personnes habilitées au plus peuvent ouvrir une carte professionnelle. Chaque ouverture est inscrite au journal.</li>
<li>Seuls les administrateurs, avec double authentification, consultent les dossiers de preuves. Chaque lecture est motivée et inscrite.</li>
<li>L’administrateur technique peut accéder à la base de données pour la maintenance et la sécurité.</li>
<li>Une autorité, uniquement si la loi l’exige.</li>
</ul>
<h2>4. Nos prestataires</h2>
<ul>
<li><b>Supabase</b> : base de données, comptes et photos, hébergés à Paris. Société américaine.</li>
<li><b>Brevo</b> : envoi des e-mails. Société française.</li>
<li><b>Cloudflare Turnstile</b> : protection contre les robots. Chargé seulement quand vous remplissez un formulaire. Société américaine.</li>
<li><b>GitHub Pages</b> (Netlify pendant les essais) : hébergement des pages, sans aucune donnée de membre. Sociétés américaines, qui reçoivent l’adresse IP de tout visiteur.</li>
</ul>
<p><mark>[À compléter : garanties encadrant les transferts hors de l’Union européenne, après signature des contrats de sous-traitance]</mark></p>
<h2>5. Sur votre appareil</h2>
<p>Aucun cookie publicitaire ni de mesure d’audience. La page garde sur votre appareil votre session, votre choix de mode clair ou sombre et vos préférences de notification. La session disparaît à la fermeture de l’onglet, sauf si vous cochez « Rester connecté ».</p>
<h2>6. Quand vous supprimez votre compte</h2>
<p>Votre profil, vos messages et votre demande sont effacés aussitôt. Restent, jusqu’à la fin de leur durée, les signalements et dossiers de preuves qui vous concernent, sans votre pseudonyme, ainsi que les traces de connexion et le journal. <mark>[À compléter : durée de vie des copies de sauvegarde]</mark></p>
<h2>7. Vos droits</h2>
<p>Vous pouvez demander l’accès à vos données, leur rectification, leur effacement, la limitation de leur usage ou leur copie, et vous opposer aux usages fondés sur l’intérêt légitime. Écrivez à <b>contact@sssm.fr</b> depuis l’adresse de votre compte : nous répondons sous un mois. Vous pouvez aussi saisir la CNIL, sur <b>cnil.fr</b>.</p>
<h2>8. Aucune décision automatique</h2>
<p>Une personne examine chaque inscription, chaque signalement et chaque sanction. Seul le masquage provisoire d’un message signalé est immédiat.</p>
<nav class="voisins" aria-label="Autres textes"><a href="charte.html">Charte</a><a href="confidentialite.html">Politique de confidentialité</a><a href="mentions-legales.html">Mentions légales</a><a href="./">Revenir à La Caserne</a></nav>
</main>
</body>
</html>
$texte$, chr(13), '') where version = 1 and charte is null;
update prive.chartes set charte = replace($texte$<!DOCTYPE html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Charte de La Caserne, La Caserne</title>
<meta name="referrer" content="no-referrer">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'self'; font-src 'self'; img-src 'self'; base-uri 'none'; form-action 'none'">
<meta name="robots" content="noindex, nofollow">
<link rel="icon" href="logo.webp">
<link rel="stylesheet" href="caserne.css">
</head>
<body class="texte-legal">
<header class="rideau-page"><a href="./"><img src="logo.webp" alt="" width="40" height="40"><span>La Caserne</span></a></header>
<main>
<h1>Charte de La Caserne</h1>
<p class="version">Version 2, projet du 29 décembre 2026. En attente de validation juridique.</p>
<p>La Caserne est un espace de discussion privé entre personnels de santé des services d’incendie et de secours. Elle est indépendante : ce n’est pas un service des SDIS, de la BSPP, du BMPM ni du ministère de l’Intérieur. En acceptant cette charte, vous acceptez ses règles.</p>
<h2>1. Qui peut entrer</h2>
<p>Les médecins, infirmiers, pharmaciens, vétérinaires, psychologues et autres professionnels de santé d’un service d’incendie et de secours, volontaires, professionnels ou militaires. L’accès se fait sur invitation, après vérification par une personne habilitée. Un seul compte par personne, jamais prêté.</p>
<h2>2. Ce qui ne s’écrit jamais ici</h2>
<ul>
<li><b>Aucune information permettant de reconnaître un patient ou une victime</b> : nom, âge précis avec un lieu, date et commune d’une intervention, détail rare, photo. Le secret professionnel s’applique ici comme ailleurs, y compris entre soignants.</li>
<li><b>Aucune information opérationnelle</b> : intervention en cours, position, effectif, moyens engagés, procédure à diffusion restreinte, faille de sécurité.</li>
<li><b>Aucune demande d’avis pour un patient réel.</b> La Caserne n’est ni un outil de régulation, ni une téléconsultation, ni un dossier médical.</li>
<li>Aucune donnée personnelle sur un tiers ou un collègue.</li>
</ul>
<h2>3. Le ton de la maison</h2>
<p>Le respect, quels que soient la profession, le grade, le statut ou l’ancienneté. Sont interdits les injures, le harcèlement, les menaces, les propos discriminatoires, la publicité, le démarchage et tout contenu illégal. Les échanges confraternels ne remplacent ni un protocole, ni une décision médicale, ni votre hiérarchie.</p>
<h2>4. Votre pseudonyme et vos devoirs</h2>
<p>Votre pseudonyme protège votre vie privée, pas votre responsabilité : vous répondez de ce que vous écrivez. Vos obligations de discrétion, de réserve et de secret professionnel restent entières. Ne copiez pas et ne publiez pas ailleurs les messages des autres membres.</p>
<h2>5. Signaler et modérer</h2>
<ul>
<li>Chaque membre peut signaler un message. Signalé pour « patient identifiable » ou « information opérationnelle », il est masqué aussitôt, puis examiné par une personne.</li>
<li>L’équipe peut supprimer un message, suspendre un compte pour une durée donnée ou le bannir, selon la gravité. Aucune décision n’est automatique, à l’exception de ce masquage immédiat.</li>
<li><b>Chaque décision vous est notifiée</b> : message masqué, supprimé ou rétabli, suspension, bannissement. L’avis indique la nature de la décision, son motif et l’article de la charte concerné, puis comment contester. Il se lit dans « Mon compte ». Un e-mail est aussi envoyé pour les décisions sur votre accès et pour les messages supprimés.</li>
<li>L’identité de la personne qui a signalé n’est jamais communiquée à l’auteur du message.</li>
<li>Pour contester, écrivez à <b>contact@sssm.fr</b> avec la référence de l’avis.</li>
<li>Un modérateur suspend pour sept jours au plus. Au-delà, un administrateur décide.</li>
<li>Un modérateur n’examine jamais un signalement qui le vise.</li>
<li>Les menaces contre la vie ou la sécurité d’une personne peuvent être transmises aux autorités.</li>
</ul>
<h2>6. Ce que deviennent les messages</h2>
<p>Ils s’effacent après sept jours. Un message signalé peut être conservé plus longtemps, dans les conditions décrites par la <a href="confidentialite.html">politique de confidentialité</a>.</p>
<h2>7. Une bêta</h2>
<p>Le service est gratuit, en test, et peut être interrompu à tout moment, en particulier pour des raisons de sécurité. Ne l’utilisez jamais pour une urgence : composez le 15, le 18 ou le 112.</p>
<h2>8. Partir</h2>
<p>Vous pouvez supprimer votre compte à tout moment, depuis « Mon compte ». L’effet est immédiat.</p>
<h2>9. Quand la charte change</h2>
<p>Chaque version porte un numéro et une date. À chaque changement, votre accord est demandé de nouveau avant d’entrer dans les salons. Vous pouvez refuser et supprimer votre compte. La version acceptée et sa date sont enregistrées.</p>
<nav class="voisins" aria-label="Autres textes"><a href="charte.html">Charte</a><a href="confidentialite.html">Politique de confidentialité</a><a href="mentions-legales.html">Mentions légales</a><a href="./">Revenir à La Caserne</a></nav>
</main>
</body>
</html>
$texte$, chr(13), ''), confidentialite = replace($texte$<!DOCTYPE html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Politique de confidentialité, La Caserne</title>
<meta name="referrer" content="no-referrer">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'self'; font-src 'self'; img-src 'self'; base-uri 'none'; form-action 'none'">
<meta name="robots" content="noindex, nofollow">
<link rel="icon" href="logo.webp">
<link rel="stylesheet" href="caserne.css">
</head>
<body class="texte-legal">
<header class="rideau-page"><a href="./"><img src="logo.webp" alt="" width="40" height="40"><span>La Caserne</span></a></header>
<main>
<h1>Politique de confidentialité</h1>
<p class="version">Version 2, projet du 29 décembre 2026. En attente de validation juridique.</p>
<p>L’essentiel : vos messages s’effacent après sept jours, votre carte professionnelle dès la décision, et rien n’est vendu ni utilisé pour de la publicité.</p>
<h2>1. Qui est responsable de vos données</h2>
<p>SSSM.FR et La Caserne sont édités à titre personnel et non commercial par une personne physique, qui est aussi responsable de vos données. <mark>[À compléter après validation juridique : nom et prénom, puis adresse de correspondance si elle est jugée nécessaire]</mark> Contact : <b>contact@sssm.fr</b>. <mark>[À compléter : délégué à la protection des données, ou mention « aucun délégué n’a été désigné »]</mark></p>
<h2>2. Ce que nous enregistrons, pourquoi, et combien de temps</h2>
<div class="tableau" tabindex="0"><table>
<thead><tr><th>Donnée</th><th>Pourquoi</th><th>Fondement proposé</th><th>Durée</th></tr></thead>
<tbody>
<tr><td>Adresse e-mail et mot de passe chiffré</td><td>Vous connecter</td><td>Contrat (charte)</td><td>Jusqu’à la suppression du compte</td></tr>
<tr><td>Pseudonyme, profession, statut, département facultatif</td><td>Vous présenter aux autres membres. Le département n’est jamais montré quand vous êtes « De garde »</td><td>Contrat</td><td>Jusqu’à la suppression du compte</td></tr>
<tr><td>Photo de la carte professionnelle, après masquage par vos soins</td><td>Vérifier votre appartenance</td><td>Intérêt légitime : réserver l’espace aux professionnels</td><td>Illisible dès la décision, effacée dans les minutes qui suivent. Sept jours au plus sans décision</td></tr>
<tr><td>Adresse institutionnelle, si vous choisissez ce mode</td><td>Vous envoyer un code</td><td>Intérêt légitime</td><td>L’adresse n’est pas gardée. Restent le domaine, le temps de la demande, et une empreinte chiffrée contre les doublons, jusqu’à votre départ ; sans limite fixée à ce jour en cas de bannissement</td></tr>
<tr><td>Messages</td><td>Faire vivre les salons</td><td>Contrat</td><td>Sept jours, ou jusqu’à la suppression du compte</td></tr>
<tr><td>Signalements, avec copie du message</td><td>Protéger les membres et les patients</td><td>Intérêt légitime</td><td>30 jours s’ils sont classés sans suite, six mois sinon</td></tr>
<tr><td>Dossiers de preuves : message signalé et dix messages voisins au plus</td><td>Établir un incident grave ou répondre à une autorité</td><td>Intérêt légitime ou obligation légale</td><td>90 jours en général, 180 au plus sans réexamen, un an au total. Au-delà, seulement sur demande d’une autorité</td></tr>
<tr><td>Traces de connexion, avec l’adresse e-mail et parfois l’adresse IP</td><td>Détecter les intrusions</td><td>Intérêt légitime <mark>[À compléter : ou obligation légale, selon l’avis du juriste]</mark></td><td>Six mois, 30 jours pour les renouvellements de session</td></tr>
<tr><td>Avis de modération : nature, motif, salon, date. Sans le texte du message</td><td>Vous informer d’une décision et permettre de la contester</td><td>Intérêt légitime, ou obligation légale si le règlement européen sur les services numériques s’applique</td><td>Six mois, ou jusqu’à la suppression du compte</td></tr>
<tr><td>Journal des décisions de l’équipe</td><td>Contrôler la modération</td><td>Intérêt légitime</td><td>Un an</td></tr>
<tr><td>Jours de présence : une ligne par jour, sans heure ni contenu</td><td>Compter les membres actifs</td><td>Intérêt légitime</td><td>61 jours, puis totaux anonymes</td></tr>
<tr><td>Version de la charte acceptée et date</td><td>Prouver votre accord</td><td>Intérêt légitime</td><td>Jusqu’à la suppression du compte</td></tr>
</tbody></table></div>
<h2>3. Qui peut les voir</h2>
<ul>
<li>Les membres vérifiés voient votre pseudonyme, votre profession, votre présence et vos messages. Jamais votre e-mail, votre nom ou vos justificatifs.</li>
<li>Deux personnes habilitées au plus peuvent ouvrir une carte professionnelle. Chaque ouverture est inscrite au journal.</li>
<li>Seuls les administrateurs, avec double authentification, consultent les dossiers de preuves. Chaque lecture est motivée et inscrite.</li>
<li>L’administrateur technique peut accéder à la base de données pour la maintenance et la sécurité.</li>
<li>Une autorité, uniquement si la loi l’exige.</li>
</ul>
<h2>4. Nos prestataires</h2>
<ul>
<li><b>Supabase</b> : base de données, comptes et photos, hébergés à Paris. Société américaine.</li>
<li><b>Brevo</b> : envoi des e-mails. Société française.</li>
<li><b>Cloudflare Turnstile</b> : protection contre les robots. Chargé seulement quand vous remplissez un formulaire. Société américaine.</li>
<li><b>GitHub Pages</b> (Netlify pendant les essais) : hébergement des pages, sans aucune donnée de membre. Sociétés américaines, qui reçoivent l’adresse IP de tout visiteur.</li>
</ul>
<p><mark>[À compléter : garanties encadrant les transferts hors de l’Union européenne, après signature des contrats de sous-traitance]</mark></p>
<h2>5. Sur votre appareil</h2>
<p>Aucun cookie publicitaire ni de mesure d’audience. La page garde sur votre appareil votre session, votre choix de mode clair ou sombre et vos préférences de notification. La session disparaît à la fermeture de l’onglet, sauf si vous cochez « Rester connecté ».</p>
<h2>6. Quand vous supprimez votre compte</h2>
<p>Votre profil, vos messages et votre demande sont effacés aussitôt. Restent, jusqu’à la fin de leur durée, les signalements et dossiers de preuves qui vous concernent, sans votre pseudonyme, ainsi que les traces de connexion et le journal. <mark>[À compléter : durée de vie des copies de sauvegarde]</mark></p>
<h2>7. Vos droits</h2>
<p>Vous pouvez demander l’accès à vos données, leur rectification, leur effacement, la limitation de leur usage ou leur copie, et vous opposer aux usages fondés sur l’intérêt légitime. Écrivez à <b>contact@sssm.fr</b> depuis l’adresse de votre compte : nous répondons sous un mois. Vous pouvez aussi saisir la CNIL, sur <b>cnil.fr</b>.</p>
<h2>8. Aucune décision automatique</h2>
<p>Une personne examine chaque inscription, chaque signalement et chaque sanction. Seul le masquage provisoire d’un message signalé est immédiat.</p>
<nav class="voisins" aria-label="Autres textes"><a href="charte.html">Charte</a><a href="confidentialite.html">Politique de confidentialité</a><a href="mentions-legales.html">Mentions légales</a><a href="./">Revenir à La Caserne</a></nav>
</main>
</body>
</html>
$texte$, chr(13), '') where version = 2 and charte is null;
insert into prive.chartes (version, empreinte, charte, confidentialite) values (3, 'd07eb8695277191f43e173733e1260b75bcef295f876b9e63d0111f7f2b5f3fd', replace($texte$<!DOCTYPE html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Charte de La Caserne, La Caserne</title>
<meta name="referrer" content="no-referrer">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'self'; font-src 'self'; img-src 'self'; base-uri 'none'; form-action 'none'">
<meta name="robots" content="noindex, nofollow">
<link rel="icon" href="logo.webp">
<link rel="stylesheet" href="caserne.css">
</head>
<body class="texte-legal">
<header class="rideau-page"><a href="./"><img src="logo.webp" alt="" width="40" height="40"><span>La Caserne</span></a></header>
<main>
<h1>Charte de La Caserne</h1>
<p class="version">Version 3, projet du 29 décembre 2026. En attente de validation juridique.</p>
<p>La Caserne est un espace de discussion privé entre personnels de santé des services d’incendie et de secours. Elle est indépendante : ce n’est pas un service des SDIS, de la BSPP, du BMPM ni du ministère de l’Intérieur. En acceptant cette charte, vous acceptez ses règles.</p>
<h2>1. Qui peut entrer</h2>
<p>Les médecins, infirmiers, pharmaciens, vétérinaires, psychologues et autres professionnels de santé d’un service d’incendie et de secours, volontaires, professionnels ou militaires. L’accès se fait sur invitation. Chacun présente un justificatif professionnel, ou le parrainage d’un membre vérifié qui le connaît personnellement. Une personne habilitée décide toujours : aucune admission n’est automatique.</p>
<p>Une adresse e-mail professionnelle peut compléter un dossier. Elle ne suffit jamais : elle ne prouve ni la profession, ni l’appartenance au personnel de santé. Un seul compte par personne, jamais prêté. Un parrain qui atteste à la légère engage sa propre place ici.</p>
<h2>2. Ce qui ne s’écrit jamais ici</h2>
<ul>
<li><b>Aucune information permettant de reconnaître un patient ou une victime</b> : nom, âge précis avec un lieu, date et commune d’une intervention, détail rare, photo. Le secret professionnel s’applique ici comme ailleurs, y compris entre soignants.</li>
<li><b>Aucune information opérationnelle</b> : intervention en cours, position, effectif, moyens engagés, procédure à diffusion restreinte, faille de sécurité.</li>
<li><b>Aucune demande d’avis pour un patient réel.</b> La Caserne n’est ni un outil de régulation, ni une téléconsultation, ni un dossier médical.</li>
<li>Aucune donnée personnelle sur un tiers ou un collègue.</li>
</ul>
<h2>3. Le ton de la maison</h2>
<p>Le respect, quels que soient la profession, le grade, le statut ou l’ancienneté. Sont interdits les injures, le harcèlement, les menaces, les propos discriminatoires, la publicité, le démarchage et tout contenu illégal. Les échanges confraternels ne remplacent ni un protocole, ni une décision médicale, ni votre hiérarchie.</p>
<h2>4. Votre pseudonyme et vos devoirs</h2>
<p>Votre pseudonyme protège votre vie privée, pas votre responsabilité : vous répondez de ce que vous écrivez. Vos obligations de discrétion, de réserve et de secret professionnel restent entières. Ne copiez pas et ne publiez pas ailleurs les messages des autres membres.</p>
<h2>5. Signaler et modérer</h2>
<ul>
<li>Chaque membre peut signaler un message. Signalé pour « patient identifiable » ou « information opérationnelle », il est masqué aussitôt, puis examiné par une personne.</li>
<li>L’équipe peut supprimer un message, suspendre un compte pour une durée donnée ou le bannir, selon la gravité. Aucune décision n’est automatique, à l’exception de ce masquage immédiat.</li>
<li><b>Chaque décision vous est notifiée</b> : message masqué, supprimé ou rétabli, suspension, bannissement. L’avis indique la nature de la décision, son motif et l’article de la charte concerné, puis comment contester. Il se lit dans « Mon compte ». Un e-mail est aussi envoyé pour les décisions sur votre accès et pour les messages supprimés.</li>
<li>L’identité de la personne qui a signalé n’est jamais communiquée à l’auteur du message.</li>
<li>Pour contester, écrivez à <b>contact@sssm.fr</b> avec la référence de l’avis.</li>
<li>Un modérateur suspend pour sept jours au plus. Au-delà, un administrateur décide.</li>
<li>Un modérateur n’examine jamais un signalement qui le vise.</li>
<li>Les menaces contre la vie ou la sécurité d’une personne peuvent être transmises aux autorités.</li>
</ul>
<h2>6. Ce que deviennent les messages</h2>
<p>Ils s’effacent après sept jours. Un message signalé peut être conservé plus longtemps, dans les conditions décrites par la <a href="confidentialite.html">politique de confidentialité</a>.</p>
<h2>7. Une bêta</h2>
<p>Le service est gratuit, en test, et peut être interrompu à tout moment, en particulier pour des raisons de sécurité. Ne l’utilisez jamais pour une urgence : composez le 15, le 18 ou le 112.</p>
<h2>8. Partir</h2>
<p>Vous pouvez supprimer votre compte à tout moment, depuis « Mon compte ». L’effet est immédiat.</p>
<h2>9. Quand la charte change</h2>
<p>Chaque version porte un numéro et une date. À chaque changement, votre accord est demandé de nouveau avant d’entrer dans les salons. Vous pouvez refuser et supprimer votre compte. La version acceptée et sa date sont enregistrées, et le texte exact de chaque version est archivé.</p>
<p>Accepter la charte ne vaut pas consentement à l’usage de vos données. La <a href="confidentialite.html">politique de confidentialité</a> vous informe : elle ne se signe pas, et vos droits ne dépendent pas de votre accord sur cette charte.</p>
<nav class="voisins" aria-label="Autres textes"><a href="charte.html">Charte</a><a href="confidentialite.html">Politique de confidentialité</a><a href="mentions-legales.html">Mentions légales</a><a href="./">Revenir à La Caserne</a></nav>
</main>
</body>
</html>
$texte$, chr(13), ''), replace($texte$<!DOCTYPE html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Politique de confidentialité, La Caserne</title>
<meta name="referrer" content="no-referrer">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'self'; font-src 'self'; img-src 'self'; base-uri 'none'; form-action 'none'">
<meta name="robots" content="noindex, nofollow">
<link rel="icon" href="logo.webp">
<link rel="stylesheet" href="caserne.css">
</head>
<body class="texte-legal">
<header class="rideau-page"><a href="./"><img src="logo.webp" alt="" width="40" height="40"><span>La Caserne</span></a></header>
<main>
<h1>Politique de confidentialité</h1>
<p class="version">Version 3, projet du 29 décembre 2026. En attente de validation juridique.</p>
<p>L’essentiel : vos messages s’effacent après sept jours, votre carte professionnelle dès la décision, et rien n’est vendu ni utilisé pour de la publicité.</p>
<h2>1. Qui est responsable de vos données</h2>
<p>SSSM.FR et La Caserne sont édités à titre personnel et non commercial par une personne physique, qui est aussi responsable de vos données. <mark>[À compléter après validation juridique : nom et prénom, puis adresse de correspondance si elle est jugée nécessaire]</mark> Contact : <b>contact@sssm.fr</b>. <mark>[À compléter : délégué à la protection des données, ou mention « aucun délégué n’a été désigné »]</mark></p>
<h2>2. Ce que nous enregistrons, pourquoi, et combien de temps</h2>
<div class="tableau" tabindex="0"><table>
<thead><tr><th>Donnée</th><th>Pourquoi</th><th>Fondement proposé</th><th>Durée</th></tr></thead>
<tbody>
<tr><td>Adresse e-mail et mot de passe chiffré</td><td>Vous connecter</td><td>Contrat (charte)</td><td>Jusqu’à la suppression du compte</td></tr>
<tr><td>Pseudonyme, profession, statut, département facultatif</td><td>Vous présenter aux autres membres. Le département n’est jamais montré quand vous êtes « De garde »</td><td>Contrat</td><td>Jusqu’à la suppression du compte</td></tr>
<tr><td>Image de votre justificatif professionnel (carte, attestation, arrêté), après masquage sur votre appareil</td><td>Vérifier votre identité, votre profession et votre appartenance au personnel de santé</td><td>Intérêt légitime : réserver l’espace aux professionnels</td><td>Illisible dès la décision, effacée dans les minutes qui suivent. Sept jours au plus sans décision</td></tr>
<tr><td>Résultat du contrôle : mode, nature du document, points vérifiés, date, personne qui a décidé</td><td>Justifier l’admission sans garder le document</td><td>Intérêt légitime</td><td>Jusqu’à la suppression du compte</td></tr>
<tr><td>Parrainage : identité du parrain dans La Caserne, et son attestation</td><td>Vérifier votre appartenance</td><td>Intérêt légitime</td><td>Jusqu’à la décision ; l’inscription au journal suit sa durée</td></tr>
<tr><td>Adresse e-mail professionnelle, facultative, si vous choisissez de la confirmer</td><td>Compléter votre dossier. Elle ne suffit jamais à vous admettre</td><td>Intérêt légitime</td><td>L’adresse n’est pas gardée. Le domaine : jusqu’à la décision. Une empreinte chiffrée contre les doublons : jusqu’à votre départ ; sans limite fixée à ce jour en cas de bannissement</td></tr>
<tr><td>Messages</td><td>Faire vivre les salons</td><td>Contrat</td><td>Sept jours, ou jusqu’à la suppression du compte</td></tr>
<tr><td>Signalements, avec copie du message</td><td>Protéger les membres et les patients</td><td>Intérêt légitime</td><td>30 jours s’ils sont classés sans suite, six mois sinon</td></tr>
<tr><td>Dossiers de preuves : message signalé et dix messages voisins au plus</td><td>Établir un incident grave ou répondre à une autorité</td><td>Intérêt légitime ou obligation légale</td><td>90 jours en général, 180 au plus sans réexamen, un an au total, que le message soit signalé ou simplement voisin. Au-delà, seulement sur demande d’une autorité</td></tr>
<tr><td>Traces de connexion, avec l’adresse e-mail et parfois l’adresse IP</td><td>Détecter les intrusions</td><td>Intérêt légitime <mark>[À compléter : ou obligation légale, selon l’avis du juriste]</mark></td><td>Six mois, 30 jours pour les renouvellements de session</td></tr>
<tr><td>Avis de modération : nature, motif, salon, date. Sans le texte du message</td><td>Vous informer d’une décision et permettre de la contester</td><td>Intérêt légitime, ou obligation légale si le règlement européen sur les services numériques s’applique</td><td>Six mois, ou jusqu’à la suppression du compte</td></tr>
<tr><td>Journal des décisions de l’équipe</td><td>Contrôler la modération</td><td>Intérêt légitime</td><td>Un an</td></tr>
<tr><td>Jours de présence : une ligne par jour, sans heure ni contenu</td><td>Compter les membres actifs</td><td>Intérêt légitime</td><td>61 jours, puis totaux anonymes</td></tr>
<tr><td>Version de la charte acceptée et date</td><td>Prouver votre accord</td><td>Intérêt légitime</td><td>Jusqu’à la suppression du compte</td></tr>
</tbody></table></div>
<h2>3. Qui peut les voir</h2>
<ul>
<li>Les membres vérifiés voient votre pseudonyme, votre profession, votre présence et vos messages. Jamais votre e-mail, votre nom ou vos justificatifs.</li>
<li>Deux personnes habilitées au plus peuvent ouvrir une carte professionnelle. Chaque ouverture est inscrite au journal.</li>
<li>Seuls les administrateurs, avec double authentification, consultent les dossiers de preuves. Chaque lecture est motivée et inscrite.</li>
<li>L’administrateur technique peut accéder à la base de données pour la maintenance et la sécurité.</li>
<li>Une autorité, uniquement si la loi l’exige.</li>
</ul>
<h2>4. Nos prestataires</h2>
<ul>
<li><b>Supabase</b> : base de données, comptes et photos, hébergés à Paris. Société américaine.</li>
<li><b>Brevo</b> : envoi des e-mails. Société française.</li>
<li><b>Cloudflare Turnstile</b> : protection contre les robots. Chargé seulement quand vous remplissez un formulaire. Société américaine.</li>
<li><b>GitHub Pages</b> (Netlify pendant les essais) : hébergement des pages, sans aucune donnée de membre. Sociétés américaines, qui reçoivent l’adresse IP de tout visiteur.</li>
</ul>
<p><mark>[À compléter : garanties encadrant les transferts hors de l’Union européenne, après signature des contrats de sous-traitance]</mark></p>
<h2>5. Sur votre appareil</h2>
<p>Aucun cookie publicitaire ni de mesure d’audience. La page garde sur votre appareil votre session, votre choix de mode clair ou sombre et vos préférences de notification. La session disparaît à la fermeture de l’onglet, sauf si vous cochez « Rester connecté ».</p>
<h2>6. Quand vous supprimez votre compte</h2>
<p>Votre profil, vos messages et votre demande sont effacés aussitôt. Restent, jusqu’à la fin de leur durée, les signalements et dossiers de preuves qui vous concernent, sans votre pseudonyme, ainsi que les traces de connexion et le journal. <mark>[À compléter : durée de vie des copies de sauvegarde]</mark></p>
<h2>7. Vos droits</h2>
<p>Vous pouvez demander l’accès à vos données, leur rectification, leur effacement, la limitation de leur usage ou leur copie, et vous opposer aux usages fondés sur l’intérêt légitime. Écrivez à <b>contact@sssm.fr</b> depuis l’adresse de votre compte : nous répondons sous un mois. Vous pouvez aussi saisir la CNIL, sur <b>cnil.fr</b>.</p>
<h2>8. Aucune décision automatique</h2>
<p>Une personne examine chaque inscription, chaque signalement et chaque sanction. Seul le masquage provisoire d’un message signalé est immédiat.</p>
<nav class="voisins" aria-label="Autres textes"><a href="charte.html">Charte</a><a href="confidentialite.html">Politique de confidentialité</a><a href="mentions-legales.html">Mentions légales</a><a href="./">Revenir à La Caserne</a></nav>
</main>
</body>
</html>
$texte$, chr(13), '')) on conflict (version) do nothing;

do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'prive' and p.proname in ('exiger_preuve','admission_prouvee','regulariser_compte','peut_parrainer','controles_attendus','demande_a_examiner','deposer','regulariser_comptes_mail','alerter','purger','exiger_reference','ajouter_domaine','publier_charte','figer_charte') loop execute format('revoke all on function %s from public, anon, authenticated, service_role', f); end loop;
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname in ('confirmer_code','demander_par_carte','demander_par_parrainage','creer_parrainage','lister_demandes','demander_complement','decider_demande','mon_compte','retablir_membre','apercu','preserver_signalement','poser_preservation_judiciaire','lister_preuves','consulter_preuve','lister_signalements','approuver_domaine','importer_domaines','lister_domaines') loop
    execute format('revoke all on function %s from public, anon, authenticated, service_role', f); execute format('grant execute on function %s to authenticated', f); end loop;
  revoke all on function public.serveur_courriels_a_envoyer() from public, anon, authenticated; grant execute on function public.serveur_courriels_a_envoyer() to service_role; end $$;
commit;

-- Contrôle, en lecture seule. N'affiche aucune donnée personnelle
select 'Version de la charte en vigueur' as controle, prive.charte_en_vigueur()::text as resultat, '3' as attendu
union all select 'Demandes fondées sur un e-mail seul', count(*)::text, '0' from prive.demandes where methode not in ('carte','parrain')
union all select 'Verrou contre une validation par e-mail', count(*)::text, '1' from pg_trigger where tgname = 'exiger_preuve'
union all select 'Une seule version de decider_demande', count(*)::text, '1' from pg_proc where proname = 'decider_demande'
union all select 'Versions de la charte archivées', count(charte)::text, count(*)::text from prive.chartes
union all select 'Comptes validés par e-mail seul, à régulariser', count(*)::text, 'pour information' from prive.comptes where statut in ('verifie','suspendu') and methode = 'mail'
union all select 'Domaines sans source ni date', count(*)::text, 'à compléter' from prive.domaines where source is null;
