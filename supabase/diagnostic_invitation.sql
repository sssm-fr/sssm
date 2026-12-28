-- La Caserne : pourquoi l'inscription répond « Invitation invalide ». LECTURE SEULE : aucune donnée n'est modifiée.
-- N'affiche ni code, ni empreinte, ni adresse e-mail.

-- REQUÊTE 1. À exécuter seule, telle quelle.
with
fonctions(nom, attendu) as (values
  ('hacher',              '6fd45351b459121d38a654ff78275625'),
  ('nouveau_code',        'b3a255643ebba75091fcc0d3a433cb56'),
  ('premiere_invitation', '6e6d88ef976eb058038b31866d772b9f'),
  ('a_l_inscription',     '6d25fe7479fb9a292b27872c9b0a5717')),
controle as (select f.nom, exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'prive' and p.proname = f.nom and md5(regexp_replace(p.prosrc, '\s+', ' ', 'g')) = f.attendu) as conforme from fonctions f),
inv as (select cree_le, case when revoquee then 'révoquée' when utilise_le is not null then 'utilisée' when expire_le <= now() then 'expirée' else 'utilisable' end as etat
  from prive.invitations where genre = 'fondateur')
select 1 as n, 'Fonctions identiques à la version livrée' as controle, count(*) filter (where conforme) || ' sur 4' || coalesce(' ; différente : ' || string_agg(nom, ', ') filter (where not conforme), '') as resultat, '4 sur 4' as attendu from controle
union all select 2, 'Contrôle à l''inscription actif', count(*)::text, '1' from pg_trigger where tgname = 'caserne_inscription' and tgrelid = 'auth.users'::regclass and tgenabled = 'O'
union all select 3, 'Format des codes produits', case when prive.nouveau_code('CAS') ~ '^CAS-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}$' then 'correct' else 'incorrect' end, 'correct'
union all select 4, 'Calcul d''empreinte (valeur fictive)', case when prive.hacher('CAS-ESSAI') = encode(sha256(convert_to('CAS-ESSAI', 'UTF8')), 'hex') then 'correct' else 'incorrect' end, 'correct'
union all select 5, 'Invitations du fondateur enregistrées', count(*)::text, '1 ou plus' from inv
union all select 6, 'dont utilisables maintenant', count(*)::text, '1 ou plus' from inv where etat = 'utilisable'
union all select 7, 'dont utilisées, expirées ou révoquées', coalesce((select string_agg(etat || ' : ' || nb, ', ') from (select etat, count(*) nb from inv where etat <> 'utilisable' group by etat) x), 'aucune'), 'aucune'
union all select 8, 'Dernière création (heure de Paris)', coalesce(to_char(max(cree_le) at time zone 'Europe/Paris', 'DD/MM HH24:MI'), 'jamais'), 'avant votre essai' from inv
union all select 9, 'Comptes existants', (select count(*) from auth.users) || ' dans Authentication, ' || (select count(*) from prive.comptes) || ' dans La Caserne', '0 et 0'
order by n;

-- REQUÊTE 2, facultative. À exécuter seule : compare le code que vous avez en main à la base, sans l'afficher.
-- Collez-le entre les deux $$, exactement comme dans la page, puis EFFACEZ-LE de l'éditeur sans enregistrer la requête.
with saisie as (select $$COLLEZ_ICI$$::text as brut),
code as (select upper(trim(brut)) as tel_quel, substring(regexp_replace(upper(brut), '[^0-9A-Z]', '', 'g') from 'CAS([0-9A-F]{12})$') as c from saisie),
net as (select tel_quel, 'CAS-' || substr(c, 1, 4) || '-' || substr(c, 5, 4) || '-' || substr(c, 9, 4) as propre from code)
select length(tel_quel) as longueur_18_attendue, propre is not null as code_complet, coalesce(tel_quel = propre, false) as copie_sans_parasite,
  exists (select 1 from prive.invitations i where i.code_hash = prive.hacher(tel_quel)) as reconnu_tel_quel,
  coalesce((select case when i.revoquee then 'révoqué' when i.utilise_le is not null then 'déjà utilisé' when i.expire_le <= now() then 'expiré' else 'utilisable' end
    from prive.invitations i where i.code_hash = prive.hacher(propre)), 'inconnu de la base') as etat_du_code
from net;
