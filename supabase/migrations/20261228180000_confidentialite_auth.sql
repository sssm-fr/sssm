-- La Caserne : correctif n° 2, confidentialité des données gardées par Supabase Auth. Pour la base DÉJÀ installée.
-- Ne supprime aucun compte, aucune session, aucune double authentification. Peut être relancé sans risque.
-- 1. auth.identities garde une copie du pseudonyme, de la profession, du code d'invitation et de l'accord à la charte : on ne l'écrit plus, et on efface l'existante.
-- 2. auth.audit_log_entries garde l'adresse e-mail et l'adresse IP, même après le départ d'un membre : effacement au départ, et 30 jours au plus.
begin;
do $$ begin -- en cas de droit manquant, s'arrête ici sans avoir rien changé
  if not (has_table_privilege('auth.identities', 'TRIGGER')
      and has_table_privilege('auth.identities', 'UPDATE') and has_table_privilege('auth.audit_log_entries', 'DELETE')) then
    raise exception 'Droits insuffisants sur les tables de Supabase Auth. Rien n''a été modifié.'; end if;
end $$;

create or replace function prive.nettoyer_identite() returns trigger language plpgsql set search_path = '' as $$
begin new.identity_data := new.identity_data - array['pseudo', 'metier', 'code', 'charte']; return new; end $$;
revoke all on function prive.nettoyer_identite() from public, anon, authenticated, service_role;
do $$ begin
  if not exists (select 1 from pg_trigger where tgname = 'caserne_identite' and tgrelid = 'auth.identities'::regclass) then
    create trigger caserne_identite before insert or update of identity_data on auth.identities for each row execute function prive.nettoyer_identite();
  end if;
end $$;
update auth.identities set identity_data = identity_data - array['pseudo', 'metier', 'code', 'charte'] where identity_data ?| array['pseudo', 'metier', 'code', 'charte'];

-- Au départ d'un membre : même fonction qu'avant, plus l'effacement de ses traces dans le journal d'Auth
create or replace function prive.avant_depart() returns trigger language plpgsql security definer set search_path = '' as $$
begin insert into prive.fichiers_a_effacer (chemin) select fichier from prive.demandes where user_id = old.id and fichier is not null on conflict do nothing;
  begin delete from auth.audit_log_entries where payload ->> 'actor_id' = old.id::text; exception when insufficient_privilege then null; end; -- la purge quotidienne reste la seconde barrière
  perform prive.compter('departs'); return old; end $$;

-- Chaque jour : plus de 30 jours, ou compte qui n'existe plus
create or replace function prive.purger_journal_auth() returns void language sql security definer set search_path = '' as $$
  delete from auth.audit_log_entries a where a.created_at < now() - interval '30 days' or not exists (select 1 from auth.users u where u.id::text = a.payload ->> 'actor_id') $$;
revoke all on function prive.purger_journal_auth() from public, anon, authenticated, service_role;
select prive.purger_journal_auth();
do $$ begin
  if to_regprocedure('cron.schedule(text,text,text)') is not null then perform cron.schedule('caserne-journal-auth', '37 3 * * *', 'select prive.purger_journal_auth()'); end if;
end $$;
commit;

-- Contrôle, en lecture seule. N'affiche aucune donnée personnelle.
select 'Identités contenant pseudonyme, profession, code ou charte' as controle, count(*)::text as resultat, '0' as attendu from auth.identities where identity_data ?| array['pseudo', 'metier', 'code', 'charte']
union all select 'Identités dont l''e-mail est intact', count(*)::text, (select count(*)::text from auth.identities) from auth.identities i join auth.users u on u.id = i.user_id and u.email = i.identity_data ->> 'email'
union all select 'Règle de nettoyage active', count(*)::text, '1' from pg_trigger where tgname = 'caserne_identite' and tgrelid = 'auth.identities'::regclass and tgenabled = 'O'
union all select 'Comptes Auth contenant pseudonyme, profession, code ou charte', count(*)::text, '0' from auth.users where raw_user_meta_data ?| array['pseudo', 'metier', 'code', 'charte']
union all select 'Traces de comptes disparus dans le journal d''Auth', count(*)::text, '0' from auth.audit_log_entries a where not exists (select 1 from auth.users u where u.id::text = a.payload ->> 'actor_id');
