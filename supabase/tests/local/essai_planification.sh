#!/usr/bin/env bash
# Exécute planification.sql avec des doublures de Vault, pg_cron et pg_net, deux fois, puis relance tous les tests de sécurité.
set -euo pipefail
R="$(cd "$(dirname "$0")/../.." && pwd)"; T="$(mktemp)"; trap 'rm -f "$T"' EXIT
{ cat <<'S'
create schema vault; create table vault.decrypted_secrets (name text, decrypted_secret text); create schema cron; create table cron.job (jobname text primary key, schedule text, command text, active boolean default true); create table cron.job_run_details (end_time timestamptz);
create function cron.schedule(a text, b text, c text) returns bigint language sql as $$ insert into cron.job values (a, b, c) on conflict (jobname) do update set schedule = b, command = c; select 1::bigint $$;
create schema net; create table net.appels (url text, headers jsonb); create function net.http_post(url text, body jsonb default '{}', params jsonb default '{}', headers jsonb default '{}', timeout_milliseconds int default 2000) returns bigint language sql as $$ insert into net.appels values (url, headers); select 1::bigint $$;
S
P="$(grep -v '^create extension' "$R/planification.sql")"
echo "do \$essai\$ begin execute \$corps\$ $(sed -n '/^do \$\$ begin/,/^end \$\$;/p' <<<"$P") \$corps\$; raise exception 'secret absent accepté'; exception when others then if sqlerrm not like 'Secret%' then raise; end if; end \$essai\$;"
echo "insert into vault.decrypted_secrets values ('caserne_taches', repeat('s', 40));"; echo "$P"; echo "$P"
cat <<'S'
do $$ declare j record; begin for j in select command from cron.job loop execute j.command; end loop; end $$; select 'appels sans travail', count(*) from net.appels;
insert into prive.fichiers_a_effacer values ('x'); do $$ declare j record; begin for j in select command from cron.job loop execute j.command; end loop; end $$; select 'appels avec un fichier', count(*), max(url), bool_and(headers ->> 'x-caserne' = repeat('s', 40)) from net.appels;
select 'secret visible dans les tâches', count(*) from cron.job where command like '%ssss%'; delete from prive.fichiers_a_effacer; delete from prive.stats_jour; delete from prive.stats_salon; delete from prive.frequentation;
S
} > "$T"; NEUF=1 "$R/tests/local/lancer.sh" "$T"
