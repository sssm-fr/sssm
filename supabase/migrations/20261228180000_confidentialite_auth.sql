-- La Caserne : correctif n° 2 (version 2), pour la base DÉJÀ installée. Remplace la version 1, qui ne doit pas être exécutée.
-- À lancer après diagnostic_confidentialite.sql. Peut être relancé sans risque. Retour en arrière : retour_confidentialite.sql.
--
-- A. DONNÉES REDONDANTES  auth.identities : copie du pseudonyme, de la profession, du code et de l'accord à la charte. Effacée, puis plus jamais écrite.
-- B. TRACES DE SÉCURITÉ   auth.audit_log_entries : connexions, mots de passe, double authentification, comptes. Six mois, y compris après la suppression du compte.
-- C. JOURNAL APPLICATIF   prive.journal : décisions de l'équipe. Un an, inchangé.
-- Ce script n'efface AUCUNE trace B ni C. Seules les copies A disparaissent à l'exécution.
begin;
do $$ begin -- en cas de problème, s'arrête ici sans avoir rien changé
  if to_regprocedure('prive.purger_journal_auth()') is not null then raise exception 'La version 1 est installée : exécutez d''abord retour_confidentialite.sql. Rien n''a été modifié.'; end if;
  if not (has_table_privilege('auth.identities', 'TRIGGER') and has_table_privilege('auth.identities', 'UPDATE') and has_table_privilege('auth.audit_log_entries', 'SELECT') and has_table_privilege('auth.audit_log_entries', 'DELETE')) then
    raise exception 'Droits insuffisants sur les tables de Supabase Auth. Rien n''a été modifié.'; end if;
  if exists (select 1 from prive.comptes where charte_acceptee_le is null) then raise exception 'Un compte n''a pas de date d''acceptation de la charte. Rien n''a été modifié.'; end if;
end $$;

------------------------------------------------------------------ A. Copies redondantes
-- Ne retire que quatre clés, toutes écrites par notre page. Tout le reste passe tel quel, y compris ce que Supabase ajouterait un jour.
-- Aucune erreur ne remonte : si Supabase change cette table, le nettoyage cesse, mais personne n'est empêché de se connecter.
create or replace function prive.nettoyer_identite() returns trigger language plpgsql set search_path = '' as $$
begin
  if new.provider = 'email' and jsonb_typeof(new.identity_data) = 'object' then new.identity_data := new.identity_data - array['pseudo', 'metier', 'code', 'charte']; end if;
  return new;
exception when others then return new; end $$;
revoke all on function prive.nettoyer_identite() from public, anon, authenticated, service_role;
do $$ begin
  -- Sans liste de colonnes : une règle liée à une colonne bloquerait une future migration de Supabase sur celle-ci
  if not exists (select 1 from pg_trigger where tgname = 'caserne_identite' and tgrelid = 'auth.identities'::regclass) then
    create trigger caserne_identite before insert or update on auth.identities for each row execute function prive.nettoyer_identite(); end if;
end $$;
update auth.identities set identity_data = identity_data - array['pseudo', 'metier', 'code', 'charte']
  where provider = 'email' and jsonb_typeof(identity_data) = 'object' and identity_data ?| array['pseudo', 'metier', 'code', 'charte'];

------------------------------------------------------------------ B. Traces de sécurité
-- Préservation en cas d'incident : tant qu'elle est active, rien de ce qu'elle couvre n'est effacé.
create table if not exists prive.preservations (
  id bigint generated always as identity primary key,
  motif text not null check (length(trim(motif)) between 5 and 200),  -- référence de l'incident, sans nom ni adresse
  depuis timestamptz not null, jusqua timestamptz not null default 'infinity',
  compte uuid,                                                        -- facultatif ; sans lien avec le compte, qui peut disparaître
  ouverte_le timestamptz not null default now(), levee_le timestamptz,
  check (jusqua > depuis)
);
alter table prive.preservations enable row level security;
revoke all on prive.preservations from public, anon, authenticated, service_role;
create or replace function prive.est_preserve(p_quand timestamptz, p_contenu text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from prive.preservations p where p.levee_le is null and p_quand between p.depuis and p.jusqua and (p.compte is null or strpos(p_contenu, p.compte::text) > 0)) $$;
create or replace function prive.preserver_traces(p_motif text, p_depuis timestamptz, p_jusqua timestamptz default 'infinity', p_compte uuid default null) returns bigint language plpgsql security definer set search_path = '' as $$
declare v bigint; begin insert into prive.preservations (motif, depuis, jusqua, compte) values (p_motif, p_depuis, p_jusqua, p_compte) returning id into v;
  perform prive.noter('administration', 'traces préservées', p_compte, 'n° ' || v || ' : ' || p_motif); return v; end $$;
create or replace function prive.lever_preservation(p_id bigint) returns void language plpgsql security definer set search_path = '' as $$
begin update prive.preservations set levee_le = now() where id = p_id and levee_le is null; if not found then raise exception 'Préservation introuvable ou déjà levée'; end if;
  perform prive.noter('administration', 'préservation levée', null, 'n° ' || p_id); end $$;

-- L'effacement ne dépend QUE de l'ancienneté : jamais de l'absence d'acteur, ni de la disparition du compte.
-- Le renouvellement automatique de session (un événement toutes les dix minutes et par personne) est gardé 30 jours. Toute action inconnue suit la règle des six mois.
create or replace function prive.purger_traces() returns bigint language plpgsql security definer set search_path = '' as $$
declare n bigint; begin
  delete from auth.audit_log_entries a where a.created_at < now() - case when a.payload ->> 'action' = 'token_refreshed' then interval '30 days' else interval '6 months' end
    and not prive.est_preserve(a.created_at, a.payload::text);
  get diagnostics n = row_count; return n; end $$;

-- Lecture motivée, inscrite au journal applicatif
create or replace function prive.consulter_traces(p_motif text, p_depuis timestamptz, p_jusqua timestamptz default 'infinity', p_compte uuid default null)
  returns table (le timestamptz, action text, acteur text, adresse text, ip text, details json) language plpgsql security definer set search_path = '' as $$
begin if length(trim(coalesce(p_motif, ''))) < 5 then raise exception 'Indiquez le motif de la consultation'; end if;
  perform prive.noter('administration', 'traces de sécurité consultées', p_compte, left(p_motif, 200));
  return query select a.created_at, a.payload ->> 'action', a.payload ->> 'actor_id', a.payload ->> 'actor_username', a.ip_address::text, a.payload -> 'traits'
    from auth.audit_log_entries a where a.created_at between p_depuis and p_jusqua and (p_compte is null or strpos(a.payload::text, p_compte::text) > 0) order by a.created_at; end $$;

------------------------------------------------------------------ C. Journal applicatif : même protection en cas d'incident
create or replace function prive.proteger_journal() returns trigger language plpgsql security definer set search_path = '' as $$
begin if prive.est_preserve(old.le, concat_ws(' ', old.acteur, old.cible)) then return null; end if; return old; end $$;
drop trigger if exists proteger_journal on prive.journal;
create trigger proteger_journal before delete on prive.journal for each row execute function prive.proteger_journal();

do $$ declare f regprocedure; begin foreach f in array array['prive.est_preserve(timestamptz,text)', 'prive.preserver_traces(text,timestamptz,timestamptz,uuid)', 'prive.lever_preservation(bigint)', 'prive.purger_traces()',
    'prive.consulter_traces(text,timestamptz,timestamptz,uuid)', 'prive.proteger_journal()']::regprocedure[] loop execute format('revoke all on function %s from public, anon, authenticated, service_role', f); end loop;
  if to_regprocedure('cron.schedule(text,text,text)') is not null then perform cron.schedule('caserne-traces', '37 3 * * *', 'select prive.purger_traces()'); end if;
end $$;
commit;

-- Contrôle, en lecture seule. N'affiche aucune donnée personnelle.
select 'A. Copies redondantes restantes' as controle, count(*)::text as resultat, '0' as attendu from auth.identities where identity_data ?| array['pseudo', 'metier', 'code', 'charte']
union all select 'A. Identités dont l''e-mail est intact', count(*)::text, (select count(*)::text from auth.identities where provider = 'email') from auth.identities i join auth.users u on u.id = i.user_id and u.email = i.identity_data ->> 'email' where i.provider = 'email'
union all select 'A. Règle de nettoyage active', count(*)::text, '1' from pg_trigger where tgname = 'caserne_identite' and tgrelid = 'auth.identities'::regclass and tgenabled = 'O'
union all select 'Charte : comptes ayant une date d''acceptation', count(charte_acceptee_le)::text, count(*)::text from prive.comptes
union all select 'B. Traces que la purge effacerait aujourd''hui', count(*)::text, '0' from auth.audit_log_entries a where a.created_at < now() - case when a.payload ->> 'action' = 'token_refreshed' then interval '30 days' else interval '6 months' end
union all select 'B. Traces lisibles par les membres ou les visiteurs', case when has_table_privilege('authenticated', 'auth.audit_log_entries', 'select') or has_table_privilege('anon', 'auth.audit_log_entries', 'select') then 'droit accordé, à examiner' else 'non' end, 'non';
