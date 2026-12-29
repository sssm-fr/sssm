#!/usr/bin/env bash
# Essaie regularisation_mail.sql sur une base habitée : l'administrateur ne doit jamais changer, et tout doit être annulé au moindre doute.
set -euo pipefail
I="$(cd "$(dirname "$0")" && pwd)"; F="$I/../../regularisation_mail.sql"; W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
sed "s/agir text := 'non'/agir text := 'oui'/" "$F" > "$W/agir.sql"; ! cmp -s "$F" "$W/agir.sql"
cat > "$W/base.sql" <<'Q'
create function pg_temp.inscrire(p text, c text) returns uuid language plpgsql as $$ declare u uuid := gen_random_uuid(); begin
  insert into auth.users (id, aud, role, email, raw_user_meta_data, email_confirmed_at) values (u, 'authenticated', 'authenticated', u || '@reel.invalid', jsonb_build_object('pseudo', p, 'metier', 'medecin', 'code', c, 'charte', prive.charte_en_vigueur()::text), now()); return u; end $$;
select pg_temp.inscrire('Patron', prive.premiere_invitation()) is not null; select prive.nommer_premier_admin('Patron');
update prive.reglages set ouvert = true, inscriptions_ouvertes = true, capacite = 30; alter table prive.comptes disable trigger exiger_preuve;
do $$ declare n text; c text; u uuid; begin foreach n in array array['Mail','Equipe','Carte','Suspendu'] loop c := prive.nouveau_code('CAS');
  insert into prive.invitations (code_hash, genre, expire_le) values (prive.hacher(c), 'invitation', now() + interval '1 day'); u := pg_temp.inscrire(n, c);
  update prive.comptes set statut = 'verifie', verifie_le = now(), methode = case n when 'Carte' then 'carte' else 'mail' end, verificateur = n = 'Equipe' where id = u; if n = 'Suspendu' then update prive.comptes set statut = 'suspendu', suspendu_jusqu_a = now() + interval '1 day' where id = u; end if; end loop; end $$;
alter table prive.comptes enable trigger exiger_preuve; update prive.reglages set inscriptions_ouvertes = false;
insert into auth.mfa_factors (user_id, status) select id, 'verified' from prive.comptes where administrateur;
Q
etat="select string_agg(p.pseudo || '=' || c.statut || '/' || coalesce(c.methode,'-') || '/' || c.administrateur || '/' || c.habilite, ' ' order by p.pseudo) from prive.comptes c join public.profils p on p.id = c.id;"
avant='Carte=verifie/carte/false/false Equipe=verifie/mail/false/false Mail=verifie/mail/false/false Patron=verifie/fondateur/true/true Suspendu=suspendu/mail/false/false'
apres='Carte=verifie/carte/false/false Equipe=en_attente/-/false/false Mail=en_attente/-/false/false Patron=verifie/fondateur/true/true Suspendu=suspendu/mail/false/false'
essai() { # nom, préparation, fichier, texte attendu, état attendu
  { cat "$W/base.sql"; echo "$2"; } > "$W/p.sql"; { echo '\set ON_ERROR_STOP 0'; echo "\\i $3"; echo "$etat"; } > "$W/t.sql"; s="$(TESTS="$W/t.sql" "$I/lancer.sh" "$W/p.sql" 2>&1)"
  if grep -qF -- "$4" <<<"$s" && grep -qF -- "$5" <<<"$s"; then echo "ok  $1"; else echo "ÉCHEC $1"; echo "$s"; exit 1; fi; }
essai 'lecture seule par défaut' '' "$F" 'aucun : simple lecture' "$avant"
essai 'votre compte est annoncé jamais touché' '' "$F" 'Patron | administrateur, verifie, admis par : fondateur, double authentification active | jamais touché' "$avant"
essai 'deux comptes régularisés, administrateur intact' '' "$W/agir.sql" "l'instant | 2" "$apres"
essai 'refus si les inscriptions sont ouvertes' 'update prive.reglages set inscriptions_ouvertes = true;' "$W/agir.sql" 'Fermez d' "$avant"
essai 'refus sans double authentification' 'delete from auth.mfa_factors;' "$W/agir.sql" 'Aucun administrateur actif' "$avant"
essai 'administrateur admis par e-mail : refus, rien ne change' "alter table prive.comptes disable trigger exiger_preuve; update prive.comptes set methode = 'mail' where administrateur; alter table prive.comptes enable trigger exiger_preuve;" "$W/agir.sql" 'Aucun administrateur actif' "${avant/verifie\/fondateur/verifie/mail}"
essai 'fonction sabotée : tout est annulé' "$(cat <<'Q'
create or replace function prive.regulariser_comptes_mail() returns int language plpgsql as $$ begin update prive.comptes set habilite = false where administrateur or methode = 'mail'; return 5; end $$;
Q
)" "$W/agir.sql" 'Tout est annulé' "$avant"
