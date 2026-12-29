#!/usr/bin/env bash
# Imite la vraie base avant installation : version bêta en place, administrateur fondateur, dossier dont la protection judiciaire vient d'être levée.
# Installe les deux correctifs, régularise, entretient, puis vérifie que ni le fondateur ni le dossier n'ont changé. Va aussi jusqu'au retour en arrière.
set -euo pipefail
I="$(cd "$(dirname "$0")" && pwd)"; R="$I/../.."; W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
sed "s/agir text := 'non'/agir text := 'oui'/" "$R/regularisation_mail.sql" > "$W/agir.sql"
cat > "$W/avant.sql" <<'Q'
create function pg_temp.inscrire(p text, c text) returns uuid language plpgsql as $$ declare u uuid := gen_random_uuid(); begin
  insert into auth.users (id, aud, role, email, raw_user_meta_data, email_confirmed_at) values (u, 'authenticated', 'authenticated', u || '@reel.invalid', jsonb_build_object('pseudo', p, 'metier', 'medecin', 'code', c, 'charte', prive.charte_en_vigueur()::text), now()); return u; end $$;
create function pg_temp.moi(p text) returns void language sql as $$ select set_config('request.jwt.claims', json_build_object('sub', id, 'role', 'authenticated', 'aal', 'aal2')::text, false) from public.profils where pseudo = p $$;
select pg_temp.inscrire('Patron', prive.premiere_invitation()) is not null; select prive.nommer_premier_admin('Patron'); insert into auth.mfa_factors (user_id, status) select id, 'verified' from prive.comptes;
update prive.reglages set ouvert = true, inscriptions_ouvertes = true;
do $$ declare n text; c text; u uuid; begin foreach n in array array['Mail','Echu','Suspendu','Banni'] loop c := prive.nouveau_code('CAS'); insert into prive.invitations (code_hash, genre, expire_le) values (prive.hacher(c), 'invitation', now() + interval '1 day');
  u := pg_temp.inscrire(n, c); update prive.comptes set verifie_le = now(), methode = 'mail', statut = case n when 'Mail' then 'verifie' when 'Banni' then 'banni' else 'suspendu' end, suspendu_jusqu_a = case n when 'Echu' then now() - interval '1 minute' when 'Suspendu' then now() + interval '1 day' end where id = u;
  insert into public.messages (salon_id, auteur_id, texte) select id, u, 'message de ' || n from public.salons where code = 'cafe'; end loop; end $$;
update prive.reglages set inscriptions_ouvertes = false;
insert into prive.signalements (message_id, auteur_id, par, salon, texte, motif) select m.id, m.auteur_id, (select id from public.profils where pseudo = 'Patron'), 'Café', m.texte, 'propos' from public.messages m order by m.id limit 1;
select pg_temp.moi('Patron');
select preserver_signalement((select max(id) from prive.signalements), 'propos', 'dossier fictif', 90, 2);
select poser_preservation_judiciaire((select id from prive.dossiers_preuves), 'référence fictive');
select lever_preservation_judiciaire((select id from prive.dossiers_preuves), 'simulation terminée, levée volontaire');
update prive.preservations_judiciaires set levee_le = now() - interval '40 minutes';
create table public.temoin (cle text, val text);
create function public.temoins() returns table (cle text, val text) language sql as $$
  select 'fondateur', md5((to_jsonb(c) - 'a_prouver_depuis')::text) from prive.comptes c where administrateur
  union all select 'compte de connexion du fondateur', md5(to_jsonb(u)::text) from auth.users u join prive.comptes c using (id) where c.administrateur
  union all select 'double authentification du fondateur', md5(to_jsonb(f)::text) from auth.mfa_factors f
  union all select 'dossier', string_agg(md5((to_jsonb(d) - 'pieces_initiales')::text), ',') from prive.dossiers_preuves d
  union all select 'copies et empreintes', string_agg(md5(to_jsonb(p)::text), ',' order by to_jsonb(p)::text) from prive.preuves p
  union all select 'preservation levée', string_agg(md5(to_jsonb(p)::text), ',') from prive.preservations_judiciaires p $$;
insert into public.temoin select * from public.temoins();
Q
verif="select case when t.val is not null and t.val = n.val then 'ok  ' else 'ÉCHEC ' end || :'etape' || ' : ' || t.cle || ' inchangé' from public.temoin t left join public.temoins() n using (cle);"
{ echo '\set ON_ERROR_STOP 1'; echo '\o /dev/null'
  echo "\\i $R/migrations/20261229140000_moderation.sql"; echo "\\i $R/migrations/20261229180000_admission.sql"; echo '\o'; echo "\\set etape 'correctifs installés'"; echo "$verif"
  echo "\\o /dev/null"; echo "\\i $W/agir.sql"; echo "select prive.purger();"; echo '\o'; echo "\\set etape 'régularisation et entretien'"; echo "$verif"
  cat <<'Q'
select case when string_agg(pseudo || '=' || statut, ' ' order by pseudo) = 'Banni=banni Echu=en_attente Mail=en_attente Patron=verifie Suspendu=suspendu' then 'ok  ' else 'ÉCHEC ' end || 'anciens comptes : ' || string_agg(pseudo || '=' || statut, ' ' order by pseudo) from prive.comptes c join public.profils p using (id);
select set_config('request.jwt.claims', json_build_object('sub', id, 'role', 'authenticated', 'aal', 'aal2')::text, false) is null from prive.comptes where administrateur \g /dev/null
select case when prive.est_admin() and prive.est_habilite() and (lire_reglages() is not null) then 'ok  ' else 'ÉCHEC ' end || 'le fondateur garde tous ses droits';
do $$ begin perform clore_preuve((select id from prive.dossiers_preuves), 'essai de clôture'); raise warning 'ÉCHEC clôture acceptée pendant les trois jours'; exception when raise_exception then raise warning 'ok  clôture refusée : %', sqlerrm; end $$;
do $$ begin delete from prive.dossiers_preuves where id > 0; raise warning 'ÉCHEC effacement direct accepté'; exception when raise_exception then raise warning 'ok  effacement direct en SQL refusé : %', sqlerrm; end $$;
select case when effacable_le = (select levee_le + interval '3 days' from prive.preservations_judiciaires) then 'ok  ' else 'ÉCHEC ' end || 'heure exacte de fin de protection affichée' from lister_preuves();
Q
  echo "\\set etape 'après ces tentatives'"; echo "$verif"
  echo '\o /dev/null'; echo "\\i $R/migrations/20261229180000_admission.sql"; echo '\o'; echo "\\set etape 'correctif rejoué'"; echo "$verif"
  echo '\o /dev/null'; echo "\\i $R/retour_admission.sql"; echo '\o'; echo "\\set etape 'retour en arrière'"; echo "$verif"
  echo '\o /dev/null'; echo "\\i $R/migrations/20261229180000_admission.sql"; echo '\o'
  echo "update prive.preservations_judiciaires set levee_le = now() - interval '73 hours' where levee_le is not null;"; echo "do \$\$ begin perform clore_preuve((select id from prive.dossiers_preuves), 'essai de clôture'); raise warning 'ok  après trois jours, la clôture redevient possible'; exception when others then raise warning 'ÉCHEC %', sqlerrm; end \$\$;"
} > "$W/apres.sql"
s="$(NIVEAU=warning MIGRATIONS=6 TESTS="$W/apres.sql" LIGNES=400 "$I/lancer.sh" "$W/avant.sql" 2>&1)" || { echo "$s" | tail -20; exit 1; }
echo "$s" | { grep -E "ok  |ÉCHEC|ERROR" || true; } | sed "s,^psql:[^ ]*  *,,"; ! grep -qE "ÉCHEC|ERROR" <<<"$s"
