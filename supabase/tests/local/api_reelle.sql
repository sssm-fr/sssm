-- Rôles de connexion de l'API, tels que Supabase les règle : l'API se connecte en « authenticator », qui charge safeupdate.
-- UPDATE et DELETE sans WHERE sont alors refusés (21000), y compris à l'intérieur des fonctions SECURITY DEFINER.
create role authenticator login noinherit; grant anon, authenticated, service_role to authenticator;
alter role authenticator set session_preload_libraries = 'safeupdate'; alter role authenticator set statement_timeout = '8s'; alter role authenticator set lock_timeout = '8s';
alter role anon set statement_timeout = '3s'; alter role authenticated set statement_timeout = '8s';
