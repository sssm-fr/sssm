-- La Caserne : schéma complet, droits et règles d'accès (RLS).
-- À exécuter UNE fois, dans un projet Supabase neuf (SQL Editor), puis lancer supabase/tests/securite.sql.
-- Principe : tout est refusé par défaut. Les données sensibles vivent dans le schéma « prive »,
-- jamais exposé par l'API. Les écritures passent par des fonctions qui contrôlent les droits.
begin;

create schema prive;
revoke all on schema prive from public, anon, authenticated;
grant usage on schema prive to authenticated; -- nécessaire aux règles RLS ; aucune table n'y est accordée

------------------------------------------------------------------ 1. Tables
create table prive.reglages (
  id boolean primary key default true check (id),
  ouvert boolean not null default false,               -- arrêt d'urgence : false = plus aucun membre ne lit
  inscriptions_ouvertes boolean not null default false,
  conservation_jours int not null default 7 check (conservation_jours between 1 and 30),
  capacite int not null default 30 check (capacite between 1 and 500),
  messages_par_minute int not null default 10 check (messages_par_minute between 1 and 60),
  total_public int                                     -- total des présents, recalculé chaque minute
);
insert into prive.reglages default values;

create table prive.comptes (
  id uuid primary key references auth.users on delete cascade,
  statut text not null default 'en_attente' check (statut in ('en_attente','verifie','suspendu','banni')),
  moderateur boolean not null default false,           -- modère les conversations
  verificateur boolean not null default false,         -- examine les inscriptions
  administrateur boolean not null default false,       -- les deux, plus les réglages, les droits et les bannissements
  habilite boolean not null default false,             -- peut ouvrir un justificatif (deux personnes au plus)
  presence text not null default 'dispo' check (presence in ('dispo','garde','occupe','absent')),
  departement text check (departement ~ '^(0[1-9]|[1-8][0-9]|9[0-5]|2A|2B|97[1-6])$'),
  departement_visible boolean not null default false,
  motif text check (length(motif) <= 300),
  suspendu_jusqu_a timestamptz,
  refuse_le timestamptz,
  methode text check (methode in ('mail','carte','parrain','fondateur')),
  verifie_le timestamptz,
  charte_acceptee_le timestamptz not null default now(),
  cree_le timestamptz not null default now(),
  check (statut <> 'suspendu' or suspendu_jusqu_a is not null),
  check (not (moderateur or verificateur or administrateur) or statut in ('verifie','suspendu')),
  check (not habilite or verificateur or administrateur)
);

-- Seule fiche visible des autres membres : aucun nom réel, e-mail, statut disciplinaire ni matricule
create table public.profils (
  id uuid primary key references prive.comptes on delete cascade,
  pseudo text not null check (length(pseudo) between 3 and 24
    and pseudo ~ '^[A-Za-zÀ-ÖØ-öø-ÿŒœ0-9]([A-Za-zÀ-ÖØ-öø-ÿŒœ0-9]|[ ’''.-](?![ ’''.-]))*$'),
  metier text not null check (metier in ('medecin','infirmier','pharmacien','veterinaire','psychologue','autre')),
  presence text not null default 'dispo',
  departement text
);
create function prive.cle_pseudo(p text) returns text language sql immutable set search_path = '' as $$
  select regexp_replace(translate(lower(p), 'àáâãäåçèéêëìíîïñòóôõöøùúûüýÿœ', 'aaaaaaceeeeiiiinoooooouuuuyyo'), '[^a-z0-9]', '', 'g') $$;
create unique index profils_pseudo_unique on public.profils (prive.cle_pseudo(pseudo));

create table public.salons (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  nom text not null check (length(nom) between 3 and 60),
  sujet text not null default '' check (length(sujet) <= 160),
  rappel text check (length(rappel) <= 300),
  type text not null default 'permanent' check (type in ('permanent','temporaire')),
  etat text not null default 'ferme' check (etat in ('propose','ouvert','ferme','refuse')),
  ordre int not null default 100,
  propose_par uuid references public.profils on delete set null,
  valide_par uuid references public.profils on delete set null,
  ferme_le timestamptz,
  cree_le timestamptz not null default now(),
  check (type = 'permanent' or ferme_le is not null)
);
insert into public.salons (code, nom, sujet, rappel, etat, ordre) values
  ('cafe', 'Le café du SSSM', 'On pousse la porte, on dit bonjour, on reste un peu.', null, 'ouvert', 1),
  ('infirmiers', 'Infirmiers', 'Le quotidien des infirmiers, ouvert à tous.', null, 'ouvert', 2),
  ('medecins', 'Médecins', 'Entre médecins, ouvert à tous.', null, 'ouvert', 3),
  ('autres', 'Autres professions de santé', 'Pharmaciens, vétérinaires, psychologues et tous les autres.', null, 'ouvert', 4),
  ('formation', 'Formation et pratiques professionnelles', 'Révisions, méthodes, organisation, matériel.',
   'Aucun cas de patient ici, même anonymisé. Ni lieu, ni date, ni détail d’intervention.', 'ouvert', 5),
  ('pharmaciens', 'Pharmaciens', 'PUI, logistique et bonne humeur.', null, 'ferme', 6),
  ('veterinaires', 'Vétérinaires', 'Poils, plumes et écailles.', null, 'ferme', 7),
  ('psychologues', 'Psychologues', 'Soutien, écoute et métier.', null, 'ferme', 8);

create table public.messages (
  id bigint generated always as identity primary key,
  salon_id uuid not null references public.salons on delete cascade,
  auteur_id uuid not null references public.profils on delete cascade,
  texte text not null check (length(texte) between 1 and 1000),
  reponse_a bigint references public.messages on delete set null,
  masque boolean not null default false,
  cree_le timestamptz not null default now()
);
create index on public.messages (salon_id, id desc);
create index on public.messages (cree_le);
create index on public.messages (auteur_id);
create index on public.messages (reponse_a);

create table public.blocages (
  bloqueur uuid not null default auth.uid() references public.profils on delete cascade,
  bloque uuid not null references public.profils on delete cascade,
  primary key (bloqueur, bloque), check (bloqueur <> bloque)
);

create table prive.presences (
  user_id uuid primary key references public.profils on delete cascade,
  salon_id uuid references public.salons on delete set null,
  vu_le timestamptz not null default now()
);
create table prive.frequentation (heure timestamptz primary key, maximum int not null);
-- Mesure d'audience : une ligne par membre et par jour, sans heure ni page. Effacée après 61 jours, seuls les totaux restent.
create table prive.activite (jour date not null, user_id uuid not null references public.profils on delete cascade, primary key (jour, user_id));
create table prive.activite_salon (jour date not null, salon_id uuid not null references public.salons on delete cascade, user_id uuid not null references public.profils on delete cascade, primary key (jour, salon_id, user_id)); -- 2 jours
create table prive.stats_jour (
  jour date primary key, inscriptions int not null default 0, acceptees int not null default 0, refusees int not null default 0, departs int not null default 0,
  membres int, actifs_jour int not null default 0, actifs_7j int not null default 0, actifs_30j int not null default 0,
  base_7j int not null default 0, revenus_7j int not null default 0,     -- actifs de la semaine précédente, et ceux d'entre eux revenus cette semaine
  base_30j int not null default 0, revenus_30j int not null default 0,
  pic int not null default 0, messages int not null default 0, courriels int not null default 0, temps_reel bigint not null default 0
);
create table prive.stats_salon (jour date not null, salon_id uuid not null references public.salons on delete cascade, visiteurs int not null default 0, messages int not null default 0, pic int not null default 0, primary key (jour, salon_id));
create table prive.courriels (                         -- file d'attente : vidée dès l'envoi
  id bigint generated always as identity primary key, user_id uuid not null references auth.users on delete cascade,
  genre text not null check (genre in ('acceptation','refus','complement')), motif text, cree_le timestamptz not null default now(),
  essais int not null default 0, pas_avant timestamptz not null default now()
);
create table prive.compteurs (user_id uuid not null references auth.users on delete cascade, action text not null, le timestamptz not null default now());
create index on prive.compteurs (user_id, action, le);

create table prive.invitations (
  id uuid primary key default gen_random_uuid(),
  code_hash text not null unique,                      -- le code en clair n'est jamais conservé
  genre text not null check (genre in ('fondateur','invitation','parrainage')),
  cree_par uuid references public.profils on delete set null,
  cree_le timestamptz not null default now(),
  expire_le timestamptz not null,
  revoquee boolean not null default false,
  utilise_par uuid references auth.users on delete set null,
  utilise_le timestamptz
);
create table prive.domaines (domaine text primary key, ajoute_par uuid references public.profils on delete set null, ajoute_le timestamptz not null default now());
create table prive.empreintes (                        -- HMAC de l'adresse institutionnelle : anti-doublon
  empreinte text primary key, user_id uuid references auth.users on delete set null, banni boolean not null default false);
create table prive.codes_mail (
  user_id uuid primary key references prive.comptes on delete cascade,
  code_hash text not null, domaine text not null, empreinte text not null, nominatif boolean not null,
  essais int not null default 0, expire_le timestamptz not null
);
create table prive.demandes (
  user_id uuid primary key references prive.comptes on delete cascade,
  methode text not null check (methode in ('mail','carte','parrain')),
  domaine text, nominatif boolean, fichier text,
  parrain uuid references public.profils on delete set null,
  complement text check (length(complement) <= 300),
  cree_le timestamptz not null default now()
);
create table prive.verifications (                     -- ce qu'il reste après décision : aucune pièce
  id bigint generated always as identity primary key,
  user_id uuid not null references prive.comptes on delete cascade,
  methode text not null, accepte boolean not null, motif text,
  moderateur uuid references public.profils on delete set null, le timestamptz not null default now()
);
create table prive.acces_justificatifs (lecteur uuid not null references public.profils on delete cascade, fichier text not null, expire_le timestamptz not null);
create table prive.fichiers_a_effacer (chemin text primary key, ajoute_le timestamptz not null default now());
create table prive.signalements (
  id bigint generated always as identity primary key,
  message_id bigint references public.messages on delete set null,
  auteur_id uuid references public.profils on delete cascade,
  par uuid references public.profils on delete set null,
  salon text not null, texte text not null,
  motif text not null check (motif in ('patient','operationnel','propos','spam')),
  cree_le timestamptz not null default now(),
  decision text check (decision in ('retire','restaure')), traite_par uuid references public.profils on delete set null, traite_le timestamptz,
  unique (message_id, par)
);
create table prive.journal (
  id bigint generated always as identity primary key, le timestamptz not null default now(),
  acteur uuid references public.profils on delete set null, domaine text not null check (domaine in ('moderation','verification','administration')), action text not null, cible uuid, detail text
);

-- RLS partout, y compris sur le schéma non exposé (seconde barrière)
do $$ declare t record; begin
  for t in select schemaname, tablename from pg_tables where schemaname = 'prive' or (schemaname = 'public' and tablename in ('profils','salons','messages','blocages')) loop
    execute format('alter table %I.%I enable row level security', t.schemaname, t.tablename);
    execute format('revoke all on %I.%I from public, anon, authenticated', t.schemaname, t.tablename);
  end loop; end $$;

------------------------------------------------------------------ 2. Droits
-- Le statut est relu dans la table à chaque appel, jamais dans le jeton de session.
create function prive.est_membre_actif() returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from prive.comptes c where c.id = auth.uid() and (c.statut = 'verifie' or (c.statut = 'suspendu' and c.suspendu_jusqu_a <= now()))) $$;
-- Conversations, salons, profils, présence : fermés pour TOUS lors d'un arrêt d'urgence, équipe comprise
create function prive.acces_conversations() returns boolean language sql stable security definer set search_path = '' as $$
  select prive.est_membre_actif() and (select ouvert from prive.reglages) $$;
-- Droits d'équipe : double authentification exigée, et maintenus pendant un arrêt d'urgence
create function prive.a_le_droit(p text) returns boolean language sql stable security definer set search_path = '' as $$
  select prive.est_membre_actif() and coalesce(auth.jwt() ->> 'aal', '') = 'aal2' and exists (select 1 from prive.comptes c where c.id = auth.uid()
    and (c.administrateur or (p = 'moderer' and c.moderateur) or (p = 'verifier' and c.verificateur))) $$;
create function prive.est_moderateur() returns boolean language sql stable security definer set search_path = '' as $$ select prive.a_le_droit('moderer') $$;
create function prive.est_verificateur() returns boolean language sql stable security definer set search_path = '' as $$ select prive.a_le_droit('verifier') $$;
create function prive.est_admin() returns boolean language sql stable security definer set search_path = '' as $$ select prive.a_le_droit('administrer') $$;
create function prive.est_habilite() returns boolean language sql stable security definer set search_path = '' as $$
  select prive.est_verificateur() and exists (select 1 from prive.comptes c where c.id = auth.uid() and c.habilite) $$;
create function prive.exiger(p_ok boolean) returns void language plpgsql set search_path = '' as $$
begin if p_ok is not true then raise exception 'Accès refusé' using errcode = '42501'; end if; end $$;
create function prive.profil_visible(p uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from prive.comptes c where c.id = p and c.statut in ('verifie','suspendu')) $$;
create function prive.limite_conservation() returns timestamptz language sql stable security definer set search_path = '' as $$
  select now() - make_interval(days => conservation_jours) from prive.reglages $$;
create function prive.noter(p_domaine text, p_action text, p_cible uuid default null, p_detail text default null) returns void language sql security definer set search_path = '' as $$
  insert into prive.journal (acteur, domaine, action, cible, detail) values ((select p.id from public.profils p where p.id = auth.uid()), p_domaine, p_action, p_cible, p_detail) $$;
create function prive.jour() returns date language sql stable set search_path = '' as $$ select (now() at time zone 'Europe/Paris')::date $$;
create function prive.compter(p text, p_n bigint default 1) returns void language plpgsql security definer set search_path = '' as $$
begin execute format('insert into prive.stats_jour (jour, %1$I) values (prive.jour(), $1) on conflict (jour) do update set %1$I = prive.stats_jour.%1$I + $1', p) using p_n; end $$;
-- Seul point d'émission en temps réel. Estime aussi la consommation du quota : un envoi, plus une réception par présent.
create function prive.diffuser(p_contenu jsonb, p_evenement text, p_canal text) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform realtime.send(p_contenu, p_evenement, p_canal, true);
  perform prive.compter('temps_reel', 1 + case when p_canal like 'membre:%' then 1 else (select count(*) from prive.presences where vu_le > now() - interval '90 seconds' ) end); -- chaque présent écoute tous les salons ouverts
end $$;
create function prive.limiter(p_action text, p_max int, p_duree interval, p_user uuid default auth.uid()) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform pg_advisory_xact_lock(hashtextextended(p_user::text || p_action, 0));
  if (select count(*) from prive.compteurs where user_id = p_user and action = p_action and le > now() - p_duree) >= p_max then
    raise exception 'Trop rapide, patientez un instant' using errcode = 'PT429'; end if;
  insert into prive.compteurs (user_id, action) values (p_user, p_action);
end $$;
create function prive.hacher(p text) returns text language sql immutable set search_path = '' as $$ select encode(sha256(convert_to(p, 'UTF8')), 'hex') $$;
create function prive.nouveau_code(p_prefixe text) returns text language sql volatile set search_path = '' as $$
  select p_prefixe || '-' || substr(h, 1, 4) || '-' || substr(h, 5, 4) || '-' || substr(h, 9, 4) from (select upper(replace(gen_random_uuid()::text, '-', '')) h) x $$;

-- Lectures autorisées
grant select on public.profils, public.messages to authenticated;
grant select (id, code, nom, sujet, rappel, type, etat, ordre, ferme_le) on public.salons to authenticated;
grant select, insert, delete on public.blocages to authenticated;
create policy lire_profils on public.profils for select to authenticated using ((select prive.acces_conversations()) and prive.profil_visible(id));
create policy lire_salons on public.salons for select to authenticated
  using ((select prive.acces_conversations()) and etat = 'ouvert' and (ferme_le is null or ferme_le > now()));
create policy lire_messages on public.messages for select to authenticated using (
  (select prive.acces_conversations()) and not masque and cree_le > (select prive.limite_conservation())
  and salon_id in (select s.id from public.salons s)
  and not exists (select 1 from public.blocages b where b.bloqueur = (select auth.uid()) and b.bloque = auteur_id));
create policy lire_blocages on public.blocages for select to authenticated using (bloqueur = (select auth.uid()));
create policy bloquer on public.blocages for insert to authenticated with check (bloqueur = (select auth.uid()) and (select prive.acces_conversations()));
create policy debloquer on public.blocages for delete to authenticated using (bloqueur = (select auth.uid()));

------------------------------------------------------------------ 3. Inscription
create function prive.a_l_inscription() returns trigger language plpgsql security definer set search_path = '' as $$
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
create trigger caserne_inscription after insert on auth.users for each row execute function prive.a_l_inscription();

create function prive.synchroniser_profil() returns trigger language plpgsql security definer set search_path = '' as $$
begin -- « De garde » masque toujours le département
  update public.profils set presence = new.presence, departement = case when new.departement_visible and new.presence <> 'garde' then new.departement end where id = new.id;
  return new; end $$;
create trigger synchroniser_profil after update of presence, departement, departement_visible on prive.comptes for each row execute function prive.synchroniser_profil();
create function prive.avant_depart() returns trigger language plpgsql security definer set search_path = '' as $$
begin insert into prive.fichiers_a_effacer (chemin) select fichier from prive.demandes where user_id = old.id and fichier is not null on conflict do nothing;
  perform prive.compter('departs'); return old; end $$;
create trigger avant_depart before delete on prive.comptes for each row execute function prive.avant_depart();

create function public.mon_compte() returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', c.id, 'pseudo', p.pseudo, 'metier', p.metier,
      'statut', case when c.statut = 'suspendu' and c.suspendu_jusqu_a <= now() then 'verifie' else c.statut end,
      'moderateur', c.moderateur or c.administrateur, 'verificateur', c.verificateur or c.administrateur, 'administrateur', c.administrateur, 'habilite', c.habilite, 'motif', c.motif, 'suspendu_jusqu_a', c.suspendu_jusqu_a, 'refuse', c.refuse_le is not null,
      'presence', c.presence, 'departement', c.departement, 'departement_visible', c.departement_visible, 'ouvert', r.ouvert,
      'conservation_jours', r.conservation_jours, 'demande', (select jsonb_build_object('methode', d.methode, 'complement', d.complement, 'cree_le', d.cree_le) from prive.demandes d where d.user_id = c.id))
  from prive.comptes c join public.profils p on p.id = c.id cross join prive.reglages r where c.id = auth.uid() $$;
create function public.definir_presence(p_presence text) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.acces_conversations()); perform prive.limiter('presence', 20, '1 minute');
  update prive.comptes set presence = p_presence where id = auth.uid(); perform prive.diffuser('{}'::jsonb, 'presence', 'caserne'); end $$;
create function public.definir_departement(p_departement text, p_visible boolean) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(exists (select 1 from prive.comptes where id = auth.uid() and statut <> 'banni'));
  update prive.comptes set departement = nullif(p_departement, ''), departement_visible = p_visible and nullif(p_departement, '') is not null where id = auth.uid(); end $$;
create function public.supprimer_mon_compte() returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(auth.uid() is not null);
  if exists (select 1 from prive.comptes where id = auth.uid() and administrateur) and (select count(*) from prive.comptes where administrateur) = 1 then
    raise exception 'Nommez d’abord un autre administrateur'; end if;
  delete from auth.users where id = auth.uid(); end $$;

------------------------------------------------------------------ 4. Vérification professionnelle
create function prive.exiger_en_attente(p uuid) returns void language plpgsql stable security definer set search_path = '' as $$
begin perform prive.exiger(exists (select 1 from prive.comptes c join auth.users u on u.id = c.id where c.id = p and c.statut = 'en_attente' and u.email_confirmed_at is not null)); end $$;
create function prive.deposer(p_user uuid, p_methode text, p_domaine text, p_nominatif boolean, p_fichier text, p_parrain uuid) returns void language plpgsql security definer set search_path = '' as $$
begin
  insert into prive.fichiers_a_effacer (chemin) select fichier from prive.demandes where user_id = p_user and fichier is not null and fichier is distinct from p_fichier on conflict do nothing;
  insert into prive.demandes (user_id, methode, domaine, nominatif, fichier, parrain) values (p_user, p_methode, p_domaine, p_nominatif, p_fichier, p_parrain)
  on conflict (user_id) do update set methode = excluded.methode, domaine = excluded.domaine, nominatif = excluded.nominatif, fichier = excluded.fichier, parrain = excluded.parrain, complement = null, cree_le = now();
  update prive.comptes set refuse_le = null, motif = null where id = p_user;
end $$;

-- Appelée par la fonction serveur « code-institutionnel », jamais par un navigateur
create function public.serveur_creer_code(p_user uuid, p_domaine text, p_empreinte text, p_nominatif boolean, p_code text) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform prive.exiger_en_attente(p_user);
  if not exists (select 1 from prive.domaines where domaine = lower(p_domaine)) then raise exception 'Domaine non approuvé'; end if;
  if exists (select 1 from prive.empreintes where empreinte = p_empreinte and (banni or user_id is distinct from p_user) and (banni or user_id is not null)) then raise exception 'Adresse déjà utilisée'; end if;
  perform prive.limiter('code_mail', 3, '1 day', p_user);
  insert into prive.codes_mail (user_id, code_hash, domaine, empreinte, nominatif, expire_le)
    values (p_user, prive.hacher(p_user || ':' || p_code), lower(p_domaine), p_empreinte, p_nominatif, now() + interval '15 minutes')
  on conflict (user_id) do update set code_hash = excluded.code_hash, domaine = excluded.domaine, empreinte = excluded.empreinte, nominatif = excluded.nominatif, essais = 0, expire_le = excluded.expire_le;
  perform prive.compter('courriels');
end $$;
-- Renvoie false (sans erreur) si le code est faux : une erreur annulerait le décompte des essais
create function public.confirmer_code(p_code text) returns boolean language plpgsql security definer set search_path = '' as $$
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
create function public.demander_par_carte(p_fichier text) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger_en_attente(auth.uid());
  perform prive.exiger(p_fichier like auth.uid() || '/%' and exists (select 1 from storage.objects where bucket_id = 'justificatifs' and name = p_fichier));
  perform prive.deposer(auth.uid(), 'carte', null, null, p_fichier, null); end $$;
create function public.demander_par_parrainage(p_code text) returns void language plpgsql security definer set search_path = '' as $$
declare i prive.invitations;
begin perform prive.exiger_en_attente(auth.uid()); perform prive.limiter('code_parrain', 5, '1 day');
  select * into i from prive.invitations where code_hash = prive.hacher(upper(trim(coalesce(p_code, '')))) and genre = 'parrainage' and not revoquee
    and ((utilise_le is null and expire_le > now()) or utilise_par = auth.uid()) for update;
  if i.id is null or i.cree_par is null or not prive.profil_visible(i.cree_par) then raise exception 'Code de parrainage invalide'; end if;
  update prive.invitations set utilise_par = auth.uid(), utilise_le = coalesce(utilise_le, now()) where id = i.id;
  perform prive.deposer(auth.uid(), 'parrain', null, null, null, i.cree_par); end $$;
create function public.creer_parrainage(p_atteste boolean) returns text language plpgsql security definer set search_path = '' as $$
declare v text := prive.nouveau_code('PAR');
begin perform prive.exiger(prive.est_membre_actif() and p_atteste is true);
  perform pg_advisory_xact_lock(hashtextextended(auth.uid()::text || 'parrainage', 0));
  if exists (select 1 from prive.comptes where id = auth.uid() and methode = 'parrain' and verifie_le > now() - interval '30 days') then raise exception 'Vous pourrez parrainer 30 jours après votre propre vérification'; end if;
  if (select count(*) from prive.invitations i where i.cree_par = auth.uid() and i.genre = 'parrainage' and not i.revoquee and ((i.utilise_le is null and i.expire_le > now())
      or exists (select 1 from prive.comptes c where c.id = i.utilise_par and c.statut = 'en_attente'))) >= 3 then raise exception 'Trois parrainages au maximum en même temps'; end if;
  insert into prive.invitations (code_hash, genre, cree_par, expire_le) values (prive.hacher(v), 'parrainage', auth.uid(), now() + interval '7 days');
  perform prive.noter('verification', 'parrainage créé'); return v; end $$;

------------------------------------------------------------------ 5. Conversations et présence
create function prive.exiger_salon(p uuid) returns void language plpgsql stable security definer set search_path = '' as $$
begin perform prive.exiger(prive.acces_conversations() and exists (select 1 from public.salons where id = p and etat = 'ouvert' and (ferme_le is null or ferme_le > now()))); end $$;
create function public.envoyer_message(p_salon uuid, p_texte text, p_reponse_a bigint default null) returns bigint language plpgsql security definer set search_path = '' as $$
declare t text := btrim(regexp_replace(coalesce(p_texte, ''), '[\u0001-\u0008\u000B-\u001F\u007F\u200B\u202A-\u202E\u2066-\u2069]', '', 'g'), E' \t\n\u00A0'); v bigint;
begin perform prive.exiger_salon(p_salon);
  if length(t) not between 1 and 1000 then raise exception 'Message vide ou trop long' using errcode = '22023'; end if;
  perform prive.limiter('message', (select messages_par_minute from prive.reglages), '1 minute');
  if p_reponse_a is not null and not exists (select 1 from public.messages where id = p_reponse_a and salon_id = p_salon and not masque) then p_reponse_a := null; end if;
  insert into public.messages (salon_id, auteur_id, texte, reponse_a) values (p_salon, auth.uid(), t, p_reponse_a) returning id into v; return v; end $$;
create function public.supprimer_message(p_id bigint) returns void language plpgsql security definer set search_path = '' as $$
declare a uuid; begin select auteur_id into a from public.messages where id = p_id;
  perform prive.exiger((a = auth.uid() and prive.acces_conversations()) or prive.est_moderateur());
  if a <> auth.uid() then perform prive.noter('moderation', 'message supprimé', a); end if;
  delete from public.messages where id = p_id; end $$;
-- Le canal temps réel ne transporte QUE des identifiants. Le texte est relu ensuite, sous contrôle de la RLS.
create function prive.annoncer_message() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then perform prive.diffuser(jsonb_build_object('id', new.id), 'message', 'salon:' || new.salon_id);
  elsif tg_op = 'DELETE' then perform prive.diffuser(jsonb_build_object('id', old.id), 'retrait', 'salon:' || old.salon_id);
  elsif new.masque is distinct from old.masque then perform prive.diffuser(jsonb_build_object('id', new.id), case when new.masque then 'retrait' else 'message' end, 'salon:' || new.salon_id); end if;
  return null; end $$;
create trigger annoncer_message after insert or delete or update of masque on public.messages for each row execute function prive.annoncer_message();
create function public.je_tape(p_salon uuid) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger_salon(p_salon); perform prive.limiter('saisie', 20, '1 minute');
  perform prive.diffuser(jsonb_build_object('qui', auth.uid()), 'saisie', 'salon:' || p_salon); end $$;

create function public.battre(p_salon uuid) returns void language plpgsql security definer set search_path = '' as $$
declare avant prive.presences; begin perform prive.exiger_salon(p_salon); perform prive.limiter('battre', 30, '1 minute');
  select * into avant from prive.presences where user_id = auth.uid();
  insert into prive.presences (user_id, salon_id) values (auth.uid(), p_salon) on conflict (user_id) do update set salon_id = excluded.salon_id, vu_le = now();
  insert into prive.activite values (prive.jour(), auth.uid()) on conflict do nothing;
  insert into prive.activite_salon values (prive.jour(), p_salon, auth.uid()) on conflict do nothing;
  if avant.user_id is null or avant.salon_id is distinct from p_salon or avant.vu_le < now() - interval '90 seconds' then perform prive.diffuser('{}'::jsonb, 'presence', 'caserne'); end if; end $$;
create function public.quitter() returns void language plpgsql security definer set search_path = '' as $$
begin delete from prive.presences where user_id = auth.uid(); if found then perform prive.diffuser('{}'::jsonb, 'presence', 'caserne'); end if; end $$;
create function public.presents() returns table (id uuid, salon_id uuid) language sql stable security definer set search_path = '' as $$
  select pr.user_id, pr.salon_id from prive.presences pr where prive.acces_conversations() and pr.vu_le > now() - interval '90 seconds' and prive.profil_visible(pr.user_id)
    and not exists (select 1 from public.blocages b where b.bloqueur = auth.uid() and b.bloque = pr.user_id) $$;
-- Seule information publique : un total, absent sous 5 présents
create function public.presents_total() returns int language sql stable security definer set search_path = '' as $$ select total_public from prive.reglages where ouvert $$;

-- « security invoker » : la lecture ci-dessous passe par la RLS du membre. On ne peut donc signaler que ce qu'on peut lire,
-- et un message inexistant ou inaccessible donne exactement le même refus.
create function public.signaler(p_message bigint, p_motif text) returns void language plpgsql security invoker set search_path = '' as $$
begin perform 1 from public.messages where id = p_message; if not found then raise exception 'Accès refusé' using errcode = '42501'; end if;
  perform prive.signaler_message(p_message, p_motif); end $$;
create function prive.signaler_message(p_message bigint, p_motif text) returns void language plpgsql security definer set search_path = '' as $$
declare m public.messages; begin perform prive.exiger(prive.acces_conversations()); perform prive.limiter('signaler', 10, '1 hour');
  select * into m from public.messages where id = p_message and not masque; perform prive.exiger(m.id is not null and m.auteur_id <> auth.uid());
  insert into prive.signalements (message_id, auteur_id, par, salon, texte, motif) select m.id, m.auteur_id, auth.uid(), s.nom, m.texte, p_motif from public.salons s where s.id = m.salon_id on conflict do nothing;
  -- Patient identifiable ou information opérationnelle : retrait immédiat, un modérateur tranche ensuite
  if p_motif in ('patient','operationnel') then update public.messages set masque = true where id = m.id; end if; end $$;

------------------------------------------------------------------ 6. Administration et modération
create function public.lister_demandes() returns table (user_id uuid, pseudo text, metier text, methode text, domaine text, nominatif boolean, parrain text, complement text, cree_le timestamptz, peut_decider boolean)
language plpgsql stable security definer set search_path = '' as $$ begin perform prive.exiger(prive.est_verificateur());
  return query select d.user_id, p.pseudo, p.metier, d.methode, d.domaine, d.nominatif, q.pseudo, d.complement, d.cree_le,
    (d.methode <> 'carte' or prive.est_habilite()) and d.parrain is distinct from auth.uid()
  from prive.demandes d join public.profils p on p.id = d.user_id left join public.profils q on q.id = d.parrain order by d.cree_le; end $$;
create function public.ouvrir_justificatif(p_user uuid) returns text language plpgsql security definer set search_path = '' as $$
declare f text; begin perform prive.exiger(prive.est_habilite()); select fichier into f from prive.demandes where user_id = p_user and methode = 'carte'; perform prive.exiger(f is not null);
  insert into prive.acces_justificatifs values (auth.uid(), f, now() + interval '5 minutes'); perform prive.noter('verification', 'justificatif consulté', p_user); return f; end $$;
create function public.demander_complement(p_user uuid, p_texte text) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_verificateur()); if coalesce(trim(p_texte), '') = '' then raise exception 'Précisez le complément attendu'; end if;
  update prive.demandes set complement = p_texte where user_id = p_user; perform prive.exiger(found);
  insert into prive.courriels (user_id, genre, motif) values (p_user, 'complement', p_texte);
  perform prive.noter('verification', 'complément demandé', p_user); perform prive.diffuser('{}'::jsonb, 'compte', 'membre:' || p_user); end $$;
create function public.decider_demande(p_user uuid, p_accepter boolean, p_motif text default null) returns void language plpgsql security definer set search_path = '' as $$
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

create function public.lister_membres() returns table (id uuid, pseudo text, metier text, statut text, moderateur boolean, verificateur boolean, administrateur boolean, habilite boolean, motif text, suspendu_jusqu_a timestamptz, methode text, cree_le timestamptz)
language plpgsql stable security definer set search_path = '' as $$ begin perform prive.exiger(prive.est_moderateur());
  return query select c.id, p.pseudo, p.metier, c.statut, c.moderateur, c.verificateur, c.administrateur, c.habilite, c.motif, c.suspendu_jusqu_a, c.methode, c.cree_le from prive.comptes c join public.profils p on p.id = c.id order by p.pseudo; end $$;
create function prive.sanctionnable(p uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select p <> auth.uid() and exists (select 1 from prive.comptes c where c.id = p and c.statut in ('verifie','suspendu') and not c.administrateur and (prive.est_admin() or not (c.moderateur or c.verificateur))) $$;
create function public.suspendre_membre(p_user uuid, p_heures int, p_motif text) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_moderateur() and prive.sanctionnable(p_user) and p_heures between 1 and 8760);
  update prive.comptes set statut = 'suspendu', suspendu_jusqu_a = now() + make_interval(hours => p_heures), motif = p_motif where id = p_user;
  delete from prive.presences where user_id = p_user; perform prive.noter('moderation', 'membre suspendu', p_user, p_heures || ' h');
  perform prive.diffuser('{}'::jsonb, 'compte', 'membre:' || p_user); perform prive.diffuser('{}'::jsonb, 'presence', 'caserne'); end $$;
create function public.retablir_membre(p_user uuid) returns void language plpgsql security definer set search_path = '' as $$
declare s text; begin select statut into s from prive.comptes where id = p_user;
  perform prive.exiger((s = 'suspendu' and prive.est_moderateur() and prive.sanctionnable(p_user)) or (s = 'banni' and prive.est_admin()));
  -- Un compte banni avant toute vérification repasse par la vérification
  update prive.comptes set statut = case when verifie_le is null then 'en_attente' else 'verifie' end, suspendu_jusqu_a = null, motif = null where id = p_user;
  update prive.empreintes set banni = false where user_id = p_user; perform prive.noter('moderation', 'membre rétabli', p_user); end $$;
create function public.bannir_membre(p_user uuid, p_motif text) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin() and p_user <> auth.uid() and exists (select 1 from prive.comptes where id = p_user and not administrateur));
  insert into prive.fichiers_a_effacer (chemin) select fichier from prive.demandes where user_id = p_user and fichier is not null on conflict do nothing;
  delete from prive.demandes where user_id = p_user;
  update prive.comptes set statut = 'banni', moderateur = false, verificateur = false, habilite = false, suspendu_jusqu_a = null, motif = p_motif where id = p_user;
  update prive.empreintes set banni = true where user_id = p_user; update prive.invitations set revoquee = true where cree_par = p_user and utilise_le is null;
  delete from prive.presences where user_id = p_user;
  begin delete from auth.sessions where user_id = p_user; exception when insufficient_privilege then null; end; -- la lecture est déjà coupée par la RLS
  perform prive.noter('moderation', 'membre banni', p_user, p_motif);
  perform prive.diffuser('{}'::jsonb, 'compte', 'membre:' || p_user); perform prive.diffuser('{}'::jsonb, 'presence', 'caserne'); end $$;
create function public.definir_droits(p_user uuid, p_moderateur boolean, p_verificateur boolean, p_administrateur boolean) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin() and p_user <> auth.uid() and exists (select 1 from prive.comptes where id = p_user and statut = 'verifie'));
  update prive.comptes set moderateur = p_moderateur, verificateur = p_verificateur, administrateur = p_administrateur, habilite = habilite and (p_verificateur or p_administrateur) where id = p_user;
  perform prive.noter('administration', 'droits modifiés', p_user, concat_ws(', ', case when p_moderateur then 'modération' end, case when p_verificateur then 'vérification' end, case when p_administrateur then 'administration' end)); end $$;
create function public.definir_habilitation(p_user uuid, p_oui boolean) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); perform 1 from prive.reglages for update;
  if p_oui and (select count(*) from prive.comptes where habilite and id <> p_user) >= 2 then raise exception 'Deux personnes habilitées au maximum'; end if;
  update prive.comptes set habilite = p_oui where id = p_user and (verificateur or administrateur); perform prive.exiger(found); perform prive.noter('administration', 'habilitation', p_user, p_oui::text); end $$;

create function public.lister_signalements() returns table (id bigint, auteur_id uuid, auteur text, par text, salon text, texte text, motif text, cree_le timestamptz)
language plpgsql stable security definer set search_path = '' as $$ begin perform prive.exiger(prive.est_moderateur());
  return query select s.id, s.auteur_id, a.pseudo, b.pseudo, s.salon, s.texte, s.motif, s.cree_le from prive.signalements s left join public.profils a on a.id = s.auteur_id left join public.profils b on b.id = s.par where s.decision is null order by s.cree_le; end $$;
create function public.traiter_signalement(p_id bigint, p_retirer boolean) returns void language plpgsql security definer set search_path = '' as $$
declare s prive.signalements; begin perform prive.exiger(prive.est_moderateur() and p_retirer is not null);
  select * into s from prive.signalements where id = p_id and decision is null for update; perform prive.exiger(s.id is not null and s.auteur_id is distinct from auth.uid());
  update prive.signalements set decision = case when p_retirer then 'retire' else 'restaure' end, traite_par = auth.uid(), traite_le = now() where decision is null and (id = p_id or message_id = s.message_id);
  if p_retirer then delete from public.messages where id = s.message_id; else update public.messages set masque = false where id = s.message_id; end if;
  perform prive.noter('moderation', case when p_retirer then 'message retiré' else 'signalement classé' end, s.auteur_id, s.motif); end $$;

create function public.creer_invitation() returns text language plpgsql security definer set search_path = '' as $$
declare v text := prive.nouveau_code('CAS'); begin perform prive.exiger(prive.est_admin());
  insert into prive.invitations (code_hash, genre, cree_par, expire_le) values (prive.hacher(v), 'invitation', auth.uid(), now() + interval '14 days'); perform prive.noter('administration', 'invitation créée'); return v; end $$;
create function public.lister_invitations() returns table (id uuid, genre text, etat text, cree_le timestamptz, expire_le timestamptz) language plpgsql stable security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); return query select i.id, i.genre, case when i.revoquee then 'revoquee' when i.utilise_le is not null then 'utilisee' when i.expire_le <= now() then 'expiree' else 'en_attente' end, i.cree_le, i.expire_le from prive.invitations i order by i.cree_le desc; end $$;
create function public.revoquer_invitation(p_id uuid) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); update prive.invitations set revoquee = true where id = p_id and utilise_le is null; perform prive.noter('administration', 'invitation révoquée'); end $$;
create function public.lister_domaines() returns table (domaine text, ajoute_le timestamptz) language plpgsql stable security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); return query select d.domaine, d.ajoute_le from prive.domaines d order by 1; end $$;
create function public.approuver_domaine(p_domaine text) returns void language plpgsql security definer set search_path = '' as $$
declare d text := lower(trim(p_domaine)); begin perform prive.exiger(prive.est_admin());
  if d !~ '^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$' then raise exception 'Domaine invalide'; end if;
  if d ~ '^((gmail|googlemail|outlook|hotmail|live|msn|yahoo|ymail|icloud|me|aol|gmx|proton|protonmail|pm|orange|wanadoo|free|sfr|neuf|bbox|laposte|numericable)\.[a-z.]+)$' then raise exception 'Messagerie grand public'; end if;
  insert into prive.domaines (domaine, ajoute_par) values (d, auth.uid()) on conflict do nothing; perform prive.noter('administration', 'domaine approuvé', null, d); end $$;
create function public.retirer_domaine(p_domaine text) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); delete from prive.domaines where domaine = p_domaine; perform prive.noter('administration', 'domaine retiré', null, p_domaine); end $$;
create function public.ouvrir_salon(p_id uuid, p_ouvert boolean) returns void language plpgsql security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); update public.salons set etat = case when p_ouvert then 'ouvert' else 'ferme' end, valide_par = auth.uid() where id = p_id and code <> 'cafe'; perform prive.exiger(found);
  perform prive.noter('administration', case when p_ouvert then 'salon ouvert' else 'salon fermé' end, p_id); perform prive.diffuser('{}'::jsonb, 'salons', 'caserne'); end $$;
create function public.lister_salons() returns table (id uuid, code text, nom text, etat text, type text, ferme_le timestamptz) language plpgsql stable security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); return query select s.id, s.code, s.nom, s.etat, s.type, s.ferme_le from public.salons s order by s.ordre; end $$;
create function public.lire_reglages() returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_admin()); return (select to_jsonb(r) - 'id' from prive.reglages r); end $$;
create function public.changer_reglages(p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare avant boolean; begin perform prive.exiger(prive.est_admin()); select ouvert into avant from prive.reglages for update;
  update prive.reglages set ouvert = coalesce((p ->> 'ouvert')::boolean, ouvert), inscriptions_ouvertes = coalesce((p ->> 'inscriptions_ouvertes')::boolean, inscriptions_ouvertes),
    conservation_jours = coalesce((p ->> 'conservation_jours')::int, conservation_jours), capacite = coalesce((p ->> 'capacite')::int, capacite), messages_par_minute = coalesce((p ->> 'messages_par_minute')::int, messages_par_minute);
  perform prive.noter('administration', 'réglages modifiés', null, left(p::text, 200));
  if (p ->> 'ouvert')::boolean is distinct from avant and p ? 'ouvert' then
    if avant then delete from prive.presences; update prive.reglages set total_public = null; end if;
    perform prive.diffuser('{}'::jsonb, case when avant then 'arret' else 'ouverture' end, 'caserne'); end if; end $$;
-- Tableau de bord de l'équipe : chacun ne reçoit que ce qui relève de ses droits
create function public.apercu() returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_moderateur() or prive.est_verificateur()); return jsonb_strip_nulls(jsonb_build_object(
  'ouvert', (select ouvert from prive.reglages), 'presents', (select count(*) from prive.presences where vu_le > now() - interval '90 seconds'),
  'membres', (select count(*) from prive.comptes where statut = 'verifie'), 'capacite', (select capacite from prive.reglages),
  'demandes', case when prive.est_verificateur() then (select count(*) from prive.demandes) end,
  'signalements', case when prive.est_moderateur() then (select count(distinct coalesce(message_id, -id)) from prive.signalements where decision is null) end)); end $$;
create function public.statistiques(p_jours int default 30) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare j date := prive.jour(); begin perform prive.exiger(prive.est_admin()); p_jours := least(greatest(p_jours, 1), 366);
  return jsonb_build_object(
    'inscrits', (select count(*) from prive.comptes), 'verifies', (select count(*) from prive.comptes where statut = 'verifie'), 'en_attente', (select count(*) from prive.comptes where statut = 'en_attente'),
    'capacite', (select capacite from prive.reglages), 'presents', (select count(*) from prive.presences where vu_le > now() - interval '90 seconds'),
    'jours', (select coalesce(jsonb_agg(to_jsonb(d) - 'temps_reel' - 'courriels' order by d.jour), '[]') from prive.stats_jour d where d.jour > j - p_jours),
    'heures', (select coalesce(jsonb_agg(jsonb_build_object('heure', h.heure, 'maximum', h.maximum) order by h.heure), '[]') from prive.frequentation h where h.heure > now() - interval '1 day'),
    'salons', (select coalesce(jsonb_agg(jsonb_build_object('nom', s.nom, 'visiteurs_par_jour', x.v, 'messages', x.m, 'pic', x.p) order by s.ordre), '[]') from public.salons s
       join (select salon_id, round(avg(visiteurs), 1) v, sum(messages) m, max(pic) p from prive.stats_salon where jour > j - p_jours group by 1) x on x.salon_id = s.id),
    'metiers', (select coalesce(jsonb_object_agg(metier, n), '{}') from (select p.metier, count(*) n from public.profils p join prive.comptes c on c.id = p.id where c.statut = 'verifie' group by 1) x),
    'quotas', jsonb_build_array(
      jsonb_build_object('nom', 'Base de données (Mo)', 'valeur', round(pg_database_size(current_database()) / 1048576.0), 'maximum', 500),
      jsonb_build_object('nom', 'Fichiers (Mo)', 'valeur', (select round(coalesce(sum((metadata ->> 'size')::bigint), 0) / 1048576.0) from storage.objects), 'maximum', 1024),
      jsonb_build_object('nom', 'Connexions simultanées, pic sur 30 jours', 'valeur', (select coalesce(max(pic), 0) from prive.stats_jour where jour > j - 30), 'maximum', 200),
      jsonb_build_object('nom', 'Messages temps réel ce mois, estimation', 'valeur', (select coalesce(sum(temps_reel), 0) from prive.stats_jour where jour >= date_trunc('month', j)), 'maximum', 2000000),
      jsonb_build_object('nom', 'E-mails de La Caserne aujourd’hui', 'valeur', (select coalesce(sum(courriels), 0) from prive.stats_jour where jour = j), 'maximum', 300),
      jsonb_build_object('nom', 'Membres actifs sur 30 jours', 'valeur', (select count(distinct user_id) from prive.activite where jour > j - 30), 'maximum', 50000))); end $$;
-- Dossier partenaires : totaux arrondis à 5 près, toute valeur sous 5 est remplacée par null. Ni personne, ni message, ni département.
create function prive.arrondi(n numeric) returns int language sql immutable set search_path = '' as $$ select case when n >= 5 then (round(n / 5) * 5)::int end $$;
create function public.export_partenaires() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare j date := prive.jour(); begin perform prive.exiger(prive.est_admin()); return jsonb_build_object(
    'au', j, 'methode', 'Totaux arrondis à 5 près. Les valeurs inférieures à 5 ne sont pas communiquées. Aucune donnée personnelle, aucun contenu de conversation.',
    'membres_verifies', (select prive.arrondi(count(*)) from prive.comptes where statut = 'verifie'),
    'professions', (select coalesce(jsonb_object_agg(metier, prive.arrondi(n)), '{}') from (select p.metier, count(*) n from public.profils p join prive.comptes c on c.id = p.id where c.statut = 'verifie' group by 1 having count(*) >= 5) x),
    'mois', (select coalesce(jsonb_agg(jsonb_build_object('mois', to_char(m, 'YYYY-MM'), 'inscriptions', prive.arrondi(i), 'membres', prive.arrondi(mb), 'actifs_par_jour', prive.arrondi(a1), 'actifs_par_semaine', prive.arrondi(a7), 'actifs_par_mois', prive.arrondi(a30), 'pic_simultane', prive.arrondi(p), 'messages', prive.arrondi(ms),
        'fidelite_mensuelle_pct', case when b >= 20 then (round(100.0 * r / b / 5) * 5)::int end) order by m), '[]')
      from (select date_trunc('month', jour) m, sum(inscriptions) i, max(membres) mb, avg(actifs_jour) a1, avg(actifs_7j) a7, max(actifs_30j) a30, max(pic) p, sum(messages) ms,
        (array_agg(base_30j order by jour desc))[1] b, (array_agg(revenus_30j order by jour desc))[1] r from prive.stats_jour group by 1) x)); end $$;
create function public.lister_journal() returns table (le timestamptz, acteur text, action text, cible text, detail text) language plpgsql stable security definer set search_path = '' as $$
begin perform prive.exiger(prive.est_moderateur() or prive.est_verificateur()); return query select j.le, a.pseudo, j.action, c.pseudo, j.detail from prive.journal j left join public.profils a on a.id = j.acteur left join public.profils c on c.id = j.cible
  where prive.est_admin() or (j.domaine = 'moderation' and prive.est_moderateur()) or (j.domaine = 'verification' and prive.est_verificateur()) order by j.id desc limit 200; end $$;

------------------------------------------------------------------ 7. Entretien (appelé par pg_cron, voir planification.sql)
create function prive.chaque_minute() returns void language plpgsql security definer set search_path = '' as $$
declare n int; begin delete from prive.presences where vu_le < now() - interval '5 minutes';
  select count(*) into n from prive.presences where vu_le > now() - interval '90 seconds';
  update prive.reglages set total_public = case when n >= 5 then n end;
  insert into prive.frequentation values (date_trunc('hour', now()), n) on conflict (heure) do update set maximum = greatest(prive.frequentation.maximum, excluded.maximum);
  insert into prive.stats_jour (jour, pic) values (prive.jour(), n) on conflict (jour) do update set pic = greatest(prive.stats_jour.pic, excluded.pic);
  insert into prive.stats_salon (jour, salon_id, pic) select prive.jour(), salon_id, count(*) from prive.presences where vu_le > now() - interval '90 seconds' and salon_id is not null group by salon_id
    on conflict (jour, salon_id) do update set pic = greatest(prive.stats_salon.pic, excluded.pic); end $$;
-- Calcule les totaux d'une journée. Peut être rejouée sans effet de bord.
create function prive.agreger(p_jour date) returns void language plpgsql security definer set search_path = '' as $$
declare debut timestamptz := p_jour::timestamp at time zone 'Europe/Paris'; fin timestamptz := (p_jour + 1)::timestamp at time zone 'Europe/Paris'; begin
  insert into prive.stats_jour (jour) values (p_jour) on conflict do nothing;
  update prive.stats_jour set
    membres = case when p_jour = prive.jour() then (select count(*) from prive.comptes where statut = 'verifie') else membres end,
    messages = greatest(messages, (select count(*) from public.messages where cree_le >= debut and cree_le < fin)),
    actifs_jour = (select count(*) from prive.activite where jour = p_jour),
    actifs_7j = (select count(distinct user_id) from prive.activite where jour between p_jour - 6 and p_jour),
    actifs_30j = (select count(distinct user_id) from prive.activite where jour between p_jour - 29 and p_jour),
    base_7j = (select count(distinct user_id) from prive.activite where jour between p_jour - 13 and p_jour - 7),
    revenus_7j = (select count(distinct a.user_id) from prive.activite a join prive.activite b using (user_id) where a.jour between p_jour - 13 and p_jour - 7 and b.jour between p_jour - 6 and p_jour),
    base_30j = (select count(distinct user_id) from prive.activite where jour between p_jour - 59 and p_jour - 30),
    revenus_30j = (select count(distinct a.user_id) from prive.activite a join prive.activite b using (user_id) where a.jour between p_jour - 59 and p_jour - 30 and b.jour between p_jour - 29 and p_jour)
  where jour = p_jour;
  insert into prive.stats_salon (jour, salon_id, visiteurs, messages) select p_jour, s.id, (select count(*) from prive.activite_salon a where a.jour = p_jour and a.salon_id = s.id),
      (select count(*) from public.messages m where m.salon_id = s.id and m.cree_le >= debut and m.cree_le < fin) from public.salons s where s.etat = 'ouvert'
    on conflict (jour, salon_id) do update set visiteurs = greatest(prive.stats_salon.visiteurs, excluded.visiteurs), messages = greatest(prive.stats_salon.messages, excluded.messages);
end $$;
create function prive.purger() returns void language plpgsql security definer set search_path = '' as $$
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
create function public.serveur_fichiers_a_effacer() returns setof text language sql stable security definer set search_path = '' as $$
  select chemin from prive.fichiers_a_effacer union select name from storage.objects where bucket_id = 'justificatifs' and created_at < now() - interval '7 days' limit 500 $$;
create function public.serveur_fichiers_effaces(p_chemins text[]) returns void language sql security definer set search_path = '' as $$ delete from prive.fichiers_a_effacer where chemin = any (p_chemins) $$;

-- Réserve un lot pour cinq minutes : deux exécutions simultanées n'envoient jamais deux fois le même message
create function public.serveur_courriels_a_envoyer() returns table (id bigint, adresse text, pseudo text, genre text, motif text) language plpgsql security definer set search_path = '' as $$
begin if (select coalesce(sum(courriels), 0) from prive.stats_jour where jour = prive.jour()) >= 250 then return; end if; -- garde une marge pour les mots de passe oubliés
  return query with lot as (select c.id from prive.courriels c where c.pas_avant <= now() and c.essais < 5 order by c.id limit 20 for update skip locked),
    pris as (update prive.courriels c set essais = c.essais + 1, pas_avant = now() + interval '5 minutes' from lot where c.id = lot.id returning c.*)
    select p.id, u.email::text, pr.pseudo, p.genre, p.motif from pris p join auth.users u on u.id = p.user_id join public.profils pr on pr.id = p.user_id; end $$;
create function public.serveur_courriel_envoye(p_id bigint) returns void language plpgsql security definer set search_path = '' as $$
begin delete from prive.courriels where id = p_id; if found then perform prive.compter('courriels'); end if; end $$;

------------------------------------------------------------------ 8. Démarrage (SQL Editor uniquement)
create function prive.premiere_invitation() returns text language plpgsql set search_path = '' as $$
declare v text := prive.nouveau_code('CAS'); begin
  if exists (select 1 from prive.comptes where administrateur) then raise exception 'Un administrateur existe déjà'; end if;
  insert into prive.invitations (code_hash, genre, expire_le) values (prive.hacher(v), 'fondateur', now() + interval '2 days'); return v; end $$;
create function prive.nommer_premier_admin(p_pseudo text) returns text language plpgsql set search_path = '' as $$
declare v uuid; begin if exists (select 1 from prive.comptes where administrateur) then raise exception 'Un administrateur existe déjà'; end if;
  select p.id into strict v from public.profils p join auth.users u on u.id = p.id join prive.invitations i on i.utilise_par = p.id and i.genre = 'fondateur' where p.pseudo = p_pseudo and u.email_confirmed_at is not null;
  update prive.comptes set statut = 'verifie', administrateur = true, habilite = true, methode = 'fondateur', verifie_le = now() where id = v; return p_pseudo || ' est administrateur'; end $$;

------------------------------------------------------------------ 9. Temps réel : réception seule
-- Aucune règle « insert » : un navigateur ne peut rien émettre, donc ni faux message ni usurpation.
create policy caserne_recevoir on realtime.messages for select to authenticated using (extension = 'broadcast' and (
  (select realtime.topic()) = 'membre:' || (select auth.uid())
  or ((select prive.acces_conversations()) and ((select realtime.topic()) = 'caserne'
    or exists (select 1 from public.salons s where 'salon:' || s.id = (select realtime.topic()))))));

------------------------------------------------------------------ 10. Justificatifs : espace privé
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values ('justificatifs', 'justificatifs', false, 3145728, array['image/jpeg','image/png','image/webp']);
create function prive.peut_deposer(p_nom text) returns boolean language sql stable security definer set search_path = '' as $$
  select p_nom ~ ('^' || auth.uid() || '/[0-9a-f-]{36}$') and exists (select 1 from prive.comptes c join auth.users u on u.id = c.id where c.id = auth.uid() and c.statut = 'en_attente' and u.email_confirmed_at is not null)
    and (select count(*) from storage.objects where bucket_id = 'justificatifs' and name like auth.uid() || '/%') < 3 $$;
create function prive.peut_lire(p_nom text) returns boolean language sql stable security definer set search_path = '' as $$
  select prive.est_habilite() and exists (select 1 from prive.acces_justificatifs a where a.lecteur = auth.uid() and a.fichier = p_nom and a.expire_le > now()) $$;
create policy caserne_deposer on storage.objects for insert to authenticated with check (bucket_id = 'justificatifs' and prive.peut_deposer(name));
create policy caserne_lire on storage.objects for select to authenticated using (bucket_id = 'justificatifs' and prive.peut_lire(name));

------------------------------------------------------------------ 11. Exécution des fonctions : liste blanche
do $$ declare f record; begin
  for f in select p.oid::regprocedure as s, n.nspname, p.proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'prive' or (n.nspname = 'public' and p.proowner = (select oid from pg_roles where rolname = current_user) and p.prosrc like '%prive.%' or n.nspname = 'public' and p.proname = 'quitter') loop
    execute format('revoke all on function %s from public, anon, authenticated, service_role', f.s);
    if f.nspname = 'public' and f.proname like 'serveur\_%' then execute format('grant execute on function %s to service_role', f.s);
    elsif f.nspname = 'public' then execute format('grant execute on function %s to authenticated', f.s); end if;
  end loop; end $$;
grant execute on function public.presents_total() to anon;
grant execute on function prive.acces_conversations(), prive.signaler_message(bigint, text), prive.profil_visible(uuid), prive.limite_conservation(), prive.peut_deposer(text), prive.peut_lire(text) to authenticated;
commit;
