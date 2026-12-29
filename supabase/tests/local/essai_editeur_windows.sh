#!/usr/bin/env bash
# Reproduit l'échec du 29 décembre 2026 : ancien correctif reçu avec des fins de ligne Windows. Vérifie qu'il n'en reste rien, puis que le nouveau passe.
set -euo pipefail
I="$(cd "$(dirname "$0")" && pwd)"; R="$I/../.."; W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
crlf() { sed 's/\r$//; s/$/\r/' "$1" > "$2"; }
git -C "$R" show 29515b5:./migrations/20261229180000_admission.sql > "$W/a.sql"; crlf "$W/a.sql" "$W/ancien.sql"
crlf "$R/migrations/20261229180000_admission.sql" "$W/nouveau.sql"; for n in 20261229230000_charte 20261229240000_complements; do crlf "$R/migrations/$n.sql" "$W/$n.sql"; done; crlf "$R/diagnostic_charte.sql" "$W/diag.sql"; crlf "$R/tests/securite.sql" "$W/securite.sql"
sed "s/l'infirmier/l'infirmière/; s/La Caserne/La  Caserne/" "$W/nouveau.sql" > "$W/altere.sql"
cat > "$W/etat.sql" <<'Q'
\set QUIET 1
select md5(string_agg(x, '|' order by x)) from (
  select 'f' || p.oid::regprocedure || md5(p.prosrc) || coalesce(p.proacl::text, '') as x from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname in ('prive','public')
  union all select 'c' || table_schema || table_name || column_name || data_type || coalesce(column_default, '') || is_nullable from information_schema.columns where table_schema in ('prive','public','storage')
  union all select 'k' || conrelid::regclass || conname || pg_get_constraintdef(oid) from pg_constraint where connamespace in ('prive'::regnamespace, 'public'::regnamespace)
  union all select 't' || tgrelid::regclass || tgname from pg_trigger where not tgisinternal union all select 'p' || tablename || policyname || coalesce(qual, '') from pg_policies
  union all select 'd' || x.* from (select to_jsonb(t)::text from prive.comptes t union all select to_jsonb(t)::text from prive.chartes t union all select to_jsonb(t)::text from prive.domaines t union all select to_jsonb(t)::text from prive.reglages t) x) z \gset e_
Q
{ echo '\set ON_ERROR_STOP 0'; echo "\\i $W/etat.sql"; echo '\set avant :e_md5'; echo "\\i $W/ancien.sql"; echo 'rollback;'; echo "\\i $W/etat.sql"
  echo "select case when :'avant' = :'e_md5' then 'ok  ' else 'ÉCHEC ' end || 'après l''échec, structure, fonctions, droits et données identiques';"; echo "\\i $W/diag.sql"
  echo "\\i $W/altere.sql"; echo 'rollback;'; echo "\\i $W/etat.sql"; echo "select case when :'avant' = :'e_md5' then 'ok  ' else 'ÉCHEC ' end || 'texte altéré : installation refusée, rien ne reste';"
  echo "\\i $W/nouveau.sql"; echo "select case when count(*) = 3 and bool_and(encode(sha256(convert_to(charte || confidentialite, 'UTF8')), 'hex') = empreinte and position(chr(13) in charte || confidentialite) = 0) and min(empreinte) filter (where version = 1) = 'e86e2dd91312085fc2e998df1a1ae27a6e0546af2ecbba60d131363cc79b5361' then 'ok  ' else 'ÉCHEC ' end || 'nouveau correctif : trois versions archivées, empreintes historiques inchangées' from prive.chartes;"
  echo "\\i $W/20261229230000_charte.sql"; echo "\\i $W/20261229240000_complements.sql"; echo "\\i $W/securite.sql"; } > "$W/t.sql"
cat > "$W/base.sql" <<'Q'
do $$ declare u uuid := gen_random_uuid(); begin insert into auth.users (id, aud, role, email, raw_user_meta_data, email_confirmed_at) values (u, 'authenticated', 'authenticated', 'p@reel.invalid', jsonb_build_object('pseudo', 'Patron', 'metier', 'medecin', 'code', prive.premiere_invitation(), 'charte', prive.charte_en_vigueur()::text), now()); perform prive.nommer_premier_admin('Patron'); end $$;
Q
s="$(WINDOWS=2 MIGRATIONS=7 TESTS="$W/t.sql" LIGNES=9000 "$I/lancer.sh" "$W/base.sql" 2>&1)"
grep -c "texte_conforme\"" <<<"$s" | sed 's/^/contrôle texte_conforme déclenché, fois : /'; grep -E "^ok  |ÉCHEC|^[123]\. |Tout est conforme" <<<"$s"; ! grep -q "ÉCHEC" <<<"$s"
