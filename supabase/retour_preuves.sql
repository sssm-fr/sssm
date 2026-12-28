-- La Caserne : retour en arrière du correctif n° 3 (preuves). Le correctif n° 2 reste en place.
-- S'arrête sans rien changer s'il existe un dossier de preuves : clôturez-le d'abord, ou laissez-le expirer.
-- Après ce script, supprimer son compte efface de nouveau les signalements qui visent la personne, et les décisions des anciens membres redeviennent anonymes.
-- Irréversible : les références techniques des anciens membres sont perdues.
begin;
do $$ begin if to_regclass('prive.dossiers_preuves') is not null and (select count(*) from prive.dossiers_preuves) > 0 then raise exception 'Il existe des dossiers de preuves. Rien n''a été modifié.'; end if; end $$;
drop function if exists public.preserver_signalement(bigint, text, text, int, int); drop function if exists public.lister_preuves(); drop function if exists public.consulter_preuve(bigint, text);
drop function if exists public.prolonger_preuve(bigint, int, text); drop function if exists public.prolonger_preuve(bigint, int, text, text); drop function if exists public.lister_reexamens(bigint);
drop function if exists public.poser_preservation_judiciaire(bigint, text); drop function if exists public.lever_preservation_judiciaire(bigint, text); drop function if exists prive.prolonger_preservation(bigint, int, text, text);
drop function if exists public.clore_preuve(bigint, text); drop function if exists prive.prolonger_preservation(bigint, int, text);
drop function if exists public.lister_signalements();
create function public.lister_signalements() returns table (id bigint, auteur_id uuid, auteur text, par text, salon text, texte text, motif text, cree_le timestamptz)
language plpgsql stable security definer set search_path = '' as $$ begin perform prive.exiger(prive.est_moderateur());
  return query select s.id, s.auteur_id, a.pseudo, b.pseudo, s.salon, s.texte, s.motif, s.cree_le from prive.signalements s left join public.profils a on a.id = s.auteur_id left join public.profils b on b.id = s.par where s.decision is null order by s.cree_le; end $$;
create or replace function public.lister_journal() returns table (le timestamptz, acteur text, action text, cible text, detail text) language plpgsql stable security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_moderateur() or prive.est_verificateur()); return query select j.le, a.pseudo, j.action, c.pseudo, j.detail from prive.journal j left join public.profils a on a.id = j.acteur left join public.profils c on c.id = j.cible
  where prive.est_admin() or (j.domaine = 'moderation' and prive.est_moderateur()) or (j.domaine = 'verification' and prive.est_verificateur()) order by j.id desc limit 200; end $$;
create or replace function prive.proteger_journal() returns trigger language plpgsql security definer set search_path = '' as $$
begin if prive.est_preserve(old.le, concat_ws(' ', old.acteur, old.cible)) then return null; end if; return old; end $$;
create or replace function prive.est_preserve(p_quand timestamptz, p_contenu text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from prive.preservations p where p.levee_le is null and p_quand between p.depuis and p.jusqua and (p.compte is null or strpos(p_contenu, p.compte::text) > 0)) $$;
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
  delete from prive.signalements where traite_le < now() - interval '30 days';
  delete from prive.invitations where expire_le < now() - interval '30 days';
  delete from prive.frequentation where heure < now() - interval '90 days'; delete from prive.journal where le < now() - interval '1 year';
end $$;
drop table if exists prive.reexamens; drop table if exists prive.preservations_judiciaires; drop function if exists prive.reexaminer(bigint, bigint, timestamptz, int, text, text); drop function if exists prive.obstacle_effacement(bigint);
drop function if exists prive.empreinte_preuve(prive.preuves); drop table if exists prive.preuves; drop table if exists prive.dossiers_preuves; drop function if exists prive.proteger_dossier(); drop function if exists prive.proteger_reexamen(); drop function if exists prive.sceller_preuve();
drop trigger if exists garder_ref on prive.signalements; drop trigger if exists garder_ref on prive.journal;
drop function if exists prive.garder_ref_signalement(); drop function if exists prive.garder_ref_journal(); drop function if exists prive.ancien(uuid);
alter table prive.signalements drop constraint if exists signalements_auteur_id_fkey;
delete from prive.signalements where auteur_id is null; -- comme avant le correctif : plus de signalement sans compte
alter table prive.signalements add constraint signalements_auteur_id_fkey foreign key (auteur_id) references public.profils on delete cascade;
alter table prive.signalements drop column if exists auteur_ref, drop column if exists par_ref, drop column if exists traite_par_ref, drop column if exists message_le;
alter table prive.journal drop column if exists acteur_ref; alter table prive.preservations drop column if exists expire_le;
commit;
select 'Retour effectué' as controle, (to_regclass('prive.preuves') is null)::text as resultat, 'true' as attendu;
