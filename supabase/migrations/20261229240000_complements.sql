-- La Caserne : correctif n° 10, compléments. À exécuter après correctif_admission.sql et correctif_charte.sql. Rejouable.
-- Une demande de complément précise ne reçoit que la réponse demandée : un document pour un document, un e-mail confirmé pour un e-mail.
-- Les deux voies d'admission initiales, justificatif ou parrainage, ne changent pas. Le verrou est dans la base : page et appels directs y sont soumis.
-- Si correctif_admission.sql est relancé un jour, relancez correctif_charte.sql puis celui-ci. Retour en arrière : retour_complements.sql.
begin;
do $$ begin if to_regprocedure('prive.admission_prouvee(text)') is null or not exists (select 1 from pg_proc where oid = to_regprocedure('public.mon_compte()') and prosrc ~ 'charte_acceptee_le') then raise exception 'Installez d''abord correctif_admission.sql, puis correctif_charte.sql'; end if; end $$;

-- A. TRACE. Chaque demande et sa réponse, le temps du dossier. À la décision, l'historique rejoint la vérification et les empreintes disparaissent
create table if not exists prive.complements (
  id bigint generated always as identity primary key, user_id uuid not null references prive.comptes on delete cascade,
  attendu text not null check (attendu in ('justificatif','courriel')), texte text not null check (length(texte) <= 300),
  demande_le timestamptz not null default clock_timestamp(), demande_par uuid references public.profils on delete set null,
  avant_methode text, avant_nature text,        -- ce que contenait le dossier au moment de la demande
  repondu_le timestamptz, nature text,          -- réponse conforme : le document reçu, ou l'e-mail confirmé
  comparable boolean,                           -- faux : la comparaison avec les documents précédents n'a pas pu se faire
  identiques int not null default 0,            -- envois écartés, car identiques à un document déjà présenté
  remplace_le timestamptz                       -- demande remplacée par une autre avant toute réponse
);
create unique index if not exists complements_un_seul on prive.complements (user_id) where repondu_le is null and remplace_le is null;
create index if not exists complements_personne on prive.complements (user_id);
create table if not exists prive.empreintes_justificatifs (user_id uuid not null references prive.comptes on delete cascade, empreinte text not null, primary key (user_id, empreinte));
alter table prive.complements enable row level security; alter table prive.empreintes_justificatifs enable row level security;
revoke all on prive.complements, prive.empreintes_justificatifs from public, anon, authenticated, service_role;
alter table prive.verifications add column if not exists complements jsonb;

-- Empreinte calculée par le stockage à la réception, jamais par le navigateur. Sans empreinte du contenu entier : null, et l'examinateur en est averti
create or replace function prive.empreinte_justificatif(p_fichier text) returns text language sql stable security definer set search_path = '' as $$
  select lower(m.e) || ':' || coalesce(m.taille, '') from (select btrim(o.metadata ->> 'eTag', '"') as e, o.metadata ->> 'size' as taille from storage.objects o where o.bucket_id = 'justificatifs' and o.name = p_fichier) m where m.e ~* '^[0-9a-f]{32}$' $$;
-- Un document demandé reste exigé jusqu'à la décision, même après une première réponse. Seule une autre demande de l'équipe, faite avant la réponse, le remplace
create or replace function prive.document_exige(p uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from prive.complements c where c.user_id = p and c.attendu = 'justificatif' and c.remplace_le is null) $$;
create or replace function prive.historique_complements(p uuid, p_equipe boolean) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('attendu', c.attendu, 'texte', c.texte, 'demande_le', c.demande_le, 'repondu_le', c.repondu_le, 'nature', c.nature, 'remplace_le', c.remplace_le)
    || case when p_equipe then jsonb_build_object('par', q.pseudo, 'avant_methode', c.avant_methode, 'avant_nature', c.avant_nature, 'comparable', c.comparable, 'identiques', c.identiques) else '{}'::jsonb end order by c.id), '[]'::jsonb)
  from prive.complements c left join public.profils q on q.id = c.demande_par where c.user_id = p $$;

-- B. VERROU. Toute écriture dans une demande passe ici, d'où qu'elle vienne
create or replace function prive.respecter_complement() returns trigger language plpgsql security definer set search_path = '' as $$
declare c prive.complements; e text; begin
  -- Le départ d'un parrain vide seulement son nom : ce n'est pas une nouvelle preuve
  if tg_op = 'UPDATE' and new.methode = old.methode and new.fichier is not distinct from old.fichier and (new.parrain is null or new.parrain is not distinct from old.parrain) then return new; end if;
  select * into c from prive.complements where user_id = new.user_id and repondu_le is null and remplace_le is null;
  if c.attendu = 'courriel' then
    if tg_op = 'UPDATE' then raise exception 'La confirmation de votre e-mail professionnel est demandée : ni un justificatif ni un parrainage ne la remplace'; end if;
    new.complement := c.texte; new.complement_le := c.demande_le; new.complement_attendu := c.attendu; -- dossier effacé au bout de sept jours, puis représenté : la demande tient toujours
  end if;
  if prive.document_exige(new.user_id) then
    if new.methode <> 'carte' then raise exception 'Un justificatif professionnel vous est demandé : un parrainage ne le remplace pas'; end if;
    e := prive.empreinte_justificatif(new.fichier);
    if exists (select 1 from prive.empreintes_justificatifs x where x.user_id = new.user_id and x.empreinte = e) then raise exception 'Ce document est identique à un document déjà présenté, même sous un autre nom. Envoyez-en un autre'; end if;
  end if; return new; end $$;
create or replace trigger respecter_complement before insert or update on prive.demandes for each row execute function prive.respecter_complement();
create or replace function prive.noter_reponse() returns trigger language plpgsql security definer set search_path = '' as $$
declare e text; c prive.complements; begin
  if tg_op = 'UPDATE' then
    if new.nature is distinct from old.nature then update prive.complements set nature = new.nature where id = (select max(id) from prive.complements where user_id = new.user_id and attendu = 'justificatif' and repondu_le is not null); end if;
    if new.fichier is not distinct from old.fichier then return null; end if;
  end if;
  if new.fichier is null then return null; end if;
  e := prive.empreinte_justificatif(new.fichier);
  select * into c from prive.complements where user_id = new.user_id and attendu = 'justificatif' and remplace_le is null order by id desc limit 1;
  if c.id is not null then
    update prive.complements set repondu_le = clock_timestamp(), nature = new.nature, comparable = e is not null and (c.avant_methode is distinct from 'carte' or exists (select 1 from prive.empreintes_justificatifs x where x.user_id = new.user_id)) where id = c.id;
    perform prive.noter('verification', case when c.repondu_le is null then 'complément reçu' else 'justificatif remplacé' end, new.user_id, 'justificatif');
  end if;
  if e is not null then insert into prive.empreintes_justificatifs (user_id, empreinte) values (new.user_id, e) on conflict do nothing; end if;
  return null; end $$;
create or replace trigger noter_reponse after insert or update on prive.demandes for each row execute function prive.noter_reponse();
-- La ligne du dossier est prise d'abord : une demande de l'équipe et une confirmation simultanées passent l'une après l'autre
create or replace function prive.dater_confirmation() returns trigger language plpgsql security definer set search_path = '' as $$
begin perform 1 from prive.demandes where user_id = new.user_id for update; new.confirme_le := clock_timestamp(); return new; end $$;
create or replace trigger dater_confirmation before insert or update on prive.confirmations_mail for each row execute function prive.dater_confirmation();
create or replace function prive.noter_confirmation() returns trigger language plpgsql security definer set search_path = '' as $$
begin update prive.complements set repondu_le = new.confirme_le where user_id = new.user_id and attendu = 'courriel' and repondu_le is null and remplace_le is null;
  if found then perform prive.noter('verification', 'complément reçu', new.user_id, 'e-mail professionnel'); end if; return null; end $$;
create or replace trigger noter_confirmation after insert or update on prive.confirmations_mail for each row execute function prive.noter_confirmation();
create or replace function prive.clore_complements() returns trigger language plpgsql security definer set search_path = '' as $$
begin new.complements := nullif(prive.historique_complements(new.user_id, false), '[]'::jsonb);
  delete from prive.complements where user_id = new.user_id; delete from prive.empreintes_justificatifs where user_id = new.user_id; return new; end $$;
create or replace trigger clore_complements before insert on prive.verifications for each row execute function prive.clore_complements();

-- C. Un dossier n'est validable que si la réponse demandée est là, et sous la forme demandée
create or replace function prive.demande_a_examiner(d prive.demandes) returns boolean language sql stable security definer set search_path = '' as $$
  select not exists (select 1 from prive.complements c where c.user_id = d.user_id and c.repondu_le is null and c.remplace_le is null)
    and (d.methode = 'carte' or not prive.document_exige(d.user_id))
    and (d.complement is null or (coalesce(d.complement_attendu = 'courriel', false) and exists (select 1 from prive.confirmations_mail x where x.user_id = d.user_id and x.confirme_le > d.complement_le))) $$;
create or replace function public.demander_complement(p_user uuid, p_texte text, p_attendu text default 'justificatif') returns void language plpgsql security definer set search_path = '' as $$
declare d prive.demandes; c prive.complements; begin perform prive.exiger(prive.est_verificateur()); if length(trim(coalesce(p_texte, ''))) not between 10 and 300 then raise exception 'Précisez le complément attendu : entre 10 et 300 caractères'; end if;
  if p_attendu is null or p_attendu not in ('justificatif','courriel') then raise exception 'Précisez ce que vous attendez : un justificatif ou la confirmation de l''e-mail'; end if;
  select * into d from prive.demandes where user_id = p_user for update; perform prive.exiger(d.user_id is not null);
  if p_attendu = 'courriel' and exists (select 1 from prive.confirmations_mail x where x.user_id = p_user) then raise exception 'Son e-mail professionnel est déjà confirmé'; end if;
  select * into c from prive.complements where user_id = p_user and repondu_le is null and remplace_le is null;
  if c.id is not null and c.attendu <> p_attendu and not prive.est_admin() then raise exception 'Seul un administrateur peut modifier la nature du complément attendu'; end if;
  update prive.complements set remplace_le = clock_timestamp() where id = c.id;
  insert into prive.complements (user_id, attendu, texte, demande_par, avant_methode, avant_nature) values (p_user, p_attendu, trim(p_texte), auth.uid(), d.methode, d.nature);
  update prive.demandes set complement = trim(p_texte), complement_le = now(), complement_attendu = p_attendu where user_id = p_user;
  insert into prive.courriels (user_id, genre, motif) values (p_user, 'complement', p_texte);
  perform prive.noter('verification', case when c.id is null then 'complément demandé' when c.attendu = p_attendu then 'complément reformulé' else 'nature du complément modifiée' end, p_user, case p_attendu when 'courriel' then 'e-mail professionnel' else 'justificatif' end);
  perform prive.diffuser('{}'::jsonb, 'compte', 'membre:' || p_user); end $$;
-- La page l'appelle après l'envoi du fichier : un document identique est noté, puis effacé, sans entamer les trois envois permis. Le verrou B refuserait de toute façon
create or replace function public.document_nouveau(p_fichier text) returns boolean language plpgsql security definer set search_path = '' as $$
declare e text; begin perform prive.exiger_en_attente(auth.uid());
  perform prive.exiger(p_fichier like auth.uid() || '/%' and exists (select 1 from storage.objects where bucket_id = 'justificatifs' and name = p_fichier) and not exists (select 1 from prive.demandes where user_id = auth.uid() and fichier = p_fichier));
  e := prive.empreinte_justificatif(p_fichier);
  if not prive.document_exige(auth.uid()) or e is null or not exists (select 1 from prive.empreintes_justificatifs x where x.user_id = auth.uid() and x.empreinte = e) then return true; end if;
  insert into prive.fichiers_a_effacer (chemin) values (p_fichier) on conflict do nothing;
  if found then update prive.complements set identiques = identiques + 1 where id = (select max(id) from prive.complements where user_id = auth.uid() and attendu = 'justificatif' and remplace_le is null); end if;
  return false; end $$;
drop function if exists public.lister_demandes();
create function public.lister_demandes() returns table (user_id uuid, pseudo text, metier text, methode text, nature text, courriel text, nominatif boolean, parrain text, complement text, complete boolean, cree_le timestamptz, peut_decider boolean, blocage text, complements jsonb)
language plpgsql stable security definer set search_path = '' as $$ begin perform prive.exiger(prive.est_verificateur());
  return query select d.user_id, p.pseudo, p.metier, d.methode, d.nature, x.domaine, x.nominatif, q.pseudo, d.complement, prive.demande_a_examiner(d), d.cree_le, b.raison is null, b.raison, prive.historique_complements(d.user_id, true)
  from prive.demandes d join public.profils p on p.id = d.user_id left join public.profils q on q.id = d.parrain left join prive.confirmations_mail x on x.user_id = d.user_id
  cross join lateral (select case when d.parrain = auth.uid() then 'Vous êtes son parrain : une autre personne décide' when d.methode = 'carte' and not prive.est_habilite() then 'Réservé aux personnes habilitées à voir les justificatifs' end as raison) b
  order by prive.demande_a_examiner(d) desc, d.cree_le; end $$;
create or replace function public.mon_compte() returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', c.id, 'pseudo', p.pseudo, 'metier', p.metier,
      'statut', case when c.statut = 'suspendu' and c.suspendu_jusqu_a <= now() and prive.admission_prouvee(c.methode) then 'verifie' else c.statut end,
      'moderateur', c.moderateur or c.administrateur, 'verificateur', c.verificateur or c.administrateur, 'administrateur', c.administrateur, 'habilite', c.habilite, 'motif', c.motif, 'suspendu_jusqu_a', c.suspendu_jusqu_a, 'refuse', c.refuse_le is not null,
      'presence', c.presence, 'departement', c.departement, 'departement_visible', c.departement_visible, 'ouvert', r.ouvert,
      'conservation_jours', r.conservation_jours, 'charte', prive.charte_en_vigueur(), 'charte_acceptee', prive.charte_acceptee(), 'charte_acceptee_le', (select a.acceptee_le from prive.acceptations a where a.compte = c.id and a.version = prive.charte_en_vigueur()), 'avis', (select count(*) from prive.avis a where a.membre = c.id and a.lu_le is null), 'courriel_confirme', (select x.domaine from prive.confirmations_mail x where x.user_id = c.id), 'document_exige', prive.document_exige(c.id), 'complements', prive.historique_complements(c.id, false), 'demande', (select jsonb_build_object('methode', d.methode, 'nature', d.nature, 'complement', d.complement, 'complement_attendu', d.complement_attendu, 'complement_recu', d.complement is not null and prive.demande_a_examiner(d), 'cree_le', d.cree_le) from prive.demandes d where d.user_id = c.id))
  from prive.comptes c join public.profils p on p.id = c.id cross join prive.reglages r where c.id = auth.uid() $$;

-- D. REPRISE des dossiers en cours
insert into prive.complements (user_id, attendu, texte, demande_le, avant_methode, avant_nature, repondu_le)
  select d.user_id, d.complement_attendu, d.complement, d.complement_le, d.methode, d.nature, case when d.complement_attendu = 'courriel' then (select x.confirme_le from prive.confirmations_mail x where x.user_id = d.user_id and x.confirme_le > d.complement_le) end
  from (select user_id, complement, coalesce(complement_attendu, 'justificatif') as complement_attendu, coalesce(complement_le, cree_le) as complement_le, methode, nature from prive.demandes where complement is not null) d where not exists (select 1 from prive.complements c where c.user_id = d.user_id);
insert into prive.empreintes_justificatifs (user_id, empreinte) select d.user_id, prive.empreinte_justificatif(d.fichier) from prive.demandes d where prive.empreinte_justificatif(d.fichier) is not null on conflict do nothing;

revoke all on function prive.document_exige(uuid), prive.historique_complements(uuid, boolean), prive.empreinte_justificatif(text), prive.respecter_complement(), prive.noter_reponse(), prive.dater_confirmation(), prive.noter_confirmation(), prive.clore_complements(), prive.demande_a_examiner(prive.demandes) from public, anon, authenticated, service_role;
revoke all on function public.lister_demandes(), public.demander_complement(uuid, text, text), public.mon_compte(), public.document_nouveau(text) from public, anon, authenticated, service_role; grant execute on function public.lister_demandes(), public.demander_complement(uuid, text, text), public.mon_compte(), public.document_nouveau(text) to authenticated;
commit;
select 'Verrous des compléments installés' as controle, count(*)::text as resultat, '5' as attendu from pg_trigger where not tgisinternal and tgname in ('respecter_complement','noter_reponse','dater_confirmation','noter_confirmation','clore_complements')
union all select 'Historique fermé à la lecture directe', (not has_table_privilege('authenticated', 'prive.complements', 'select') and not has_table_privilege('anon', 'prive.complements', 'select'))::text, 'true'
union all select 'Compléments en cours repris', count(*)::text, 'pour information' from prive.complements
union all select 'Justificatifs présents dont le contenu est comparable', count(*) filter (where prive.empreinte_justificatif(name) is not null) || ' sur ' || count(*), 'tous' from storage.objects where bucket_id = 'justificatifs';
