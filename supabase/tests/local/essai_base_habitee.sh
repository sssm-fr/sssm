#!/usr/bin/env bash
# Lance securite.sql sur une base contenant déjà des comptes, puis vérifie que TOUTE la base est identique avant et après.
#   HABILITES=1|2   nombre de personnes réellement habilitées      PLEINE=1   beaucoup de vie : salons, messages, présents, signalements
set -euo pipefail
I="$(cd "$(dirname "$0")" && pwd)"; T="$(mktemp)"; J="$(mktemp)"; trap 'rm -f "$T" "$J"' EXIT
{ cat <<'S'
create function pg_temp.inscrire(p text, c text, m text) returns uuid language plpgsql as $$ declare u uuid := gen_random_uuid(); begin
  insert into auth.users (id, aud, role, email, raw_user_meta_data, email_confirmed_at) values (u, 'authenticated', 'authenticated', u || '@reel.invalid', jsonb_build_object('pseudo', p, 'metier', m, 'code', c, 'charte', prive.charte_en_vigueur()::text), now()); return u; end $$;
select pg_temp.inscrire('Patron', prive.premiere_invitation(), 'medecin') is not null; select prive.nommer_premier_admin('Patron');
S
[ -n "${PLEINE:-}" ] && cat <<'S'
update prive.reglages set ouvert = true, inscriptions_ouvertes = true, capacite = 12, conservation_jours = 30, messages_par_minute = 3;
alter table prive.comptes disable trigger exiger_preuve; -- anciens comptes validés par simple e-mail
do $$ declare n text; c text; u uuid; i int := 0; begin foreach n in array array['Alice','Bruno','Chloé','Modo','Habile','Filleul','Emma','David'] loop i := i + 1; c := prive.nouveau_code('CAS');
  insert into prive.invitations (code_hash, genre, expire_le) values (prive.hacher(c), 'invitation', now() + interval '1 day'); u := pg_temp.inscrire(n, c, case when i < 7 then 'infirmier' else 'medecin' end);
  if i < 8 then update prive.comptes set statut = 'verifie', verifie_le = now(), methode = 'mail' where id = u; insert into prive.presences (user_id) values (u); insert into prive.activite values (prive.jour(), u); end if;
  insert into public.messages (salon_id, auteur_id, texte, cree_le) select id, u, 'vrai message', now() - interval '20 days' from public.salons where code = 'cafe';
  if i > 5 then insert into prive.courriels (user_id, genre) values (u, 'acceptation'); end if; end loop; end $$;
alter table prive.comptes enable trigger exiger_preuve; update prive.comptes set statut = 'banni', verifie_le = null where id = (select id from public.profils where pseudo = 'David'); update public.salons set etat = 'ouvert' where code = 'pharmaciens';
insert into prive.signalements (message_id, auteur_id, par, salon, texte, motif) select m.id, m.auteur_id, (select id from public.profils where pseudo = 'Alice'), 'x', m.texte, 'spam' from public.messages m order by m.id desc limit 1;
insert into prive.domaines values ('sdis-reel.example'); insert into prive.alertes values ('quotidien', now() - interval '1 day'); insert into prive.fichiers_a_effacer values ('vrai/fichier'); select prive.purger();
S
[ "${HABILITES:-1}" = 2 ] && echo "update prive.comptes set verificateur = true, habilite = true where id = (select id from public.profils where pseudo = 'Habile');"
echo "select 'comptes réels', count(*), count(*) filter (where habilite) from prive.comptes;"; } > "$T"
E='select md5(string_agg(l, chr(10) order by l)) as :v from ('; tables="$(cat <<'S'
select string_agg(format('select %L || t::text l from %I.%I t', n.nspname || '.' || c.relname || ' ', n.nspname, c.relname), ' union all ') as req from pg_class c join pg_namespace n on n.oid = c.relnamespace where c.relkind = 'r' and n.nspname in ('auth','public','prive','storage') \gset
S
)"
{ echo "$tables"; echo "select md5(string_agg(l, chr(10) order by l)) as avant, count(*) as lignes from (:req) x \\gset"; echo "\\i $I/../securite.sql"
  echo "select md5(string_agg(l, chr(10) order by l)) as apres from (:req) x \\gset"; echo "select case when :'avant' = :'apres' then 'BASE IDENTIQUE (' || :'lignes' || ' lignes)' else 'BASE MODIFIÉE' end;"; } > "$J"
LIGNES=8 TESTS="$J" "$I/lancer.sh" "$T"
