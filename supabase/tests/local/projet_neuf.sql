-- Rend l'imitation fidèle à un VRAI projet Supabase tout neuf (à exécuter en super-utilisateur, avant la migration) :
-- 1. realtime.messages est découpée par jour, et aucune partition n'existe avant la première connexion d'un navigateur ;
-- 2. realtime.send avale l'échec et n'émet qu'un avertissement ;
-- 3. l'option « Enable automatic RLS » ajoute public.rls_auto_enable(), exécutable par tous.
drop function realtime.send(jsonb, text, text, boolean); drop table realtime.messages;
create table realtime.messages (id uuid not null default gen_random_uuid(), topic text not null, extension text not null, payload jsonb, event text, private boolean, inserted_at timestamp not null default now(), primary key (id, inserted_at)) partition by range (inserted_at);
alter table realtime.messages owner to proprietaire; alter table realtime.messages enable row level security; grant select, insert on realtime.messages to anon, authenticated;
create function realtime.send(payload jsonb, event text, topic text, private boolean default true) returns void language plpgsql as $$ begin
  begin execute format('set local realtime.topic to %L', topic); insert into realtime.messages (payload, event, topic, private, extension) values (payload, event, topic, private, 'broadcast');
  exception when others then raise warning 'WarnSendingBroadcastMessage: %', sqlerrm; end; end $$;
alter function realtime.send(jsonb, text, text, boolean) owner to proprietaire;
create function public.rls_auto_enable() returns event_trigger language plpgsql security definer set search_path = 'pg_catalog' as $$ declare c record; begin
  for c in select * from pg_event_trigger_ddl_commands() where command_tag in ('CREATE TABLE','CREATE TABLE AS','SELECT INTO') and object_type in ('table','partitioned table') and schema_name = 'public' loop
    execute format('alter table if exists %s enable row level security', c.object_identity); end loop; end $$;
create event trigger ensure_rls on ddl_command_end when tag in ('CREATE TABLE','CREATE TABLE AS','SELECT INTO') execute function public.rls_auto_enable();
