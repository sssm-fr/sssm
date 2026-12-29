-- La Caserne : retour en arrière du correctif n° 10. Les demandes en cours restent. L'historique des compléments est effacé ; le journal garde ses lignes.
begin;
drop trigger if exists respecter_complement on prive.demandes; drop trigger if exists noter_reponse on prive.demandes; drop trigger if exists clore_complements on prive.verifications;
do $$ begin if to_regclass('prive.confirmations_mail') is not null then drop trigger if exists dater_confirmation on prive.confirmations_mail; drop trigger if exists noter_confirmation on prive.confirmations_mail; end if; end $$;
create or replace function prive.demande_a_examiner(d prive.demandes) returns boolean language sql stable security definer set search_path = '' as $$
  -- Un e-mail confirmé ne répond qu'à une demande d'e-mail. Un justificatif demandé exige un nouveau dépôt, qui efface la demande de complément
  select d.complement is null or (coalesce(d.complement_attendu = 'courriel', false) and exists (select 1 from prive.confirmations_mail x where x.user_id = d.user_id and x.confirme_le > d.complement_le)) $$;
create or replace function public.demander_complement(p_user uuid, p_texte text, p_attendu text default 'justificatif') returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_verificateur()); if length(trim(coalesce(p_texte, ''))) not between 10 and 300 then raise exception 'Précisez le complément attendu : entre 10 et 300 caractères'; end if;
  if p_attendu is null or p_attendu not in ('justificatif','courriel') then raise exception 'Précisez ce que vous attendez : un justificatif ou la confirmation de l''e-mail'; end if;
  if p_attendu = 'courriel' and exists (select 1 from prive.confirmations_mail x where x.user_id = p_user) then raise exception 'Son e-mail professionnel est déjà confirmé'; end if;
  update prive.demandes set complement = trim(p_texte), complement_le = now(), complement_attendu = p_attendu where user_id = p_user; perform prive.exiger(found);
  insert into prive.courriels (user_id, genre, motif) values (p_user, 'complement', p_texte);
  perform prive.noter('verification', 'complément demandé', p_user); perform prive.diffuser('{}'::jsonb, 'compte', 'membre:' || p_user); end $$;
drop function if exists public.lister_demandes();
create function public.lister_demandes() returns table (user_id uuid, pseudo text, metier text, methode text, nature text, courriel text, nominatif boolean, parrain text, complement text, complete boolean, cree_le timestamptz, peut_decider boolean, blocage text)
language plpgsql stable security definer set search_path = '' as $$ begin perform prive.exiger(prive.est_verificateur());
  return query select d.user_id, p.pseudo, p.metier, d.methode, d.nature, x.domaine, x.nominatif, q.pseudo, d.complement, prive.demande_a_examiner(d), d.cree_le, b.raison is null, b.raison
  from prive.demandes d join public.profils p on p.id = d.user_id left join public.profils q on q.id = d.parrain left join prive.confirmations_mail x on x.user_id = d.user_id
  cross join lateral (select case when d.parrain = auth.uid() then 'Vous êtes son parrain : une autre personne décide' when d.methode = 'carte' and not prive.est_habilite() then 'Réservé aux personnes habilitées à voir les justificatifs' end as raison) b
  order by prive.demande_a_examiner(d) desc, d.cree_le; end $$;
create or replace function public.mon_compte() returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', c.id, 'pseudo', p.pseudo, 'metier', p.metier,
      'statut', case when c.statut = 'suspendu' and c.suspendu_jusqu_a <= now() and prive.admission_prouvee(c.methode) then 'verifie' else c.statut end,
      'moderateur', c.moderateur or c.administrateur, 'verificateur', c.verificateur or c.administrateur, 'administrateur', c.administrateur, 'habilite', c.habilite, 'motif', c.motif, 'suspendu_jusqu_a', c.suspendu_jusqu_a, 'refuse', c.refuse_le is not null,
      'presence', c.presence, 'departement', c.departement, 'departement_visible', c.departement_visible, 'ouvert', r.ouvert,
      'conservation_jours', r.conservation_jours, 'charte', prive.charte_en_vigueur(), 'charte_acceptee', prive.charte_acceptee(), 'charte_acceptee_le', (select a.acceptee_le from prive.acceptations a where a.compte = c.id and a.version = prive.charte_en_vigueur()), 'avis', (select count(*) from prive.avis a where a.membre = c.id and a.lu_le is null), 'courriel_confirme', (select x.domaine from prive.confirmations_mail x where x.user_id = c.id), 'demande', (select jsonb_build_object('methode', d.methode, 'nature', d.nature, 'complement', d.complement, 'complement_attendu', d.complement_attendu, 'complement_recu', d.complement is not null and prive.demande_a_examiner(d), 'cree_le', d.cree_le) from prive.demandes d where d.user_id = c.id))
  from prive.comptes c join public.profils p on p.id = c.id cross join prive.reglages r where c.id = auth.uid() $$;
drop function if exists public.document_nouveau(text); drop function if exists prive.document_exige(uuid); drop function if exists prive.historique_complements(uuid, boolean); drop function if exists prive.empreinte_justificatif(text);
drop function if exists prive.respecter_complement(); drop function if exists prive.noter_reponse(); drop function if exists prive.dater_confirmation(); drop function if exists prive.noter_confirmation(); drop function if exists prive.clore_complements();
drop table if exists prive.complements; drop table if exists prive.empreintes_justificatifs; alter table prive.verifications drop column if exists complements;
revoke all on function prive.demande_a_examiner(prive.demandes) from public, anon, authenticated, service_role;
revoke all on function public.lister_demandes(), public.demander_complement(uuid, text, text), public.mon_compte() from public, anon, authenticated, service_role; grant execute on function public.lister_demandes(), public.demander_complement(uuid, text, text), public.mon_compte() to authenticated;
commit;
select 'Correctif n° 10 retiré' as controle, (to_regclass('prive.complements') is null)::text as resultat, 'true' as attendu;
