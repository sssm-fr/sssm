-- La Caserne : retour en arrière du correctif n° 7. Redéployez aussi l'ancienne page. Les fonctions « envoyer-courriels » et « code-institutionnel » peuvent rester.
-- ATTENTION : rétablit l'admission sur la seule foi d'un e-mail professionnel, une faille connue. Gardez les inscriptions FERMÉES.
-- Efface les confirmations d'adresse en cours, et la source des domaines. Garde les comptes, les dossiers de preuves et le registre des durées.
begin;
-- Correctif n° 10, s'il est installé
drop trigger if exists respecter_complement on prive.demandes; drop trigger if exists noter_reponse on prive.demandes; drop trigger if exists clore_complements on prive.verifications;
do $$ begin if to_regclass('prive.confirmations_mail') is not null then drop trigger if exists dater_confirmation on prive.confirmations_mail; drop trigger if exists noter_confirmation on prive.confirmations_mail; end if; end $$;
drop trigger if exists exiger_preuve on prive.comptes; drop function if exists prive.exiger_preuve();
alter table prive.demandes drop constraint if exists demandes_methode_check; alter table prive.demandes add constraint demandes_methode_check check (methode in ('mail','carte','parrain'));
drop function if exists public.demander_complement(uuid, text, text); drop function if exists public.demander_par_carte(text, text); drop function if exists public.decider_demande(uuid, boolean, text, text[]); drop function if exists public.lister_demandes(); drop function if exists public.lister_domaines();
drop function if exists public.approuver_domaine(text, text, text, date); drop function if exists public.importer_domaines(jsonb); drop function if exists public.lister_signalements(); drop function if exists public.lister_preuves();
drop function if exists public.consulter_preuve(bigint, text); drop function if exists public.serveur_courriels_a_envoyer(); drop function if exists prive.publier_charte(int, text, text);
create or replace function prive.est_membre_actif() returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from prive.comptes c where c.id = auth.uid() and (c.statut = 'verifie' or (c.statut = 'suspendu' and c.suspendu_jusqu_a <= now()))) $$;
create or replace function public.retablir_membre(p_user uuid) returns void language plpgsql security definer set search_path = '' as $$
declare s text; begin select statut into s from prive.comptes where id = p_user;
  perform prive.exiger((s = 'suspendu' and prive.est_moderateur() and prive.sanctionnable(p_user)) or (s = 'banni' and prive.est_admin()));
  -- Un compte banni avant toute vérification repasse par la vérification
  update prive.comptes set statut = case when verifie_le is null then 'en_attente' else 'verifie' end, suspendu_jusqu_a = null, motif = null where id = p_user;
  update prive.empreintes set banni = false where user_id = p_user; perform prive.noter('moderation', 'membre rétabli', p_user); perform prive.aviser(p_user, 'retablissement'); end $$;
create or replace function public.mon_compte() returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', c.id, 'pseudo', p.pseudo, 'metier', p.metier,
      'statut', case when c.statut = 'suspendu' and c.suspendu_jusqu_a <= now() then 'verifie' else c.statut end,
      'moderateur', c.moderateur or c.administrateur, 'verificateur', c.verificateur or c.administrateur, 'administrateur', c.administrateur, 'habilite', c.habilite, 'motif', c.motif, 'suspendu_jusqu_a', c.suspendu_jusqu_a, 'refuse', c.refuse_le is not null,
      'presence', c.presence, 'departement', c.departement, 'departement_visible', c.departement_visible, 'ouvert', r.ouvert,
      'conservation_jours', r.conservation_jours, 'charte', prive.charte_en_vigueur(), 'charte_acceptee', prive.charte_acceptee(), 'avis', (select count(*) from prive.avis a where a.membre = c.id and a.lu_le is null), 'demande', (select jsonb_build_object('methode', d.methode, 'complement', d.complement, 'cree_le', d.cree_le) from prive.demandes d where d.user_id = c.id))
  from prive.comptes c join public.profils p on p.id = c.id cross join prive.reglages r where c.id = auth.uid() $$;
create or replace function prive.deposer(p_user uuid, p_methode text, p_domaine text, p_nominatif boolean, p_fichier text, p_parrain uuid) returns void language plpgsql security definer set search_path = '' as $$
begin
  insert into prive.fichiers_a_effacer (chemin) select fichier from prive.demandes where user_id = p_user and fichier is not null and fichier is distinct from p_fichier on conflict do nothing;
  insert into prive.demandes (user_id, methode, domaine, nominatif, fichier, parrain) values (p_user, p_methode, p_domaine, p_nominatif, p_fichier, p_parrain)
  on conflict (user_id) do update set methode = excluded.methode, domaine = excluded.domaine, nominatif = excluded.nominatif, fichier = excluded.fichier, parrain = excluded.parrain, complement = null, cree_le = now();
  update prive.comptes set refuse_le = null, motif = null where id = p_user;
end $$;
create or replace function public.confirmer_code(p_code text) returns boolean language plpgsql security definer set search_path = '' as $$
declare c prive.codes_mail;
begin
  perform prive.exiger_en_attente(auth.uid());
  update prive.codes_mail set essais = essais + 1 where user_id = auth.uid() and expire_le > now() and essais < 5 returning * into c;
  if c.user_id is null or c.code_hash <> prive.hacher(auth.uid() || ':' || regexp_replace(coalesce(p_code, ''), '\s', '', 'g')) then return false; end if;
  insert into prive.empreintes (empreinte, user_id) values (c.empreinte, auth.uid())
    on conflict (empreinte) do update set user_id = excluded.user_id where not prive.empreintes.banni and (prive.empreintes.user_id is null or prive.empreintes.user_id = excluded.user_id);
  if not exists (select 1 from prive.empreintes where empreinte = c.empreinte and user_id = auth.uid() and not banni) then return false; end if;
  perform prive.deposer(auth.uid(), 'mail', c.domaine, c.nominatif, null, null);
  delete from prive.codes_mail where user_id = auth.uid();
  return true;
end $$;
create or replace function public.demander_par_parrainage(p_code text) returns void language plpgsql security definer set search_path = '' as $$
declare i prive.invitations;
begin perform prive.exiger_en_attente(auth.uid()); perform prive.limiter('code_parrain', 5, '1 day');
  select * into i from prive.invitations where code_hash = prive.hacher(upper(trim(coalesce(p_code, '')))) and genre = 'parrainage' and not revoquee
    and ((utilise_le is null and expire_le > now()) or utilise_par = auth.uid()) for update;
  if i.id is null or i.cree_par is null or not prive.profil_visible(i.cree_par) then raise exception 'Code de parrainage invalide'; end if;
  update prive.invitations set utilise_par = auth.uid(), utilise_le = coalesce(utilise_le, now()) where id = i.id;
  perform prive.deposer(auth.uid(), 'parrain', null, null, null, i.cree_par); end $$;
create or replace function public.creer_parrainage(p_atteste boolean) returns text language plpgsql security definer set search_path = '' as $$
declare v text := prive.nouveau_code('PAR');
begin perform prive.exiger(prive.est_membre_actif() and p_atteste is true);
  perform pg_advisory_xact_lock(hashtextextended(auth.uid()::text || 'parrainage', 0));
  if exists (select 1 from prive.comptes where id = auth.uid() and methode = 'parrain' and verifie_le > now() - interval '30 days') then raise exception 'Vous pourrez parrainer 30 jours après votre propre vérification'; end if;
  if (select count(*) from prive.invitations i where i.cree_par = auth.uid() and i.genre = 'parrainage' and not i.revoquee and ((i.utilise_le is null and i.expire_le > now())
      or exists (select 1 from prive.comptes c where c.id = i.utilise_par and c.statut = 'en_attente'))) >= 3 then raise exception 'Trois parrainages au maximum en même temps'; end if;
  insert into prive.invitations (code_hash, genre, cree_par, expire_le) values (prive.hacher(v), 'parrainage', auth.uid(), now() + interval '7 days');
  perform prive.noter('verification', 'parrainage créé'); return v; end $$;
create or replace function public.demander_complement(p_user uuid, p_texte text) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_verificateur()); if coalesce(trim(p_texte), '') = '' then raise exception 'Précisez le complément attendu'; end if;
  update prive.demandes set complement = p_texte where user_id = p_user; perform prive.exiger(found);
  insert into prive.courriels (user_id, genre, motif) values (p_user, 'complement', p_texte);
  perform prive.noter('verification', 'complément demandé', p_user); perform prive.diffuser('{}'::jsonb, 'compte', 'membre:' || p_user); end $$;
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
create or replace function public.apercu() returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_moderateur() or prive.est_verificateur()); return jsonb_strip_nulls(jsonb_build_object(
  'ouvert', (select ouvert from prive.reglages), 'presents', (select count(*) from prive.presences where vu_le > now() - interval '90 seconds'),
  'membres', (select count(*) from prive.comptes where statut = 'verifie'), 'capacite', (select capacite from prive.reglages),
  'demandes', case when prive.est_verificateur() then (select count(*) from prive.demandes) end,
  'signalements', case when prive.est_moderateur() then (select count(distinct coalesce(message_id, -id)) from prive.signalements where decision is null) end,
  'preuves', case when prive.est_admin() then (select count(*) from prive.dossiers_preuves d where d.expire_le < now() + interval '15 days') end)); end $$;
create or replace function public.poser_preservation_judiciaire(p_id bigint, p_reference text) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); perform 1 from prive.dossiers_preuves where id = p_id and (expire_le > now() or prive.obstacle_effacement(p_id) is not null) for update; perform prive.exiger(found);
  if exists (select 1 from prive.preservations_judiciaires where dossier = p_id and levee_le is null) then raise exception 'Préservation judiciaire déjà active'; end if;
  if length(trim(coalesce(p_reference, ''))) < 5 then raise exception 'Indiquez la référence de la demande'; end if;
  insert into prive.preservations_judiciaires (dossier, reference, posee_par) values (p_id, trim(p_reference), auth.uid()); perform prive.noter('administration', 'préservation judiciaire posée', null, 'dossier ' || p_id || ' : ' || trim(p_reference)); end $$;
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
create or replace function public.demander_par_carte(p_fichier text) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger_en_attente(auth.uid());
  perform prive.exiger(p_fichier like auth.uid() || '/%' and exists (select 1 from storage.objects where bucket_id = 'justificatifs' and name = p_fichier));
  perform prive.deposer(auth.uid(), 'carte', null, null, p_fichier, null); end $$;
create or replace function public.decider_demande(p_user uuid, p_accepter boolean, p_motif text default null) returns void language plpgsql security definer set search_path = '' as $$
declare d prive.demandes; begin perform prive.exiger(prive.est_verificateur() and p_user <> auth.uid() and p_accepter is not null); perform prive.exiger_en_attente(p_user);
  select * into d from prive.demandes where user_id = p_user for update; perform prive.exiger(d.user_id is not null);
  if d.parrain = auth.uid() then raise exception 'Le parrain ne peut pas valider son filleul' using errcode = '42501'; end if;
  if d.methode = 'parrain' and p_accepter and d.parrain is null then raise exception 'Le parrain n’est plus membre'; end if;
  if d.methode = 'carte' then perform prive.exiger(prive.est_habilite());
    if p_accepter and not exists (select 1 from prive.acces_justificatifs where lecteur = auth.uid() and fichier = d.fichier) then raise exception 'Ouvrez d’abord le justificatif'; end if; end if;
  if not p_accepter and coalesce(trim(p_motif), '') = '' then raise exception 'Motif obligatoire'; end if;
  if p_accepter then update prive.comptes set statut = 'verifie', verifie_le = now(), methode = d.methode, motif = null, refuse_le = null where id = p_user;
  else update prive.comptes set refuse_le = now(), motif = p_motif where id = p_user; end if;
  insert into prive.verifications (user_id, methode, accepte, motif, moderateur) values (p_user, d.methode, p_accepter, p_motif, auth.uid());
  if d.fichier is not null then insert into prive.fichiers_a_effacer (chemin) values (d.fichier) on conflict do nothing; delete from prive.acces_justificatifs where fichier = d.fichier; end if;
  delete from prive.demandes where user_id = p_user;
  insert into prive.courriels (user_id, genre, motif) values (p_user, case when p_accepter then 'acceptation' else 'refus' end, case when not p_accepter then p_motif end);
  perform prive.compter(case when p_accepter then 'acceptees' else 'refusees' end);
  perform prive.noter('verification', case when p_accepter then 'demande validée' else 'demande refusée' end, p_user, d.methode); perform prive.diffuser('{}'::jsonb, 'compte', 'membre:' || p_user); end $$;
create or replace function public.lister_demandes() returns table (user_id uuid, pseudo text, metier text, methode text, domaine text, nominatif boolean, parrain text, complement text, cree_le timestamptz, peut_decider boolean)
language plpgsql stable security definer set search_path = '' as $$ begin perform prive.exiger(prive.est_verificateur());
  return query select d.user_id, p.pseudo, p.metier, d.methode, d.domaine, d.nominatif, q.pseudo, d.complement, d.cree_le,
    (d.methode <> 'carte' or prive.est_habilite()) and d.parrain is distinct from auth.uid()
  from prive.demandes d join public.profils p on p.id = d.user_id left join public.profils q on q.id = d.parrain order by d.cree_le; end $$;
create or replace function public.lister_domaines() returns table (domaine text, ajoute_le timestamptz) language plpgsql stable security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); return query select d.domaine, d.ajoute_le from prive.domaines d order by 1; end $$;
create or replace function public.approuver_domaine(p_domaine text) returns void language plpgsql security definer set search_path = '' as $$
declare d text := lower(trim(p_domaine)); begin perform prive.exiger(prive.est_admin());
  if d !~ '^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$' then raise exception 'Domaine invalide'; end if;
  if d ~ '^((gmail|googlemail|outlook|hotmail|live|msn|yahoo|ymail|icloud|me|aol|gmx|proton|protonmail|pm|orange|wanadoo|free|sfr|neuf|bbox|laposte|numericable)\.[a-z.]+)$' then raise exception 'Messagerie grand public'; end if;
  insert into prive.domaines (domaine, ajoute_par) values (d, auth.uid()) on conflict do nothing; perform prive.noter('administration', 'domaine approuvé', null, d); end $$;
create or replace function public.lister_signalements() returns table (id bigint, auteur_id uuid, auteur text, par text, salon text, texte text, motif text, cree_le timestamptz, message_le timestamptz)
language plpgsql stable security definer set search_path = '' as $$ begin perform prive.exiger(prive.est_moderateur());
  return query select s.id, s.auteur_id, coalesce(a.pseudo, prive.ancien(s.auteur_ref)), coalesce(b.pseudo, prive.ancien(s.par_ref)), s.salon, s.texte, s.motif, s.cree_le, s.message_le from prive.signalements s left join public.profils a on a.id = s.auteur_id left join public.profils b on b.id = s.par where s.decision is null order by s.cree_le; end $$;
create or replace function public.lister_preuves() returns table (id bigint, finalite text, motif text, salon text, pieces bigint, ouvert_par text, ouvert_le timestamptz, expire_le timestamptz, judiciaire text, obstacle text, reexamens bigint, reexamen_des timestamptz, conserve_depuis timestamptz) language plpgsql stable security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); return query select d.id, d.finalite, d.motif, (select min(x.salon) from prive.preuves x where x.dossier = d.id), (select count(*) from prive.preuves x where x.dossier = d.id),
    coalesce((select p.pseudo from public.profils p where p.id = d.ouvert_par), prive.ancien(d.ouvert_par)), d.ouvert_le, d.expire_le,
    (select j.reference from prive.preservations_judiciaires j where j.dossier = d.id and j.levee_le is null), prive.obstacle_effacement(d.id), (select count(*) from prive.reexamens r where r.dossier = d.id), d.expire_le - interval '30 days', d.conserve_depuis
  from prive.dossiers_preuves d where d.expire_le > now() or prive.obstacle_effacement(d.id) is not null order by d.expire_le; end $$;
create or replace function public.consulter_preuve(p_id bigint, p_motif text) returns table (nature text, salon text, auteur text, texte text, ecrit_le timestamptz, signale_le timestamptz, source text, intacte boolean) language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); if length(trim(coalesce(p_motif, ''))) < 5 then raise exception 'Indiquez le motif de la consultation'; end if;
  -- Échéance dépassée sous préservation : gardé, mais illisible tant que le réexamen n'est pas fait
  if exists (select 1 from prive.dossiers_preuves d where d.id = p_id and d.expire_le <= now()) and prive.obstacle_effacement(p_id) is not null then raise exception 'Échéance dépassée : réexaminez d''abord ce dossier'; end if;
  perform prive.exiger(exists (select 1 from prive.dossiers_preuves d where d.id = p_id and d.expire_le > now()));
  perform prive.noter('administration', 'preuve consultée', null, 'dossier ' || p_id || ' : ' || left(p_motif, 150));
  return query select x.nature, x.salon, coalesce((select p.pseudo from public.profils p where p.id = x.auteur_ref), prive.ancien(x.auteur_ref)), x.texte, x.ecrit_le, x.signale_le, x.source, x.empreinte = prive.empreinte_preuve(x) from prive.preuves x where x.dossier = p_id order by x.message nulls first, x.id; end $$;
create or replace function public.serveur_courriels_a_envoyer() returns table (id bigint, adresse text, pseudo text, genre text, motif text) language plpgsql security definer set search_path = '' as $$
begin if (select coalesce(sum(courriels), 0) from prive.stats_jour where jour = prive.jour()) >= 250 then return; end if; -- garde une marge pour les mots de passe oubliés
  return query with lot as (select c.id from prive.courriels c where c.pas_avant <= now() and c.essais < 5 order by c.id limit 20 for update skip locked),
    pris as (update prive.courriels c set essais = c.essais + 1, pas_avant = now() + interval '5 minutes' from lot where c.id = lot.id returning c.*)
    select p.id, u.email::text, pr.pseudo, p.genre, p.motif from pris p join auth.users u on u.id = p.user_id join public.profils pr on pr.id = p.user_id; end $$;
create or replace function prive.publier_charte(p_version int, p_empreinte text) returns void language plpgsql security definer set search_path = '' as $$
begin if p_version is distinct from prive.charte_en_vigueur() + 1 then raise exception 'La prochaine version est la %', prive.charte_en_vigueur() + 1; end if;
  insert into prive.chartes (version, empreinte) values (p_version, lower(p_empreinte)); perform prive.noter('administration', 'charte publiée', null, 'version ' || p_version); perform prive.diffuser('{}'::jsonb, 'arret', 'caserne'); end $$;
drop function if exists prive.regulariser_comptes_mail(); drop function if exists prive.regulariser_compte(uuid, text); drop function if exists prive.admission_prouvee(text); drop function if exists prive.demande_a_examiner(prive.demandes); drop function if exists prive.peut_parrainer(uuid); drop function if exists prive.controles_attendus(text); drop function if exists prive.exiger_reference(text); drop function if exists prive.ajouter_domaine(text, text, text, date);
drop table if exists prive.confirmations_mail;
alter table prive.demandes drop column if exists nature, drop column if exists complement_attendu, drop column if exists complement_le; alter table prive.verifications drop column if exists nature, drop column if exists controles, drop column if exists courriel_confirme;
alter table prive.comptes drop column if exists a_prouver_depuis; alter table prive.courriels drop column if exists contexte; alter table prive.dossiers_preuves drop column if exists pieces_initiales;
alter table prive.domaines drop column if exists service, drop column if exists source, drop column if exists verifie_le;
drop trigger if exists figer on prive.chartes; drop function if exists prive.figer_charte(); alter table prive.chartes drop constraint if exists texte_conforme; alter table prive.chartes drop column if exists charte, drop column if exists confidentialite;
delete from prive.acceptations where version = 3; delete from prive.chartes where version = 3;
do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'prive' and p.proname in ('deposer','alerter','purger','publier_charte') loop execute format('revoke all on function %s from public, anon, authenticated, service_role', f); end loop;
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname in ('confirmer_code','demander_par_carte','demander_par_parrainage','creer_parrainage','lister_demandes','demander_complement','decider_demande','mon_compte','apercu','preserver_signalement','poser_preservation_judiciaire','lister_preuves','consulter_preuve','lister_signalements','approuver_domaine','lister_domaines') loop
    execute format('revoke all on function %s from public, anon, authenticated, service_role', f); execute format('grant execute on function %s to authenticated', f); end loop;
  revoke all on function public.serveur_courriels_a_envoyer() from public, anon, authenticated; grant execute on function public.serveur_courriels_a_envoyer() to service_role; end $$;
drop function if exists public.document_nouveau(text); drop function if exists prive.document_exige(uuid); drop function if exists prive.historique_complements(uuid, boolean); drop function if exists prive.empreinte_justificatif(text);
drop function if exists prive.respecter_complement(); drop function if exists prive.noter_reponse(); drop function if exists prive.dater_confirmation(); drop function if exists prive.noter_confirmation(); drop function if exists prive.clore_complements();
drop table if exists prive.complements; drop table if exists prive.empreintes_justificatifs; alter table prive.verifications drop column if exists complements;
commit;
select 'Version de la charte en vigueur' as controle, prive.charte_en_vigueur()::text as resultat, '2' as attendu;
