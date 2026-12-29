-- Imitation MINIMALE de Supabase pour tester sur un Postgres ordinaire. Ne jamais l'exécuter dans un vrai projet.
create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
create role proprietaire login bypassrls createrole; grant anon, authenticated, service_role to proprietaire;
grant all on schema public to proprietaire; grant usage on schema public to anon, authenticated, service_role;
do $$ begin execute format('grant create on database %I to proprietaire', current_database()); end $$;
create schema auth authorization proprietaire; create schema storage authorization proprietaire; create schema realtime authorization proprietaire;
grant usage on schema auth, storage, realtime to anon, authenticated, service_role;
set role proprietaire;
-- Pire cas : anciens réglages Supabase, où tout nouvel objet de « public » est ouvert à l'API
alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
alter default privileges in schema public grant all on functions to anon, authenticated, service_role;
create table auth.users (id uuid primary key default gen_random_uuid(), aud text, role text, email text unique, raw_user_meta_data jsonb, email_confirmed_at timestamptz, created_at timestamptz default now());
create table auth.sessions (id uuid primary key default gen_random_uuid(), user_id uuid references auth.users on delete cascade);
create table auth.mfa_factors (id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users on delete cascade, factor_type text not null default 'totp', status text not null);
create table auth.identities (id uuid primary key default gen_random_uuid(), provider_id text not null, user_id uuid not null references auth.users on delete cascade, identity_data jsonb not null, provider text not null,
  last_sign_in_at timestamptz, created_at timestamptz, updated_at timestamptz, email text generated always as (lower(identity_data ->> 'email')) stored, unique (provider_id, provider));
create table auth.audit_log_entries (instance_id uuid, id uuid primary key, payload json, created_at timestamptz, ip_address varchar(64) not null default '');
create function auth.jwt() returns jsonb language sql stable as $$ select coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb $$;
create function auth.uid() returns uuid language sql stable as $$ select nullif(auth.jwt() ->> 'sub', '')::uuid $$;
create table storage.buckets (id text primary key, name text, public boolean, file_size_limit bigint, allowed_mime_types text[]);
create table storage.objects (id uuid primary key default gen_random_uuid(), bucket_id text references storage.buckets, name text, owner_id text, metadata jsonb, created_at timestamptz default now(), unique (bucket_id, name));
alter table storage.objects enable row level security; grant all on storage.objects to anon, authenticated, service_role;
create table realtime.messages (id uuid default gen_random_uuid(), topic text, extension text, payload jsonb, event text, private boolean, inserted_at timestamptz default now());
alter table realtime.messages enable row level security; grant select, insert on realtime.messages to anon, authenticated;
create function realtime.topic() returns text language sql stable as $$ select nullif(current_setting('realtime.topic', true), '') $$;
create function realtime.send(payload jsonb, event text, topic text, private boolean default true) returns void language sql security definer as $$ insert into realtime.messages (payload, event, topic, private, extension) values ($1, $2, $3, $4, 'broadcast') $$;
