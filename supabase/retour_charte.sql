-- La Caserne : retour en arrière du correctif n° 9. Aucune donnée n'est touchée.
begin;
create or replace function public.mon_compte() returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', c.id, 'pseudo', p.pseudo, 'metier', p.metier,
      'statut', case when c.statut = 'suspendu' and c.suspendu_jusqu_a <= now() and prive.admission_prouvee(c.methode) then 'verifie' else c.statut end,
      'moderateur', c.moderateur or c.administrateur, 'verificateur', c.verificateur or c.administrateur, 'administrateur', c.administrateur, 'habilite', c.habilite, 'motif', c.motif, 'suspendu_jusqu_a', c.suspendu_jusqu_a, 'refuse', c.refuse_le is not null,
      'presence', c.presence, 'departement', c.departement, 'departement_visible', c.departement_visible, 'ouvert', r.ouvert,
      'conservation_jours', r.conservation_jours, 'charte', prive.charte_en_vigueur(), 'charte_acceptee', prive.charte_acceptee(), 'avis', (select count(*) from prive.avis a where a.membre = c.id and a.lu_le is null), 'courriel_confirme', (select x.domaine from prive.confirmations_mail x where x.user_id = c.id), 'demande', (select jsonb_build_object('methode', d.methode, 'nature', d.nature, 'complement', d.complement, 'complement_attendu', d.complement_attendu, 'complement_recu', d.complement is not null and prive.demande_a_examiner(d), 'cree_le', d.cree_le) from prive.demandes d where d.user_id = c.id))
  from prive.comptes c join public.profils p on p.id = c.id cross join prive.reglages r where c.id = auth.uid() $$;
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
revoke all on function public.mon_compte(), public.creer_parrainage(boolean) from public, anon, service_role; grant execute on function public.mon_compte(), public.creer_parrainage(boolean) to authenticated;
commit;
select 'Fonctions précédentes rétablies' as controle, (prosrc !~ 'charte_acceptee_le')::text as resultat, 'true' as attendu from pg_proc where oid = to_regprocedure('public.mon_compte()');
