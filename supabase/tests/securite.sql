-- La Caserne : tests de sécurité. Tout se passe dans une transaction ANNULÉE à la fin : rien n'est conservé.
-- Peut être lancé sur une base neuve comme sur une base contenant de vrais comptes. Résultat attendu : 0 échec.
-- Exécutez le fichier ENTIER, sans rien sélectionner. Les écritures des membres attendent quelques secondes pendant l'essai.
-- Les tests n'emploient que leurs propres comptes, salons et messages. Z1 et Z2 vérifient que les lignes existantes sont intactes.
-- « a_refaire » : contrôles impossibles tant que Supabase n'a pas créé la partition temps réel du jour, ce qu'il fait
-- à la première connexion d'un navigateur. Ils ne comptent ni comme réussis, ni comme échoués.
begin;
set local lock_timeout = '15s';
-- Tout verrouiller d'un coup : ni tâche planifiée ni membre ne peut changer les comptages, et aucun blocage croisé n'est possible
do $$ begin execute (select 'lock table ' || string_agg(format('%I.%I', schemaname, tablename), ', ' order by schemaname, tablename) || ' in share row exclusive mode' from pg_tables
  where schemaname = 'prive' or (schemaname = 'public' and tablename in ('profils','salons','messages','blocages'))); end $$;
create schema essai; grant usage on schema essai to anon, authenticated, service_role;
create table essai.resultats (n int generated always as identity, ok boolean, nom text, detail text); grant all on essai.resultats to anon, authenticated, service_role;
create table essai.v (cle text primary key, val text); grant all on essai.v to anon, authenticated, service_role;
-- Se mettre à la place de quelqu'un, comme le fait l'API
create function essai.comme(p text, p_aal text default 'aal1') returns void language plpgsql as $$ declare u text; begin
  perform set_config('role', 'none', true);
  if p in ('anon','service_role') then perform set_config('request.jwt.claims', json_build_object('role', p)::text, true); perform set_config('role', p, true);
  elsif p = 'maitre' then perform set_config('request.jwt.claims', '', true);
  else select val into strict u from essai.v where cle = p; perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated', 'aal', p_aal)::text, true); perform set_config('role', 'authenticated', true); end if; end $$;
create function essai.v(p text) returns text language sql stable as $$ select val from essai.v where cle = p $$;
-- Les pseudonymes d'essai portent un suffixe aléatoire : ils ne peuvent pas heurter celui d'un vrai membre
insert into essai.v values ('suffixe', ' ' || substr(md5(random()::text), 1, 8));
insert into essai.v select 'admin_reel', exists (select 1 from prive.comptes where administrateur)::text;
insert into essai.v select 'habilites_reels', count(*)::text from prive.comptes where habilite;
-- Empreinte des lignes existantes, comparée à la fin. L'entretien passe d'abord : la tâche planifiée l'exécute déjà toutes les dix minutes
select prive.purger();
do $$ begin perform prive.purger_traces(); exception when undefined_function then null; end $$;
create table essai.avant (nom text, ligne text);
create function essai.empreintes() returns table (nom text, ligne text) language plpgsql as $$ declare t text; begin
  return query select 'auth.users'::text, md5(concat_ws('|', j ->> 'id', j ->> 'email', j ->> 'encrypted_password', j ->> 'email_confirmed_at', j ->> 'raw_user_meta_data')) from (select to_jsonb(u) j from auth.users u) x;
  return query select 'auth.identities'::text, md5(i.id || i.identity_data::text) from auth.identities i;
  return query select 'auth.audit_log_entries'::text, md5(a::text) from auth.audit_log_entries a;
  -- Hors compteurs et réglages, que les tests font varier avant l'annulation finale
  for t in select format('%I.%I', schemaname, tablename) from pg_tables where (schemaname = 'prive' and tablename not in ('reglages','stats_jour','stats_salon','frequentation','presences','courriels','alertes'))
      or (schemaname = 'public' and tablename in ('profils','salons','messages','blocages')) loop
    return query execute format('select %L::text, md5(x::text) from %s x', t, t); end loop; end $$;
insert into essai.avant select * from essai.empreintes();
create function essai.vaut(nom text, q text, attendu text) returns void language plpgsql as $$ declare r text; begin
  begin execute q into r; exception when others then r := 'ERREUR ' || sqlerrm; end;
  insert into essai.resultats (ok, nom, detail) values (r is not distinct from attendu, nom, format('obtenu %s, attendu %s', coalesce(r, 'null'), coalesce(attendu, 'null'))); end $$;
create function essai.refuse(nom text, q text, motif text default '') returns void language plpgsql as $$ begin
  begin execute q; insert into essai.resultats (ok, nom, detail) values (false, nom, 'ACCEPTÉ alors que le refus était attendu');
  exception when others then insert into essai.resultats (ok, nom, detail) values (sqlerrm ilike '%' || motif || '%' and sqlstate not in ('42883','42601','42P01','42703'), nom, sqlstate || ' ' || sqlerrm); end; end $$;
create function essai.passe(nom text, q text) returns void language plpgsql as $$ begin
  begin execute q; insert into essai.resultats (ok, nom) values (true, nom); exception when others then insert into essai.resultats (ok, nom, detail) values (false, nom, sqlstate || ' ' || sqlerrm); end; end $$;
create function essai.inscrire(p text, p_code text, p_metier text default 'infirmier', p_confirme boolean default true, p_charte text default null) returns void language plpgsql as $$ declare u uuid := gen_random_uuid(); begin
  insert into auth.users (id, aud, role, email, raw_user_meta_data, email_confirmed_at) values (u, 'authenticated', 'authenticated', u || '@essai.invalid', jsonb_build_object('pseudo', p || essai.v('suffixe'), 'metier', p_metier, 'code', p_code, 'charte', coalesce(p_charte, prive.charte_en_vigueur()::text)), case when p_confirme then now() end);
  -- Comme Supabase Auth : l'identité reçoit une copie de tout ce que la page a transmis, et le journal reçoit l'adresse
  insert into auth.identities (provider_id, user_id, provider, identity_data, last_sign_in_at, created_at, updated_at) values (u::text, u, 'email', jsonb_build_object('sub', u, 'email', u || '@essai.invalid', 'email_verified', false, 'pseudo', p, 'metier', p_metier, 'code', p_code, 'charte', coalesce(p_charte, prive.charte_en_vigueur()::text)), now(), now(), now());
  insert into auth.audit_log_entries (id, payload, created_at) values (gen_random_uuid(), json_build_object('actor_id', u, 'actor_username', u || '@essai.invalid', 'action', 'user_confirmation_requested'), now());
  insert into essai.v values (p, u) on conflict (cle) do update set val = excluded.val; end $$;
-- Vrai pour un compte créé par ces tests
create function essai.a_nous(p uuid) returns boolean language sql stable as $$ select exists (select 1 from essai.v where val = p::text) $$;
-- Point de départ connu. La durée de conservation réelle n'est pas touchée : l'entretien effacerait sinon de vrais messages.
update prive.reglages set ouvert = false, inscriptions_ouvertes = false, capacite = 500, messages_par_minute = 10 where id;
insert into public.salons (code, nom, etat, ordre) values ('essai-ouvert', 'Salon d’essai ouvert', 'ouvert', 900), ('essai-ferme', 'Salon d’essai fermé', 'ferme', 901);
insert into essai.v select case code when 'essai-ouvert' then 'cafe' else 'pharma' end, id::text from public.salons where code in ('essai-ouvert', 'essai-ferme');
insert into essai.v select 'nsalons', count(*)::text from public.salons where etat = 'ouvert' and (ferme_le is null or ferme_le > now());

-- Temps réel : la règle d'accès est évaluée directement, qu'il existe des messages ou non. Sans cela, « 0 message lu »
-- ne prouverait rien sur un projet où aucun message ne peut encore être enregistré.
create function essai.regle(p_canal text) returns text language plpgsql as $$ declare r boolean; q text; begin
  select string_agg('(' || qual || ')', ' or ') into q from pg_policies where schemaname = 'realtime' and tablename = 'messages' and cmd in ('SELECT','ALL') and permissive = 'PERMISSIVE' and roles && array['public', current_user]::name[];
  if q is null then return 'false'; end if; perform set_config('realtime.topic', p_canal, true);
  execute format('select coalesce(%s, false) from (select ''broadcast''::text as extension, %L::text as topic, ''{}''::jsonb as payload, true as private) messages', q, p_canal) into r; return r::text; end $$;
do $$ begin insert into realtime.messages (topic, extension) values ('essai', 'broadcast'); insert into essai.v values ('partition', 'oui');
  exception when check_violation then insert into essai.v values ('partition', 'non'); -- « no partition found for row »
    when others then insert into essai.v values ('partition', 'non'); insert into essai.resultats (ok, nom, detail) values (false, 'H0 écriture dans le temps réel', sqlstate || ' ' || sqlerrm); end $$;
create function essai.si_partition(nom text, q text, attendu text) returns void language plpgsql as $$ begin
  if essai.v('partition') = 'oui' then perform essai.vaut(nom, q, attendu); else insert into essai.resultats (ok, nom) values (null, nom); end if; end $$;

-- A. Inscription
select essai.refuse('A1 inscription sans invitation', $q$ select essai.inscrire('Intrus', '') $q$, 'Invitation');
select essai.refuse('A2 code inventé', $q$ select essai.inscrire('Intrus', 'CAS-0000-0000-0000') $q$, 'Invitation');
-- S'il existe déjà un vrai administrateur, l'invitation du fondateur doit être refusée (A6). On en crée alors une d'essai, à la main.
do $$ begin if essai.v('admin_reel') = 'false' then insert into essai.v select 'c0', prive.premiere_invitation();
  else insert into essai.v select 'c0', prive.nouveau_code('CAS'); insert into prive.invitations (code_hash, genre, expire_le) values (prive.hacher(essai.v('c0')), 'fondateur', now() + interval '1 hour'); end if; end $$;
select essai.inscrire('Patron', essai.v('c0'), 'medecin');
select essai.refuse('A3 invitation réutilisée', $q$ select essai.inscrire('Intrus', essai.v('c0')) $q$, 'Invitation');
select essai.vaut('A4 inscrit = en attente', $q$ select statut from prive.comptes where id = essai.v('Patron')::uuid $q$, 'en_attente');
select essai.vaut('A5 code et pseudonyme absents du compte Auth', $q$ select raw_user_meta_data::text from auth.users where id = essai.v('Patron')::uuid $q$, '{}');
select essai.vaut('A5d preuve de la charte : date gardée dans nos tables', $q$ select (charte_acceptee_le = now())::text from prive.comptes where id = essai.v('Patron')::uuid $q$, 'true');
select essai.vaut('A5b copie d’identité : ni pseudonyme, ni profession, ni code', $q$ select string_agg(k, ',' order by k) from auth.identities, jsonb_object_keys(identity_data) k where user_id = essai.v('Patron')::uuid $q$, 'email,email_verified,sub');
update auth.identities set identity_data = identity_data || '{"email_verified": true, "pseudo": "x", "code": "x"}' where user_id = essai.v('Patron')::uuid;
select essai.vaut('A5c ni après la confirmation de l’e-mail', $q$ select string_agg(k, ',' order by k) from auth.identities, jsonb_object_keys(identity_data) k where user_id = essai.v('Patron')::uuid and identity_data ->> 'email_verified' = 'true' $q$, 'email,email_verified,sub');
do $$ begin if essai.v('admin_reel') = 'false' then perform essai.passe('A6 premier administrateur', $q$ select prive.nommer_premier_admin('Patron' || essai.v('suffixe')) $q$);
  else perform essai.refuse('A6 administrateur réel présent : plus d’invitation de fondateur', $q$ select prive.premiere_invitation() $q$, 'existe déjà'); end if; end $$;
select essai.refuse('A7 second « premier administrateur »', $q$ select prive.nommer_premier_admin('Patron' || essai.v('suffixe')) $q$, 'existe déjà');
-- L'administrateur d'essai laisse sa place aux personnes réellement habilitées (deux au plus)
update prive.comptes set statut = 'verifie', administrateur = true, habilite = essai.v('habilites_reels') = '0', methode = 'fondateur', verifie_le = now() where id = essai.v('Patron')::uuid and essai.v('admin_reel') = 'true';

select essai.comme('Patron', 'aal1');
select essai.refuse('A8 administrateur sans double authentification', $q$ select creer_invitation() $q$, 'refusé');
select essai.comme('Patron', 'aal2');
select essai.passe('A9 administrateur avec double authentification', $q$ insert into essai.v select 'c' || g, creer_invitation() from generate_series(1, 14) g $q$);
select essai.comme('maitre');
select essai.refuse('A10 inscriptions fermées par défaut', $q$ select essai.inscrire('Alice', essai.v('c1')) $q$, 'fermées');
select essai.comme('Patron', 'aal2'); select changer_reglages('{"inscriptions_ouvertes": true, "ouvert": true}'); select approuver_domaine('sdis-a.example', 'SDIS d''essai', 'https://sdis-a.example/contact', current_date);
select essai.refuse('A11 messagerie grand public refusée', $q$ select approuver_domaine('gmail.com', 'Essai', 'https://a.example/x', current_date) $q$, 'grand public');
select essai.comme('maitre');
select essai.refuse('A12 charte non acceptée', $q$ select essai.inscrire('Alice', essai.v('c1'), 'infirmier', true, 'non') $q$, 'Charte');
select essai.refuse('A13 pseudonyme réservé', $q$ select essai.inscrire('Modérateur', essai.v('c1')) $q$, 'réservé');
select essai.refuse('A14 pseudonyme avec balise', $q$ select essai.inscrire('<b>Al</b>', essai.v('c1')) $q$, 'check');
select essai.refuse('A15 profession inconnue', $q$ select essai.inscrire('Alice', essai.v('c1'), 'admin') $q$, 'check');
select essai.inscrire('Alice', essai.v('c1')); select essai.inscrire('Bruno', essai.v('c2'), 'medecin'); select essai.inscrire('Chloé', essai.v('c3')); select essai.inscrire('David', essai.v('c4')); select essai.inscrire('Emma', essai.v('c5'), 'pharmacien', false);
select essai.inscrire('Modo', essai.v('c6')); select essai.inscrire('Habile', essai.v('c7')); select essai.inscrire('Filleul', essai.v('c8'));
select essai.refuse('A16 pseudonyme imité (accent, majuscule)', $q$ select essai.inscrire('CHLOE', essai.v('c9')) $q$, 'unique');

-- B. Un compte en attente ne voit rien
insert into public.messages (salon_id, auteur_id, texte) values (essai.v('cafe')::uuid, essai.v('Patron')::uuid, 'secret');
insert into essai.v select 'm1', max(id)::text from public.messages;
create function essai.rien(p text) returns void language plpgsql as $$ declare t text; f text; begin
  foreach t in array array['messages','salons','profils'] loop perform essai.vaut(p || ' : lire ' || t, 'select count(*) from public.' || t, '0'); end loop;
  perform essai.vaut(p || ' : liste des présents', 'select count(*) from presents()', '0');
  perform essai.refuse(p || ' : écrire', $q$ select envoyer_message(essai.v('cafe')::uuid, 'coucou') $q$, 'refusé');
  perform essai.refuse(p || ' : indiquer sa saisie', $q$ select je_tape(essai.v('cafe')::uuid) $q$, 'refusé');
  perform essai.refuse(p || ' : se déclarer présent', $q$ select battre(essai.v('cafe')::uuid) $q$, 'refusé');
  perform essai.refuse(p || ' : signaler', $q$ select signaler(essai.v('m1')::bigint, 'spam') $q$, 'refusé');
  perform essai.refuse(p || ' : parrainer', $q$ select creer_parrainage(true) $q$);
  foreach t in array array['caserne', 'salon:' || essai.v('cafe')] loop perform set_config('realtime.topic', t, true);
    perform essai.vaut(p || ' : temps réel ' || split_part(t, ':', 1), format('select count(*) from realtime.messages where topic = %L', t), '0');
    perform essai.vaut(p || ' : règle temps réel ' || split_part(t, ':', 1), format('select essai.regle(%L)', t), 'false'); end loop;
  foreach f in array array['lister_demandes()','lister_membres()','lister_signalements()','lister_journal()','lister_invitations()','lister_domaines()','statistiques()','lire_reglages()','apercu()','lister_salons()','export_partenaires()'] loop
    perform essai.refuse(p || ' : ' || f, 'select * from ' || f, 'refusé'); end loop; end $$;
select essai.comme('Alice'); select essai.rien('B en attente'); select essai.comme('Alice', 'aal2'); select essai.rien('B en attente aal2');
select essai.vaut('B lit son propre compte', $q$ select mon_compte() ->> 'statut' $q$, 'en_attente');
select essai.comme('anon');
select essai.refuse('B anonyme : messages', 'select * from public.messages', 'permission'); select essai.refuse('B anonyme : profils', 'select * from public.profils', 'permission'); select essai.refuse('B anonyme : salons', 'select * from public.salons', 'permission');
select essai.refuse('B anonyme : mon_compte', 'select mon_compte()', 'permission'); select essai.refuse('B anonyme : écrire', $q$ select envoyer_message(essai.v('cafe')::uuid, 'x') $q$, 'permission');
select essai.passe('B anonyme : total public', 'select presents_total()');

-- C. S'accorder des droits soi-même
select essai.comme('Alice', 'aal2');
select essai.refuse('C1 lire les comptes', 'select * from prive.comptes', 'permission'); select essai.refuse('C2 se vérifier', $q$ update prive.comptes set statut = 'verifie' where id = auth.uid() $q$, 'permission');
select essai.refuse('C3 se nommer administrateur', $q$ select definir_droits(auth.uid(), true, true, true) $q$, 'refusé'); select essai.refuse('C4 valider sa demande', $q$ select decider_demande(auth.uid(), true) $q$, 'refusé');
select essai.refuse('C5 modifier un profil', $q$ update public.profils set metier = 'medecin' where id = auth.uid() $q$, 'permission'); select essai.refuse('C6 écrire directement un message', $q$ insert into public.messages (salon_id, auteur_id, texte) values (essai.v('cafe')::uuid, auth.uid(), 'x') $q$, 'permission');
select essai.refuse('C7 fonction serveur interdite', $q$ select serveur_creer_code(auth.uid(), 'sdis-a.example', 'h', true, '000000') $q$, 'permission'); select essai.refuse('C8 premier administrateur', $q$ select prive.nommer_premier_admin('Alice') $q$, 'permission');
select essai.refuse('C9 émettre en temps réel', $q$ insert into realtime.messages (topic, extension, payload) values ('salon:' || essai.v('cafe'), 'broadcast', '{}') $q$);
select essai.refuse('C10 lire les invitations', 'select * from prive.invitations', 'permission');

-- D. Vérification par e-mail institutionnel
select essai.comme('service_role');
select essai.refuse('D1 domaine non approuvé', $q$ select serveur_creer_code(essai.v('Alice')::uuid, 'autre.example', 'hA', true, '123456') $q$, 'non approuvé');
select essai.refuse('D2 e-mail de connexion non confirmé', $q$ select serveur_creer_code(essai.v('Emma')::uuid, 'sdis-a.example', 'hE', true, '123456') $q$, 'refusé');
select essai.passe('D3 code envoyé', $q$ select serveur_creer_code(essai.v('Alice')::uuid, 'sdis-a.example', 'hA', true, '123456') $q$);
select essai.comme('Alice');
select essai.vaut('D4 cinq codes faux', $q$ select string_agg(confirmer_code(g::text)::text, ',') from generate_series(1, 5) g $q$, 'false,false,false,false,false');
select essai.vaut('D5 bon code après cinq essais', $q$ select confirmer_code('123456') $q$, 'false');
select essai.comme('service_role'); select serveur_creer_code(essai.v('Alice')::uuid, 'sdis-a.example', 'hA', true, '222333');
select essai.comme('Bruno'); select essai.vaut('D6 code d’un autre compte', $q$ select confirmer_code('222333') $q$, 'false');
select essai.comme('Alice'); select essai.vaut('D7 bon code', $q$ select confirmer_code('222 333') $q$, 'true'); select essai.vaut('D8 toujours en attente', $q$ select mon_compte() ->> 'statut' $q$, 'en_attente');
select essai.vaut('D9 et ne lit toujours rien', 'select count(*) from public.messages', '0');
select essai.comme('service_role'); select essai.refuse('D10 même adresse, autre compte', $q$ select serveur_creer_code(essai.v('Bruno')::uuid, 'sdis-a.example', 'hA', true, '123456') $q$, 'déjà utilisée');
select serveur_creer_code(essai.v('Alice')::uuid, 'sdis-a.example', 'hA', true, '1'); select essai.refuse('D11 plus de trois codes par jour', $q$ select serveur_creer_code(essai.v('Alice')::uuid, 'sdis-a.example', 'hA', true, '2') $q$, 'Trop rapide');

-- E. Équipe : un modérateur, une personne habilitée
select essai.comme('service_role'); select serveur_creer_code(essai.v('Modo')::uuid, 'sdis-a.example', 'hM', true, '111111'); select serveur_creer_code(essai.v('Habile')::uuid, 'sdis-a.example', 'hH', true, '111111');
select essai.comme('Modo'); select confirmer_code('111111'); select essai.comme('Habile'); select confirmer_code('111111');
-- Une adresse e-mail confirmée ne vaut jamais admission : ni demande créée, ni validation possible, quel que soit le chemin
select essai.comme('maitre'); create function essai.presenter(p text, p_nature text default 'attestation') returns void language plpgsql as $$ declare f text; begin perform essai.comme(p); f := essai.v(p) || '/' || gen_random_uuid(); insert into storage.objects (bucket_id, name) values ('justificatifs', f); perform public.demander_par_carte(f, p_nature); perform essai.comme('maitre'); end $$;
create function essai.controles(p text) returns text[] language sql as $$ select case p when 'carte' then array['identite','profession','appartenance','authenticite'] else array['attestation','coherence'] end $$; grant execute on function essai.controles(text) to authenticated;
select essai.comme('Habile'); select essai.vaut('AD1 e-mail confirmé : aucune demande n’en naît', $q$ select (mon_compte() -> 'demande')::text || '/' || (mon_compte() ->> 'courriel_confirme') $q$, 'null/sdis-a.example');
select essai.comme('Patron', 'aal2'); select essai.vaut('AD2 e-mail seul : rien à valider dans la liste', $q$ select count(*) from lister_demandes() where user_id = essai.v('Habile')::uuid $q$, '0'); select essai.refuse('AD3 e-mail seul : validation par appel direct refusée', $q$ select decider_demande(essai.v('Habile')::uuid, true, null, essai.controles('carte')) $q$, 'refusé');
select essai.comme('maitre'); select essai.refuse('AD4 déposer une demande « mail », même côté serveur', $q$ select prive.deposer(essai.v('Habile')::uuid, 'mail', 'sdis-a.example', true, null, null) $q$, 'justificatif professionnel'); select essai.refuse('AD5 ni l’écrire directement en base', $q$ insert into prive.demandes (user_id, methode, domaine) values (essai.v('Habile')::uuid, 'mail', 'sdis-a.example') $q$, 'check');
select essai.refuse('AD6 ni passer le compte à « vérifié » en SQL', $q$ update prive.comptes set statut = 'verifie', methode = 'mail' where id = essai.v('Habile')::uuid $q$, 'ne suffit pas'); select essai.refuse('AD7 ni sans méthode', $q$ update prive.comptes set statut = 'verifie' where id = essai.v('Habile')::uuid $q$, 'ne suffit pas');
select essai.presenter('Modo', 'carte'); select essai.presenter('Habile'); update prive.comptes set habilite = true where id = essai.v('Patron')::uuid; select essai.comme('Patron', 'aal2');
select essai.vaut('AD8 le document est présenté avec l’e-mail en complément', $q$ select methode || '/' || nature || '/' || courriel || '/' || peut_decider from lister_demandes() where user_id = essai.v('Habile')::uuid $q$, 'carte/attestation/sdis-a.example/true'); select ouvrir_justificatif(essai.v('Modo')::uuid), ouvrir_justificatif(essai.v('Habile')::uuid);
select essai.refuse('AD9 valider sans aucun point de contrôle', $q$ select decider_demande(essai.v('Modo')::uuid, true) $q$, 'chaque point'); select essai.refuse('AD10 en omettant l’appartenance au service de santé', $q$ select decider_demande(essai.v('Modo')::uuid, true, null, array['identite','profession','authenticite']) $q$, 'chaque point');
select essai.passe('E1 validation par l’administrateur', $q$ select decider_demande(essai.v('Modo')::uuid, true, null, essai.controles('carte')), decider_demande(essai.v('Habile')::uuid, true, null, essai.controles('carte')) $q$);
select essai.comme('maitre'); select essai.vaut('AD11 points contrôlés et nature du document gardés, sans la pièce', $q$ select nature || '/' || array_to_string(controles, '+') || '/' || courriel_confirme from prive.verifications where user_id = essai.v('Habile')::uuid $q$, 'attestation/identite+profession+appartenance+authenticite/true'); select essai.vaut('AD12 confirmation d’adresse effacée après décision', $q$ select count(*) from prive.confirmations_mail where user_id = essai.v('Habile')::uuid $q$, '0');
update prive.comptes set habilite = essai.v('habilites_reels') = '0' where id = essai.v('Patron')::uuid; select essai.presenter('Alice'); select essai.comme('Patron', 'aal2');
select definir_droits(essai.v('Modo')::uuid, true, false, false), definir_droits(essai.v('Habile')::uuid, false, true, false);
do $$ begin if essai.v('habilites_reels')::int < 2 then perform public.definir_habilitation(essai.v('Habile')::uuid, true);
  else perform essai.comme('maitre'); update prive.comptes set habilite = true where id = essai.v('Habile')::uuid; perform essai.comme('Patron', 'aal2'); end if; end $$;
select essai.refuse('E2 troisième personne habilitée', $q$ select definir_droits(essai.v('Modo')::uuid, true, true, false), definir_habilitation(essai.v('Modo')::uuid, true) $q$, 'Deux personnes');
select essai.refuse('E2b habiliter un simple modérateur', $q$ update prive.comptes set habilite = true where id = essai.v('Modo')::uuid $q$);
select essai.comme('Modo', 'aal1'); select essai.refuse('E3 modérateur sans double authentification', $q$ select * from lister_demandes() $q$, 'refusé');
select essai.comme('Modo', 'aal2'); select essai.refuse('E4a modérateur : inscriptions interdites', 'select * from lister_demandes()', 'refusé'); select essai.refuse('E4b modérateur : ne valide pas', $q$ select decider_demande(essai.v('Alice')::uuid, true) $q$, 'refusé');
select essai.refuse('E4c modérateur : complément', $q$ select demander_complement(essai.v('Alice')::uuid, 'x') $q$, 'refusé'); select essai.vaut('E4d modérateur : aperçu sans les demandes', $q$ select (apercu() ? 'signalements')::text || (apercu() ? 'demandes')::text $q$, 'truefalse');
select essai.vaut('E4e modérateur : journal limité', $q$ select count(*) from lister_journal() where action like 'demande%' $q$, '0'); select essai.refuse('E4f modérateur : statistiques', 'select statistiques()', 'refusé');
select essai.comme('Habile', 'aal2'); select essai.passe('E4 vérificateur : demander un complément', $q$ select demander_complement(essai.v('Alice')::uuid, 'Précisez votre service') $q$); select essai.refuse('AD13 complément trop court : message clair', $q$ select demander_complement(essai.v('Alice')::uuid, 'flou') $q$, 'entre 10 et 300'); select essai.vaut('AD14 en attente du candidat : hors des demandes à examiner', $q$ select complete::text from lister_demandes() where user_id = essai.v('Alice')::uuid $q$, 'false'); select ouvrir_justificatif(essai.v('Alice')::uuid); select essai.passe('E4g vérificateur habilité valide un document', $q$ select decider_demande(essai.v('Alice')::uuid, true, null, essai.controles('carte')) $q$);
select essai.refuse('E4h vérificateur : signalements interdits', 'select * from lister_signalements()', 'refusé'); select essai.refuse('E4i vérificateur : suspendre', $q$ select suspendre_membre(essai.v('Alice')::uuid, 1, 'x') $q$, 'refusé'); select essai.refuse('E4j vérificateur : liste des membres', 'select * from lister_membres()', 'refusé');
select essai.vaut('E4k vérificateur : aperçu sans les signalements', $q$ select (apercu() ? 'signalements')::text || (apercu() ? 'demandes')::text $q$, 'falsetrue');
select essai.comme('service_role'); select essai.vaut('E4l e-mails de décision en file', $q$ select string_agg(genre, ',' order by id) from serveur_courriels_a_envoyer() where adresse like '%@essai.invalid' $q$, 'acceptation,acceptation,complement,acceptation'); select essai.vaut('E4m lot réservé, pas de double envoi', $q$ select count(*) from serveur_courriels_a_envoyer() where adresse like '%@essai.invalid' $q$, '0');
select essai.comme('Alice', 'aal2'); select essai.refuse('E4n file d’e-mails interdite aux membres', 'select * from serveur_courriels_a_envoyer()', 'permission'); select essai.comme('Modo', 'aal2');
select essai.refuse('E5 modérateur : bannir', $q$ select bannir_membre(essai.v('Alice')::uuid, 'x') $q$, 'refusé'); select essai.refuse('E6 modérateur : rôle', $q$ select definir_droits(essai.v('Alice')::uuid, true, false, false) $q$, 'refusé');
select essai.refuse('E7 modérateur : suspendre l’administrateur', $q$ select suspendre_membre(essai.v('Patron')::uuid, 1, 'x') $q$, 'refusé'); select essai.refuse('E8 modérateur : réglages', $q$ select changer_reglages('{"ouvert":false}') $q$, 'refusé');
select essai.refuse('E9 modérateur : domaines', $q$ select approuver_domaine('sdis-b.example', 'Essai', 'https://a.example/x', current_date) $q$, 'refusé'); select essai.refuse('E10 modérateur : salons', $q$ select ouvrir_salon(essai.v('pharma')::uuid, true) $q$, 'refusé');

-- F. Justificatifs
select essai.comme('Bruno'); insert into essai.v values ('f1', essai.v('Bruno') || '/' || gen_random_uuid());
select essai.refuse('F1 déposer chez un autre', $q$ insert into storage.objects (bucket_id, name) values ('justificatifs', essai.v('Alice') || '/' || gen_random_uuid()) $q$);
select essai.passe('F2 déposer sa carte', $q$ insert into storage.objects (bucket_id, name) values ('justificatifs', essai.v('f1')) $q$);
select essai.refuse('F2b nature de document inconnue', $q$ select demander_par_carte(essai.v('f1'), 'photo de vacances') $q$, 'nature du document'); select essai.passe('F3 demande par carte', $q$ select demander_par_carte(essai.v('f1')) $q$); select essai.vaut('F4 même le déposant ne la relit pas', 'select count(*) from storage.objects', '0');
select essai.comme('Alice'); select essai.vaut('F5 un membre ne la voit pas', 'select count(*) from storage.objects', '0'); select essai.refuse('F6 un membre ne peut plus en déposer', $q$ insert into storage.objects (bucket_id, name) values ('justificatifs', essai.v('Alice') || '/' || gen_random_uuid()) $q$);
select essai.comme('Modo', 'aal2'); select essai.refuse('F7 modérateur non habilité', $q$ select ouvrir_justificatif(essai.v('Bruno')::uuid) $q$, 'refusé'); select essai.refuse('F8 et ne décide pas', $q$ select decider_demande(essai.v('Bruno')::uuid, true) $q$, 'refusé');
select essai.comme('Habile', 'aal2'); select essai.vaut('F9 habilité, avant ouverture tracée', 'select count(*) from storage.objects', '0'); select essai.refuse('F10 valider sans avoir regardé', $q$ select decider_demande(essai.v('Bruno')::uuid, true) $q$, 'Ouvrez');
select essai.passe('F11 ouverture', $q$ select ouvrir_justificatif(essai.v('Bruno')::uuid) $q$); select essai.vaut('F12 lisible ensuite', 'select count(*) from storage.objects', '1');
select essai.refuse('F12b refuser sans explication', $q$ select decider_demande(essai.v('Bruno')::uuid, false, 'non') $q$, 'entre 10 et 300'); select essai.passe('F13 décision', $q$ select decider_demande(essai.v('Bruno')::uuid, true, null, essai.controles('carte')) $q$); select essai.vaut('F14 plus lisible après décision', 'select count(*) from storage.objects', '0');
select essai.comme('service_role'); select essai.vaut('F15 effacement programmé', $q$ select count(*) from serveur_fichiers_a_effacer() f where f = essai.v('f1') $q$, '1');
select essai.comme('maitre'); select essai.vaut('F16 consultation inscrite au journal', $q$ select count(*) from prive.journal where action = 'justificatif consulté' and acteur = essai.v('Habile')::uuid $q$, '2');

select essai.comme('Patron', 'aal2'); select definir_droits(essai.v('Modo')::uuid, true, true, false);
-- G. Parrainage
select essai.comme('Alice'); select essai.refuse('G1 sans attestation', 'select creer_parrainage(false)', 'refusé'); insert into essai.v select 'par', creer_parrainage(true);
select essai.passe('G2 deux autres codes', 'select creer_parrainage(true), creer_parrainage(true)'); select essai.refuse('G3 quatrième code', 'select creer_parrainage(true)', 'Trois');
select essai.comme('Modo'); insert into essai.v select 'parM', creer_parrainage(true);
select essai.comme('Filleul'); select essai.passe('G4 demande parrainée', $q$ select demander_par_parrainage(essai.v('parM')) $q$);
select essai.comme('Modo', 'aal2'); select essai.refuse('G5 le parrain ne valide pas son filleul', $q$ select decider_demande(essai.v('Filleul')::uuid, true) $q$, 'parrain');
select essai.comme('Habile', 'aal2'); select essai.refuse('G5b sans confirmer l’attestation du parrain', $q$ select decider_demande(essai.v('Filleul')::uuid, true, null, essai.controles('carte')) $q$, 'chaque point');
-- Un parrain admis autrefois par simple e-mail, suspendu ou parti ne fait plus entrer personne
select essai.comme('maitre'); alter table prive.comptes disable trigger exiger_preuve; update prive.comptes set methode = 'mail' where id = essai.v('Modo')::uuid; alter table prive.comptes enable trigger exiger_preuve; select essai.comme('Habile', 'aal2'); select essai.refuse('G5c parrain admis par e-mail seul', $q$ select decider_demande(essai.v('Filleul')::uuid, true, null, essai.controles('parrain')) $q$, 'plus membre vérifié');
select essai.comme('Modo'); select essai.refuse('G5d et il ne crée plus de code', 'select creer_parrainage(true)', 'justificatif professionnel'); select essai.comme('Patron', 'aal2'); select essai.vaut('G5e il est compté parmi les comptes à régulariser', $q$ select ((apercu() ->> 'a_regulariser')::int >= 1)::text $q$, 'true');
select essai.comme('maitre'); update prive.comptes set methode = 'carte', statut = 'suspendu', suspendu_jusqu_a = now() + interval '1 day' where id = essai.v('Modo')::uuid; select essai.comme('Habile', 'aal2'); select essai.refuse('G5f parrain suspendu', $q$ select decider_demande(essai.v('Filleul')::uuid, true, null, essai.controles('parrain')) $q$, 'plus membre vérifié'); select essai.comme('maitre'); update prive.comptes set statut = 'verifie', suspendu_jusqu_a = null where id = essai.v('Modo')::uuid;
select essai.comme('Habile', 'aal2'); select essai.passe('G6 un autre modérateur valide', $q$ select decider_demande(essai.v('Filleul')::uuid, true, null, essai.controles('parrain')) $q$);
select essai.comme('Filleul'); select essai.refuse('G7 un filleul récent ne parraine pas', 'select creer_parrainage(true)', '30 jours');
select essai.comme('David'); select essai.refuse('G8 code déjà utilisé', $q$ select demander_par_parrainage(essai.v('parM')) $q$, 'invalide');

-- H. Conversations
select essai.comme('Alice');
select essai.vaut('H1 membre vérifié : salons ouverts seulement', 'select count(*) from public.salons', essai.v('nsalons')); select essai.passe('H2 écrire', $q$ insert into essai.v select 'mA', envoyer_message(essai.v('cafe')::uuid, '<img src=x onerror=alert(1)>') $q$);
select essai.vaut('H3 lire', 'select count(*) from public.messages where essai.a_nous(auteur_id)', '2'); select essai.refuse('H4 salon fermé', $q$ select envoyer_message(essai.v('pharma')::uuid, 'x') $q$, 'refusé');
select essai.refuse('H5 message vide', $q$ select envoyer_message(essai.v('cafe')::uuid, E' \n ') $q$, 'vide'); select essai.refuse('H6 message trop long', $q$ select envoyer_message(essai.v('cafe')::uuid, repeat('a', 1001)) $q$, 'long');
select essai.passe('H7 dix messages par minute', $q$ select envoyer_message(essai.v('cafe')::uuid, 'n' || g) from generate_series(1, 9) g $q$); select essai.refuse('H8 le onzième est freiné', $q$ select envoyer_message(essai.v('cafe')::uuid, 'x') $q$, 'Trop rapide');
select essai.refuse('H9 supprimer le message d’un autre', $q$ select supprimer_message(essai.v('m1')::bigint) $q$, 'refusé'); select essai.refuse('H10 modifier un message', $q$ update public.messages set texte = 'faux' where id > 0 $q$, 'permission');
select essai.refuse('H11 qui a proposé un salon', 'select propose_par from public.salons', 'permission');
select set_config('realtime.topic', 'salon:' || essai.v('cafe'), true);
select essai.vaut('H12a règle : membre reçoit un salon ouvert', $q$ select essai.regle('salon:' || essai.v('cafe')) $q$, 'true'); select essai.vaut('H12b règle : membre reçoit le canal commun', $q$ select essai.regle('caserne') $q$, 'true');
select essai.vaut('H12c règle : membre reçoit son canal personnel', $q$ select essai.regle('membre:' || essai.v('Alice')) $q$, 'true'); select essai.vaut('H12d règle : canal inconnu refusé', $q$ select essai.regle('autre') $q$, 'false');
select set_config('realtime.topic', 'salon:' || essai.v('cafe'), true);
select essai.si_partition('H12e message réellement diffusé', $q$ select count(*) > 0 from realtime.messages where topic = 'salon:' || essai.v('cafe') $q$, 'true');
select essai.si_partition('H13a aucun texte dans les messages diffusés', $q$ select count(*) from realtime.messages where payload ? 'texte' or payload::text like '%onerror%' $q$, '0');
select essai.vaut('H14a canal personnel d’un autre', $q$ select essai.regle('membre:' || essai.v('Bruno')) $q$, 'false'); select essai.vaut('H15a canal d’un salon fermé', $q$ select essai.regle('salon:' || essai.v('pharma')) $q$, 'false');
select essai.comme('maitre'); select essai.vaut('H12f chaque message déclenche une diffusion', $q$ select (temps_reel >= 10)::text from prive.stats_jour where jour = prive.jour() $q$, 'true');
select essai.vaut('H13b le code de diffusion ne lit jamais le texte', $q$ select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname in ('prive','public') and p.prosrc ~ 'diffuser\(jsonb_build_object\([^)]*texte' $q$, '0');
select essai.comme('Alice');
-- blocage
select essai.comme('Bruno'); select essai.vaut('H16 avant blocage', 'select count(*) from public.messages where essai.a_nous(auteur_id)', '11'); insert into public.blocages (bloque) values (essai.v('Alice')::uuid); select essai.vaut('H17 après blocage', 'select count(*) from public.messages where essai.a_nous(auteur_id)', '1');
select essai.refuse('H18 bloquer au nom d’un autre', $q$ insert into public.blocages (bloqueur, bloque) values (essai.v('Alice')::uuid, essai.v('Patron')::uuid) $q$); select essai.comme('Alice'); select essai.vaut('H19 on ne sait pas qui nous bloque', 'select count(*) from public.blocages', '0');
-- présence et « De garde »
select essai.passe('H20 présence', $q$ select battre(essai.v('cafe')::uuid) $q$); select essai.vaut('H21 liste des présents', 'select count(*) from presents() where essai.a_nous(id)', '1');
select definir_departement('57', true); select essai.vaut('H22 département affiché si choisi', 'select departement from public.profils where id = auth.uid()', '57');
select definir_presence('garde'); select essai.vaut('H23 « De garde » masque le département', 'select departement from public.profils where id = auth.uid()', null);
select definir_departement('57', true); select essai.vaut('H24 même en le remettant', 'select departement from public.profils where id = auth.uid()', null);
select essai.comme('maitre'); select prive.chaque_minute(); insert into essai.v select 'total', case when count(*) >= 5 then count(*) end::text from prive.presences where vu_le > now() - interval '90 seconds';
select essai.comme('anon'); select essai.vaut('H25 total public absent sous 5', 'select presents_total()', essai.v('total'));
-- conservation
select essai.comme('maitre'); update public.messages set cree_le = now() - interval '31 days' where id = essai.v('m1')::bigint; select essai.comme('Filleul'); select essai.vaut('H26 message expiré illisible, même avant purge', $q$ select count(*) from public.messages where id = essai.v('m1')::bigint $q$, '0');
select essai.comme('maitre'); select prive.purger(); select essai.vaut('H27 puis effacé', $q$ select count(*) from public.messages where id = essai.v('m1')::bigint $q$, '0');

-- I. Signalement, suspension, bannissement
create function essai.non_signalable(nom text, p text) returns void language sql as $$ select essai.refuse(nom, format('select signaler(%s, ''spam'')', p), 'refusé') $$;
select essai.comme('maitre'); insert into public.messages (salon_id, auteur_id, texte) values (essai.v('pharma')::uuid, essai.v('Patron')::uuid, 'ailleurs'); insert into essai.v select 'mFerme', max(id)::text from public.messages;
insert into public.messages (salon_id, auteur_id, texte, cree_le) values (essai.v('cafe')::uuid, essai.v('Patron')::uuid, 'vieux', now() - interval '31 days'); insert into essai.v select 'mVieux', max(id)::text from public.messages;
insert into public.messages (salon_id, auteur_id, texte, masque) values (essai.v('cafe')::uuid, essai.v('Patron')::uuid, 'masqué', true); insert into essai.v select 'mMasque', max(id)::text from public.messages;
select essai.comme('Filleul'); select essai.non_signalable('I0a signaler dans un salon fermé', essai.v('mFerme')); select essai.non_signalable('I0b signaler un message expiré', essai.v('mVieux')); select essai.non_signalable('I0c signaler un message déjà masqué', essai.v('mMasque')); select essai.non_signalable('I0d signaler un message inexistant', '-1');
select essai.comme('Alice'); select essai.non_signalable('I0e signaler son propre message', essai.v('mA')); select essai.comme('Bruno'); select essai.non_signalable('I0f signaler l’auteur qu’on a bloqué (illisible)', essai.v('mA'));
select essai.comme('maitre'); select essai.vaut('I0g aucun signalement créé', 'select count(*) from prive.signalements where essai.a_nous(par)', '0'); delete from public.messages where id in (essai.v('mFerme')::bigint, essai.v('mVieux')::bigint, essai.v('mMasque')::bigint);
select essai.comme('Filleul'); select essai.passe('I1 signaler un patient identifiable', $q$ select signaler(essai.v('mA')::bigint, 'patient') $q$); select essai.vaut('I2 retiré aussitôt', $q$ select count(*) from public.messages where id = essai.v('mA')::bigint $q$, '0');
select essai.comme('Modo', 'aal2'); select essai.vaut('I3 modérateur voit le signalement', 'select count(*) from lister_signalements() where essai.a_nous(auteur_id)', '1'); select essai.passe('I4 le restaure', 'select traiter_signalement(id, false) from lister_signalements() where essai.a_nous(auteur_id)');
select essai.comme('Filleul'); select essai.vaut('I5 message de retour', $q$ select count(*) from public.messages where id = essai.v('mA')::bigint $q$, '1');
insert into essai.v select 'm2', max(id)::text from public.messages;
select essai.comme('Modo', 'aal2'); select essai.passe('I6 suspendre', $q$ select suspendre_membre(essai.v('Filleul')::uuid, 24, 'propos') $q$);
select essai.comme('Filleul'); select essai.rien('I suspendu'); select essai.vaut('I7 connaît son motif', $q$ select mon_compte() ->> 'motif' $q$, 'propos irrespectueux ou injurieux (charte, article 3)');
select essai.comme('maitre'); update prive.comptes set suspendu_jusqu_a = now() - interval '1 second' where id = essai.v('Filleul')::uuid; select essai.comme('Filleul'); select essai.vaut('I8 fin de suspension automatique', 'select count(*) > 0 from public.messages', 'true');
select essai.comme('Patron', 'aal2'); select essai.passe('I9 bannir', $q$ select bannir_membre(essai.v('Bruno')::uuid, 'recidive') $q$);
select essai.comme('Bruno'); select essai.rien('I banni, session encore ouverte'); select essai.refuse('I10 banni : redemander l’accès', $q$ select confirmer_code('1') $q$, 'refusé');
select essai.comme('Patron', 'aal2'); select essai.refuse('I11 se bannir', $q$ select bannir_membre(auth.uid(), 'x') $q$, 'refusé'); select bannir_membre(essai.v('Modo')::uuid, 'propos');
select essai.comme('Modo', 'aal2'); select essai.rien('I modérateur banni'); select essai.comme('service_role'); select essai.refuse('I12 adresse d’un banni réutilisée', $q$ select serveur_creer_code(essai.v('Chloé')::uuid, 'sdis-a.example', 'hM', true, '1') $q$, 'déjà utilisée');
select essai.comme('Patron', 'aal2'); select changer_reglages('{"ouvert": false}'); select essai.comme('Alice'); select essai.rien('I arrêt d’urgence');
select essai.comme('Patron', 'aal2'); select essai.vaut('I arrêt : administrateur, messages fermés', 'select count(*) from public.messages', '0'); select essai.vaut('I arrêt : administrateur, présence fermée', 'select count(*) from presents()', '0'); select essai.refuse('I arrêt : administrateur ne peut pas écrire', $q$ select envoyer_message(essai.v('cafe')::uuid, 'x') $q$, 'refusé');
select set_config('realtime.topic', 'salon:' || essai.v('cafe'), true); select essai.vaut('I arrêt : administrateur, temps réel fermé', $q$ select count(*) from realtime.messages where topic = realtime.topic() $q$, '0');
select essai.vaut('I arrêt : administrateur, règle temps réel fermée', $q$ select essai.regle('salon:' || essai.v('cafe')) $q$, 'false');
select essai.passe('I arrêt : administration maintenue', 'select count(*) from lister_signalements(); select count(*) from lister_demandes(); select count(*) from lister_membres(); select count(*) from lister_salons(); select lire_reglages()');
select essai.comme('Habile', 'aal2'); select essai.passe('I arrêt : vérifications maintenues', 'select count(*) from lister_demandes()'); select essai.comme('anon'); select essai.vaut('I arrêt : total public absent', 'select presents_total()', null);
select essai.comme('Patron', 'aal2'); select changer_reglages('{"ouvert": true, "capacite": 5}'); select essai.comme('maitre'); select essai.refuse('I13 capacité atteinte', $q$ select essai.inscrire('Trop', essai.v('c10')) $q$, 'fermées');

-- J. Départ et purge
-- Avec un vrai administrateur, celui des tests n'est plus le dernier : on contrôle alors que la règle est bien dans la fonction, sans agir sur le vrai compte
do $$ begin if essai.v('admin_reel') = 'false' then perform essai.comme('Patron', 'aal2'); perform essai.refuse('J1 dernier administrateur ne part pas', 'select supprimer_mon_compte()', 'administrateur');
  else perform essai.vaut('J1 dernier administrateur ne part pas (règle présente)', $q$ select (prosrc ~ 'where administrateur\) = 1 then\s+raise exception')::text from pg_proc where oid = 'public.supprimer_mon_compte()'::regprocedure $q$, 'true'); end if; end $$;
select essai.comme('Alice'); select essai.passe('J2 supprimer son compte', 'select supprimer_mon_compte()'); select essai.comme('maitre');
select essai.vaut('J3 plus aucune trace', $q$ select (select count(*) from auth.users where id = essai.v('Alice')::uuid) + (select count(*) from public.messages where auteur_id = essai.v('Alice')::uuid) + (select count(*) from prive.verifications where user_id = essai.v('Alice')::uuid) $q$, '0');
select essai.vaut('J3b ni copie dans les identités', $q$ select count(*) from auth.identities where user_id = essai.v('Alice')::uuid $q$, '0');
select essai.vaut('J3c mais ses traces de sécurité sont conservées', $q$ select count(*) from auth.audit_log_entries where payload ->> 'actor_id' = essai.v('Alice') $q$, '1');
update prive.comptes set cree_le = now() - interval '3 days' where id = essai.v('Emma')::uuid; select prive.purger(); select essai.vaut('J4 compte jamais confirmé effacé', $q$ select count(*) from auth.users where id = essai.v('Emma')::uuid $q$, '0');

-- P. Signalements, décisions et preuves après un départ
select essai.comme('maitre'); update prive.comptes set statut = 'verifie', methode = 'carte', moderateur = true where id = essai.v('David')::uuid;
insert into public.messages (salon_id, auteur_id, texte) select essai.v('cafe')::uuid, essai.v('Filleul')::uuid, 'voisin ' || g from generate_series(1, 8) g;
insert into public.messages (salon_id, auteur_id, texte) values (essai.v('cafe')::uuid, essai.v('David')::uuid, 'propos à garder'); insert into essai.v select 'mD', max(id)::text from public.messages;
insert into public.messages (salon_id, auteur_id, texte) values (essai.v('pharma')::uuid, essai.v('Filleul')::uuid, 'autre salon'), (essai.v('cafe')::uuid, essai.v('Filleul')::uuid, 'après');
insert into essai.v select 'mF', max(id)::text from public.messages;
delete from prive.compteurs where user_id in (essai.v('Filleul')::uuid, essai.v('Habile')::uuid);
select essai.comme('Filleul'); select essai.passe('P1 signaler', $q$ select signaler(essai.v('mD')::bigint, 'propos') $q$); select essai.comme('Habile'); select signaler(essai.v('mF')::bigint, 'spam');
select essai.comme('maitre'); insert into essai.v select 'sD', id::text from prive.signalements where message_id = essai.v('mD')::bigint; insert into essai.v select 'sF', id::text from prive.signalements where message_id = essai.v('mF')::bigint;
select essai.comme('David', 'aal2'); select essai.passe('P2 décision prise par un modérateur', $q$ select traiter_signalement(essai.v('sF')::bigint, false) $q$);
select essai.refuse('P3 un modérateur ne préserve pas', $q$ select preserver_signalement(essai.v('sD')::bigint, 'propos', 'incident essai') $q$, 'refusé');
select essai.comme('Patron', 'aal1'); select essai.refuse('P4 administrateur sans double authentification', $q$ select preserver_signalement(essai.v('sD')::bigint, 'propos', 'incident essai') $q$, 'refusé');
select essai.comme('Patron', 'aal2');
select essai.refuse('P5 sans finalité définie', $q$ select preserver_signalement(essai.v('sD')::bigint, 'curiosité', 'incident essai') $q$, 'finalité'); select essai.refuse('P6 sans motif', $q$ select preserver_signalement(essai.v('sD')::bigint, 'propos', '') $q$, 'entre 5 et 200');
select essai.refuse('P7 adresse dans le motif', $q$ select preserver_signalement(essai.v('sD')::bigint, 'propos', 'voir a@b.fr') $q$, 'adresse e-mail'); select essai.refuse('P8 durée illimitée', $q$ select preserver_signalement(essai.v('sD')::bigint, 'propos', 'incident essai', 3650) $q$, '180 jours');
select essai.refuse('P9 conversation entière', $q$ select preserver_signalement(essai.v('sD')::bigint, 'propos', 'incident essai', 90, 500) $q$, '5 au maximum'); select essai.refuse('P10 message non signalé', $q$ select preserver_signalement(-1, 'propos', 'incident essai') $q$, 'refusé');
select essai.passe('P11 préserver, avec trois voisins', $q$ insert into essai.v select 'd1', preserver_signalement(essai.v('sD')::bigint, 'propos', 'incident essai', 90, 3) $q$); select essai.refuse('P12 pas deux fois', $q$ select preserver_signalement(essai.v('sD')::bigint, 'propos', 'incident essai') $q$, 'déjà');
select essai.vaut('P13 contenu : le signalé, trois avant, un après, un seul salon', $q$ select string_agg(texte, ',') from consulter_preuve(essai.v('d1')::bigint, 'contrôle essai') $q$, 'voisin 6,voisin 7,voisin 8,propos à garder,après');
select essai.refuse('P14 consulter sans motif', $q$ select * from consulter_preuve(essai.v('d1')::bigint, '') $q$, 'motif');
select essai.comme('David'); select essai.passe('P15 la personne signalée supprime son compte', 'select supprimer_mon_compte()');
select essai.comme('Patron', 'aal2');
select essai.vaut('P16 le signalement reste, sans pseudonyme', $q$ select auteur || '|' || texte from lister_signalements() where id = essai.v('sD')::bigint $q$, 'Ancien membre ' || left(essai.v('David'), 8) || '|propos à garder');
select essai.vaut('P17 l’auteur de la décision reste distinguable', $q$ select acteur from lister_journal() where action = 'signalement classé' order by le desc, (acteur like 'Ancien%') desc limit 1 $q$, 'Ancien membre ' || left(essai.v('David'), 8));
select essai.vaut('P18 la preuve reste, intacte', $q$ select count(*) || '/' || bool_and(intacte) from consulter_preuve(essai.v('d1')::bigint, 'contrôle essai') $q$, '5/true');
select essai.comme('maitre'); select essai.vaut('P19 référence gardée, lien au compte rompu', $q$ select (auteur_id is null and auteur_ref = essai.v('David')::uuid)::text from prive.signalements where id = essai.v('sD')::bigint $q$, 'true');
select essai.vaut('P20 consultations inscrites au journal', $q$ select count(*) from prive.journal where action = 'preuve consultée' and detail like 'dossier ' || essai.v('d1') || ' :%' $q$, '2');
select essai.refuse('P21 preuve non modifiable', $q$ update prive.preuves set texte = 'faux' where dossier = essai.v('d1')::bigint $q$, 'ne se modifie pas');
do $$ declare r text; begin foreach r in array array['anon', 'Filleul', 'Habile'] loop perform essai.comme(r, 'aal2');
  perform essai.refuse('P22 tables de preuves fermées : ' || r, 'select * from prive.preuves', 'permission'); perform essai.refuse('P23 consulter : ' || r, $q$ select * from consulter_preuve(essai.v('d1')::bigint, 'curiosité') $q$); perform essai.refuse('P24 lister : ' || r, 'select * from lister_preuves()');
  perform essai.refuse('P25 clore : ' || r, $q$ select clore_preuve(essai.v('d1')::bigint, 'curiosité') $q$); perform essai.refuse('P26 prolonger : ' || r, $q$ select prolonger_preuve(essai.v('d1')::bigint, 30, 'enquete', 'curiosité sans rapport avec le dossier') $q$, case r when 'anon' then 'permission' else 'refusé' end);
  perform essai.refuse('P26b poser, lever, relire l’historique : ' || r, 'select ' || f, case r when 'anon' then 'permission' else 'refusé' end) from unnest(array[$q$poser_preservation_judiciaire(essai.v('d1')::bigint, 'curiosité')$q$, $q$lever_preservation_judiciaire(essai.v('d1')::bigint, 'curiosité sans rapport')$q$, $q$lister_reexamens(essai.v('d1')::bigint)$q$]) f; end loop; end $$;
-- Passé 7 jours : les messages ordinaires disparaissent, la preuve reste jusqu'à son terme
select essai.comme('maitre'); update public.messages set cree_le = now() - interval '31 days' where essai.a_nous(auteur_id); select prive.purger();
select essai.vaut('P27 messages ordinaires effacés, preuve gardée', $q$ select (select count(*) from public.messages where essai.a_nous(auteur_id)) || '/' || (select count(*) from prive.preuves where dossier = essai.v('d1')::bigint) $q$, '0/5');
-- R. Prolongations successives : chaque fois un réexamen motivé, daté, attribué
create function essai.echeance(p text, d interval) returns void language sql as $$ update prive.dossiers_preuves set expire_le = now() + d where id = essai.v(p)::bigint $$;
create function essai.prolonge(p text, j int, m text, s text default 'enquete') returns timestamptz language sql as $$ select public.prolonger_preuve(essai.v(p)::bigint, j, s, m) $$;
select essai.comme('Patron', 'aal2'); select essai.refuse('R1 prolonger trop tôt', $q$ select essai.prolonge('d1', 90, 'enquête interne toujours en cours') $q$, 'possible à partir du');
select essai.comme('maitre'); select essai.echeance('d1', '20 days'); select essai.comme('Patron', 'aal2');
select essai.refuse('R2 motif trop court', $q$ select essai.prolonge('d1', 60, 'en cours') $q$, '20 caractères'); select essai.refuse('R3 plus de 90 jours', $q$ select essai.prolonge('d1', 91, 'enquête interne toujours en cours') $q$, '90 jours');
select essai.refuse('R4 situation non prévue', $q$ select essai.prolonge('d1', 60, 'enquête interne toujours en cours', 'habitude') $q$, 'check'); select essai.refuse('R5 adresse dans le motif', $q$ select essai.prolonge('d1', 60, 'réponse attendue de a@b.fr depuis') $q$, 'check');
select essai.refuse('R6 durée qui ne prolonge rien', $q$ select essai.prolonge('d1', 10, 'enquête interne toujours en cours') $q$, 'ne prolonge pas');
select essai.passe('R7 premier réexamen', $q$ select essai.prolonge('d1', 60, 'enquête interne toujours en cours') $q$); select essai.refuse('R8 enchaîner aussitôt', $q$ select essai.prolonge('d1', 90, 'une autre raison tout à fait valable') $q$, 'possible à partir du');
select essai.comme('maitre'); select essai.vaut('R9 nouvelle échéance', $q$ select (expire_le = now() + interval '60 days')::text from prive.dossiers_preuves where id = essai.v('d1')::bigint $q$, 'true'); select essai.echeance('d1', '5 days');
select essai.comme('Patron', 'aal2'); select essai.refuse('R10 recopier le motif précédent', $q$ select essai.prolonge('d1', 90, '  ENQUÊTE interne toujours en cours ') $q$, 'déjà servi'); select essai.passe('R11 second réexamen', $q$ select essai.prolonge('d1', 90, 'audition prévue le mois prochain', 'procedure') $q$);
select essai.vaut('R12 historique : auteur, situation, échéances', $q$ select string_agg(situation || ':' || (decide_par = 'Patron' || essai.v('suffixe')) || ':' || round(extract(epoch from nouvelle_echeance - ancienne_echeance) / 86400), ',') from lister_reexamens(essai.v('d1')::bigint) $q$, 'enquete:true:40,procedure:true:85');
select essai.vaut('R13 journal : numéro, dates et motif', $q$ select count(*) from lister_journal() where action = 'preuve prolongée' and detail ~ ('^dossier ' || essai.v('d1') || ', réexamen n° [12], (enquete|procedure), du \d\d/\d\d/\d{4} au \d\d/\d\d/\d{4} : .{20}') $q$, '2');
select essai.comme('maitre'); select essai.refuse('R14 réexamen non modifiable', $q$ update prive.reexamens set motif = 'autre motif, réécrit après coup' where dossier = essai.v('d1')::bigint $q$, 'ne se modifie pas'); select essai.refuse('R15 ni effaçable', $q$ delete from prive.reexamens where dossier = essai.v('d1')::bigint $q$, 'ne s''efface pas');
update prive.dossiers_preuves set ouvert_le = now() - interval '300 days', conserve_depuis = now() - interval '300 days', expire_le = now() + interval '10 days' where id = essai.v('d1')::bigint; select essai.comme('Patron', 'aal2');
select essai.refuse('R16 au-delà d’un an sans demande judiciaire', $q$ select essai.prolonge('d1', 90, 'jugement attendu au printemps') $q$, 'Un an au maximum'); select essai.vaut('R17 un refus ne laisse aucune trace de réexamen', $q$ select count(*) from lister_reexamens(essai.v('d1')::bigint) $q$, '2'); select essai.passe('R18 jusqu’à un an, oui', $q$ select essai.prolonge('d1', 60, 'jugement attendu au printemps') $q$);
-- Mêmes règles pour les traces de sécurité préservées
select essai.comme('maitre'); insert into essai.v select 'gp', prive.preserver_traces('incident essai prolongé', now() - interval '3 years', now() - interval '35 months')::text;
select essai.refuse('R19 traces : pas avant le dernier mois', $q$ select prive.prolonger_preservation(essai.v('gp')::bigint, 90, 'enquete', 'enquête interne toujours en cours') $q$, 'possible à partir du'); update prive.preservations set expire_le = now() + interval '3 days' where id = essai.v('gp')::bigint;
select essai.passe('R20 traces : réexamen motivé', $q$ select prive.prolonger_preservation(essai.v('gp')::bigint, 90, 'enquete', 'enquête interne toujours en cours') $q$); select essai.vaut('R21 traces : réexamen conservé', $q$ select count(*) from prive.reexamens where preservation = essai.v('gp')::bigint $q$, '1');

-- G. Préservation judiciaire : aucun effacement possible tant qu'elle est active
select essai.comme('Patron', 'aal2'); select essai.refuse('G1 sans référence', $q$ select poser_preservation_judiciaire(essai.v('d1')::bigint, '') $q$, 'référence'); select essai.passe('G2 poser', $q$ select poser_preservation_judiciaire(essai.v('d1')::bigint, 'réquisition essai 1') $q$); select essai.refuse('G3 pas deux fois', $q$ select poser_preservation_judiciaire(essai.v('d1')::bigint, 'réquisition essai 2') $q$, 'déjà active');
select essai.refuse('G4 clôture refusée', $q$ select clore_preuve(essai.v('d1')::bigint, 'incident clos') $q$, 'Préservation judiciaire active'); select essai.vaut('G5 et rien n’a été effacé', $q$ select pieces || '/' || judiciaire from lister_preuves() where id = essai.v('d1')::bigint $q$, '5/réquisition essai 1');
select essai.comme('maitre'); select essai.refuse('G6 refusée aussi depuis l’éditeur SQL : dossier', $q$ delete from prive.dossiers_preuves where id = essai.v('d1')::bigint $q$, 'effacement impossible'); select essai.refuse('G7 pièce', $q$ delete from prive.preuves where dossier = essai.v('d1')::bigint $q$, 'qu''avec son dossier'); select essai.refuse('G8 préservation', $q$ delete from prive.preservations_judiciaires where dossier = essai.v('d1')::bigint $q$, 'qu''avec son dossier');
update prive.dossiers_preuves set expire_le = now() - interval '1 second' where id = essai.v('d1')::bigint; select essai.passe('G9 échéance dépassée : l’entretien passe', 'select prive.purger()'); select essai.vaut('G10 sans rien effacer', $q$ select count(*) from prive.preuves where dossier = essai.v('d1')::bigint $q$, '5');
select essai.comme('Patron', 'aal2'); select essai.refuse('G11 illisible tant qu’il n’est pas réexaminé', $q$ select * from consulter_preuve(essai.v('d1')::bigint, 'contrôle essai') $q$, 'réexaminez'); select essai.vaut('G12 mais signalé à l’administrateur', $q$ select (expire_le < now())::text from lister_preuves() where id = essai.v('d1')::bigint $q$, 'true');
select essai.passe('G13 réexaminer, même au-delà d’un an', $q$ select essai.prolonge('d1', 90, 'réquisition toujours en cours à ce jour', 'autorite') $q$); select essai.vaut('G14 de nouveau lisible, intact', $q$ select count(*) || '/' || bool_and(intacte) from consulter_preuve(essai.v('d1')::bigint, 'contrôle essai') $q$, '5/true');
select essai.refuse('G15 levée sans explication', $q$ select lever_preservation_judiciaire(essai.v('d1')::bigint, 'fini') $q$, '20 caractères'); select essai.passe('G16 levée motivée', $q$ select lever_preservation_judiciaire(essai.v('d1')::bigint, 'fin de réquisition confirmée par écrit') $q$);
select essai.refuse('G17 lever puis effacer dans la foulée', $q$ select clore_preuve(essai.v('d1')::bigint, 'incident clos') $q$, 'moins de trois jours'); select essai.vaut('G18 pose et levée au journal', $q$ select string_agg(action, ',' order by action) from lister_journal() where action like 'préservation judiciaire%' and detail like 'dossier ' || essai.v('d1') || ' :%' $q$, 'préservation judiciaire levée,préservation judiciaire posée');
select essai.comme('maitre'); update prive.preservations_judiciaires set levee_le = now() - interval '4 days' where dossier = essai.v('d1')::bigint; insert into essai.v select 'gt', prive.preserver_traces('incident essai traces', now() - interval '1 day', now(), essai.v('David')::uuid)::text;
select essai.comme('Patron', 'aal2'); select essai.refuse('G19 période préservée pour une enquête', $q$ select clore_preuve(essai.v('d1')::bigint, 'incident clos') $q$, 'Période préservée'); select essai.comme('maitre'); select prive.lever_preservation(essai.v('gt')::bigint);
select essai.vaut('G20 plus aucun obstacle ensuite', $q$ select prive.obstacle_effacement(essai.v('d1')::bigint) $q$, null);
update prive.dossiers_preuves set ouvert_le = now() - interval '2 days', expire_le = now() - interval '1 second' where id = essai.v('d1')::bigint;
select essai.comme('Patron', 'aal2'); select essai.refuse('P30 dossier expiré illisible aussitôt', $q$ select * from consulter_preuve(essai.v('d1')::bigint, 'contrôle essai') $q$, 'refusé');
select essai.comme('maitre'); select prive.purger(); select essai.vaut('P31 dossier expiré effacé, pièces comprises', $q$ select (select count(*) from prive.dossiers_preuves where id = essai.v('d1')::bigint) + (select count(*) from prive.preuves where dossier = essai.v('d1')::bigint) $q$, '0');
select essai.comme('Patron', 'aal2'); select essai.passe('P31b préserver de nouveau', $q$ insert into essai.v select 'd2', preserver_signalement(essai.v('sD')::bigint, 'securite', 'incident essai', 30, 5) $q$); select essai.vaut('P32 message déjà effacé : la copie du signalement suffit', $q$ select pieces from lister_preuves() where id = essai.v('d2')::bigint $q$, '1');
select essai.passe('P33 clore avant terme', $q$ select clore_preuve(essai.v('d2')::bigint, 'incident clos') $q$); select essai.vaut('P34 effacée, trace gardée au journal', $q$ select (select count(*) from lister_preuves() where id = essai.v('d2')::bigint) || '/' || (select count(*) from lister_journal() where action = 'preuve effacée' and detail like 'dossier ' || essai.v('d2') || ', 1 pièces :%') $q$, '0/1');
-- D. Date du message et date du signalement : deux informations distinctes, jamais l'une pour l'autre
select essai.comme('maitre'); create function essai.dates(p text) returns text language sql as $$ select source || ' | écrit ' || coalesce((now() - ecrit_le)::text, 'inconnu') || ' | signalé ' || coalesce((now() - signale_le)::text, '-') from public.consulter_preuve(essai.v(p)::bigint, 'contrôle essai') where nature = 'signalé' $$;
delete from prive.compteurs where user_id = essai.v('Patron')::uuid;
do $$ declare m bigint; begin -- da : message présent ; db : disparu, date relevée au signalement ; dc : disparu, date jamais relevée
  insert into public.messages (salon_id, auteur_id, texte, cree_le) values (essai.v('cafe')::uuid, essai.v('Filleul')::uuid, 'daté présent', now() - interval '3 days') returning id into m; insert into prive.signalements (message_id, auteur_id, salon, texte, motif, cree_le) values (m, essai.v('Filleul')::uuid, 'daté', 'daté présent', 'spam', now() - interval '1 day') returning id into m; insert into essai.v values ('sa', m);
  insert into public.messages (salon_id, auteur_id, texte, cree_le) values (essai.v('cafe')::uuid, essai.v('Filleul')::uuid, 'daté disparu', now() - interval '3 days') returning id into m; insert into prive.signalements (message_id, auteur_id, salon, texte, motif, cree_le) values (m, essai.v('Filleul')::uuid, 'daté', 'daté disparu', 'spam', now() - interval '1 day'); delete from public.messages where id = m; insert into essai.v select 'sb', id from prive.signalements where texte = 'daté disparu';
  insert into prive.signalements (auteur_id, salon, texte, motif, cree_le) values (essai.v('Filleul')::uuid, 'daté', 'daté inconnu', 'spam', now() - interval '1 day') returning id into m; insert into essai.v values ('sc', m); end $$;
select essai.vaut('D1 message disparu : lien rompu, date gardée', $q$ select (message_id is null)::text || '/' || (now() - message_le)::text from prive.signalements where id = essai.v('sb')::bigint $q$, 'true/3 days');
select essai.comme('Patron', 'aal2'); insert into essai.v select 'd' || k, preserver_signalement(essai.v('s' || k)::bigint, 'propos', 'incident daté', 30, 0) from unnest(array['a', 'b', 'c']) k;
select essai.vaut('D2 message présent : date du message', $q$ select essai.dates('da') $q$, 'original | écrit 3 days | signalé 1 day'); select essai.vaut('D3 message disparu : date relevée au signalement', $q$ select essai.dates('db') $q$, 'copie du signalement | écrit 3 days | signalé 1 day');
select essai.vaut('D4 date jamais relevée : inconnue, pas remplacée', $q$ select essai.dates('dc') $q$, 'copie du signalement | écrit inconnu | signalé 1 day'); select essai.vaut('D5 même règle dans la liste des signalements', $q$ select string_agg(coalesce((now() - message_le)::text, 'inconnu'), ',' order by id) from lister_signalements() where salon = 'daté' $q$, '3 days,3 days,inconnu');
select essai.comme('maitre'); select essai.refuse('D6 un « original » a toujours une date', $q$ insert into prive.preuves (dossier, nature, salon, texte, source, signale_le) values (essai.v('dc')::bigint, 'signalé', 'x', 'x', 'original', now()) $q$, 'check'); select essai.refuse('D7 compléter la date après coup', $q$ update prive.preuves set ecrit_le = signale_le where dossier = essai.v('dc')::bigint $q$, 'ne se modifie pas');
alter table prive.preuves disable trigger sceller; update prive.preuves set ecrit_le = signale_le where dossier = essai.v('dc')::bigint; alter table prive.preuves enable trigger sceller; select essai.comme('Patron', 'aal2'); select essai.vaut('D8 une date ajoutée de force se voit', $q$ select bool_and(intacte)::text from consulter_preuve(essai.v('dc')::bigint, 'contrôle essai') $q$, 'false');
-- Une demande judiciaire est protégée dès l'ouverture du dossier
select essai.comme('maitre'); insert into prive.signalements (auteur_id, salon, texte, motif) values (essai.v('Filleul')::uuid, 'daté', 'judiciaire', 'spam'); insert into essai.v select 'sj', id from prive.signalements where texte = 'judiciaire' and salon = 'daté'; select essai.comme('Patron', 'aal2');
insert into essai.v select 'dj', preserver_signalement(essai.v('sj')::bigint, 'judiciaire', 'réquisition essai 3', 30, 0); select essai.refuse('G21 dossier « demande d’une autorité » : protégé d’emblée', $q$ select clore_preuve(essai.v('dj')::bigint, 'incident clos') $q$, 'Préservation judiciaire active');
-- M. La durée maximale suit le message : ni la clôture, ni un autre signalement ne la remet à zéro
select essai.comme('maitre'); delete from prive.compteurs where user_id = essai.v('Patron')::uuid;
do $$ declare m bigint; i bigint; begin
  insert into public.messages (salon_id, auteur_id, texte) values (essai.v('cafe')::uuid, essai.v('Filleul')::uuid, 'message suivi') returning id into m; insert into essai.v values ('msuivi', m);
  insert into prive.signalements (message_id, auteur_id, par, salon, texte, motif) values (m, essai.v('Filleul')::uuid, essai.v('Habile')::uuid, 'suivi', 'message suivi', 'spam') returning id into i; insert into essai.v values ('sig1', i);
  insert into prive.signalements (message_id, auteur_id, par, salon, texte, motif) values (m, essai.v('Filleul')::uuid, essai.v('Patron')::uuid, 'suivi', 'message suivi', 'propos') returning id into i; insert into essai.v values ('sig2', i); end $$;
create function essai.garde(p text, f text, j int) returns bigint language sql as $$ select public.preserver_signalement(essai.v(p)::bigint, f, 'incident suivi', j, 0) $$;
create function essai.clos() returns void language sql as $$ select public.clore_preuve((select max(id) from public.lister_preuves()), 'incident clos') $$;
create function essai.age(d interval) returns void language sql as $$ update prive.registre_preuves set depuis = now() - d where message_ref = essai.v('msuivi')::bigint $$;
select essai.comme('Patron', 'aal2'); select essai.passe('M1 premier dossier', $q$ select essai.garde('sig1', 'propos', 90) $q$); select essai.refuse('M2 second signalement du même message, dossier ouvert', $q$ select essai.garde('sig2', 'propos', 90) $q$, 'déjà préservé dans le dossier');
select essai.comme('maitre'); update prive.dossiers_preuves set conserve_depuis = now() - interval '100 days' where message_ref = essai.v('msuivi')::bigint; select essai.age('100 days'); select essai.comme('Patron', 'aal2'); select essai.passe('M3 clore', 'select essai.clos()');
select essai.refuse('M4 clore puis recréer pour 180 jours', $q$ select essai.garde('sig1', 'propos', 180) $q$, '80 jours au plus'); select essai.refuse('M5 même chose par l’autre signalement', $q$ select essai.garde('sig2', 'propos', 90) $q$, '80 jours au plus');
select essai.passe('M6 rouvrir pour la durée restante', $q$ select essai.garde('sig2', 'propos', 80) $q$); select essai.vaut('M7 la date d’origine est gardée', $q$ select extract(day from now() - conserve_depuis)::text from lister_preuves() where motif = 'incident suivi' $q$, '100');
select essai.passe('M8 clore encore', 'select essai.clos()'); select essai.comme('maitre'); delete from public.messages where id = essai.v('msuivi')::bigint; select essai.age('181 days'); select essai.comme('Patron', 'aal2');
select essai.refuse('M9 durée épuisée, message effacé entre-temps', $q$ select essai.garde('sig1', 'propos', 1) $q$, 'Durée maximale atteinte'); select essai.refuse('M10 ni par l’autre signalement', $q$ select essai.garde('sig2', 'securite', 1) $q$, 'Durée maximale atteinte');
select essai.comme('maitre'); select prive.purger(); select essai.comme('Patron', 'aal2'); select essai.refuse('M11 l’entretien n’oublie pas la date', $q$ select essai.garde('sig1', 'propos', 1) $q$, 'Durée maximale atteinte');
select essai.comme('maitre'); select essai.age('300 days'); select essai.comme('Patron', 'aal2'); select essai.passe('M12 demande d’une autorité : possible, et protégée', $q$ select essai.garde('sig1', 'judiciaire', 180) $q$); select essai.refuse('M13 non clôturable', 'select essai.clos()', 'judiciaire active');
select essai.passe('M14 lever la préservation', $q$ select lever_preservation_judiciaire((select max(id) from lister_preuves()), 'fin de réquisition confirmée par écrit') $q$); select essai.vaut('M15 la limite d’un an revient aussitôt', $q$ select (expire_le <= conserve_depuis + interval '1 year')::text from lister_preuves() where motif = 'incident suivi' $q$, 'true');
select essai.comme('maitre'); select essai.vaut('M16 registre sans texte ni identité', $q$ select string_agg(column_name, ',' order by column_name) from information_schema.columns where table_schema = 'prive' and table_name = 'registre_preuves' $q$, 'depuis,message_ref,ouvertures');
update prive.preservations_judiciaires set levee_le = now() - interval '4 days' where dossier = (select max(id) from prive.dossiers_preuves); delete from prive.dossiers_preuves where message_ref = essai.v('msuivi')::bigint; delete from prive.signalements where message_ref = essai.v('msuivi')::bigint; select prive.purger();
select essai.vaut('M17 registre effacé quand plus rien ne reste', $q$ select count(*) from prive.registre_preuves where message_ref = essai.v('msuivi')::bigint $q$, '0');
insert into prive.empreintes (empreinte, user_id, banni) values ('essai-parti', null, false), ('essai-banni', null, true); select prive.purger(); select essai.vaut('M18 empreinte d’adresse effacée au départ, sauf bannissement', $q$ select string_agg(empreinte, ',') from prive.empreintes where empreinte like 'essai-%' $q$, 'essai-banni');

-- PV. Un même message peut être gardé comme contexte, puis comme message signalé : sa durée totale ne double pas
select essai.comme('maitre'); delete from prive.compteurs where user_id = essai.v('Patron')::uuid;
do $$ declare m bigint; i bigint; k int; begin for k in 1..3 loop insert into public.messages (salon_id, auteur_id, texte) values (essai.v('pharma')::uuid, essai.v('Filleul')::uuid, 'contexte ' || k) returning id into m; insert into essai.v values ('pm' || k, m);
  insert into prive.signalements (message_id, auteur_id, par, salon, texte, motif) values (m, essai.v('Filleul')::uuid, essai.v('Habile')::uuid, 'contexte', 'contexte ' || k, 'spam') returning id into i; insert into essai.v values ('ps' || k, i); end loop; end $$;
create function essai.pv(p text, j int, v int, f text default 'propos') returns bigint language sql as $$ select public.preserver_signalement(essai.v(p)::bigint, f, 'incident contexte', j, v) $$;
select essai.comme('Patron', 'aal2'); insert into essai.v select 'pd1', essai.pv('ps1', 180, 5); select essai.vaut('PV1 dossier avec deux voisins, trois pièces attendues', $q$ select pieces || '/' || pieces_initiales from lister_preuves() where id = essai.v('pd1')::bigint $q$, '3/3');
select essai.comme('maitre'); update prive.registre_preuves set depuis = now() - interval '25 days' where message_ref in (essai.v('pm1')::bigint, essai.v('pm2')::bigint, essai.v('pm3')::bigint); update prive.dossiers_preuves set conserve_depuis = now() - interval '25 days', ouvert_le = now() - interval '25 days' where id = essai.v('pd1')::bigint; select essai.comme('Patron', 'aal2');
select essai.refuse('PV2 voisin d’un dossier, puis signalé : pas 180 jours de plus', $q$ select essai.pv('ps2', 180, 0) $q$, 'jours au plus'); select essai.refuse('PV3 distinct, mais avec un voisin déjà gardé : durée limitée, solution indiquée', $q$ select essai.pv('ps2', 160, 1) $q$, 'jours au plus');
select essai.comme('maitre'); update prive.registre_preuves set depuis = now() where message_ref = essai.v('pm2')::bigint; select essai.comme('Patron', 'aal2'); select essai.passe('PV4 conservation distincte et justifiée : possible dans la durée restante', $q$ insert into essai.v select 'pd2', essai.pv('ps2', 90, 1) $q$); select essai.vaut('PV5 elle hérite de la première date', $q$ select extract(day from now() - conserve_depuis)::text from lister_preuves() where id = essai.v('pd2')::bigint $q$, '25');
select essai.vaut('PV6 la consultation dit où le message figure aussi', $q$ select string_agg(distinct array_to_string(aussi, ','), ' ') from consulter_preuve(essai.v('pd2')::bigint, 'contrôle essai') $q$, essai.v('pd1')); select essai.vaut('PV7 ordre chronologique, message signalé à sa place', $q$ select string_agg(texte || ':' || nature, ',') from consulter_preuve(essai.v('pd2')::bigint, 'contrôle essai') $q$, 'contexte 1:voisin,contexte 2:signalé,contexte 3:voisin');
select essai.passe('PV8 clore le premier dossier', $q$ select clore_preuve(essai.v('pd1')::bigint, 'incident clos') $q$); select essai.comme('maitre'); update prive.registre_preuves set depuis = now() - interval '170 days' where message_ref = essai.v('pm3')::bigint; delete from public.messages where id in (essai.v('pm1')::bigint, essai.v('pm2')::bigint, essai.v('pm3')::bigint); select prive.purger(); select essai.comme('Patron', 'aal2');
select essai.comme('maitre'); delete from prive.signalements where id = essai.v('ps1')::bigint; select prive.purger(); select essai.vaut('PV8b registre gardé tant qu’une copie existe', $q$ select count(*) from prive.registre_preuves where message_ref = essai.v('pm1')::bigint $q$, '1'); select essai.comme('Patron', 'aal2'); select essai.refuse('PV9 voisin devenu signalé, dossier clos, message effacé : la date n’est pas oubliée', $q$ select essai.pv('ps3', 90, 0) $q$, 'jours au plus'); select essai.vaut('PV10 le signalement renvoie vers le dossier existant', $q$ select (dossier = essai.v('pd2')::bigint)::text from lister_signalements() where id = essai.v('ps2')::bigint $q$, 'true');
select essai.comme('maitre'); update prive.dossiers_preuves set conserve_depuis = now() - interval '300 days', expire_le = now() + interval '10 days' where id = essai.v('pd2')::bigint; select essai.comme('Patron', 'aal2'); select essai.refuse('PV11 prolongations successives : un an au total', $q$ select essai.prolonge('pd2', 90, 'procédure disciplinaire en attente') $q$, 'Un an au maximum');
select poser_preservation_judiciaire(essai.v('pd2')::bigint, 'réquisition essai 4'); select essai.vaut('PV12 protection judiciaire active : aucune date d’effacement annoncée', $q$ select (judiciaire_depuis is not null)::text || '/' || (effacable_le is null)::text from lister_preuves() where id = essai.v('pd2')::bigint $q$, 'true/true');
select lever_preservation_judiciaire(essai.v('pd2')::bigint, 'fin de réquisition confirmée par écrit'); select essai.vaut('PV13 levée : date et heure exactes de la fin de protection', $q$ select (effacable_le = now() + interval '3 days')::text from lister_preuves() where id = essai.v('pd2')::bigint $q$, 'true'); select essai.refuse('PV14 et rien ne s’efface avant', $q$ select clore_preuve(essai.v('pd2')::bigint, 'incident clos') $q$, 'moins de trois jours');
select essai.comme('maitre'); update prive.preservations_judiciaires set levee_le = now() - interval '3 days 1 minute' where dossier = essai.v('pd2')::bigint; select essai.comme('Patron', 'aal2'); select essai.vaut('PV15 trois jours passés : plus aucun obstacle', $q$ select coalesce(obstacle, 'libre') || '/' || (effacable_le is null)::text from lister_preuves() where id = essai.v('pd2')::bigint $q$, 'libre/true');
-- Falsifications simulées : chaque copie changée, ajoutée ou retirée se voit
select essai.comme('maitre'); alter table prive.preuves disable trigger sceller; update prive.preuves set texte = texte || '.' where dossier = essai.v('pd2')::bigint and nature = 'voisin' and message = essai.v('pm1')::bigint; alter table prive.preuves enable trigger sceller; select essai.comme('Patron', 'aal2');
select essai.vaut('PV16 une copie modifiée d’un seul signe : elle seule est en anomalie', $q$ select count(*) filter (where not intacte) || '/' || count(*) from consulter_preuve(essai.v('pd2')::bigint, 'contrôle essai') $q$, '1/3'); select essai.comme('maitre'); alter table prive.preuves disable trigger proteger; delete from prive.preuves where dossier = essai.v('pd2')::bigint and message = essai.v('pm3')::bigint; alter table prive.preuves enable trigger proteger; select essai.comme('Patron', 'aal2');
select essai.vaut('PV17 une copie retirée se voit au nombre de pièces', $q$ select pieces || '/' || pieces_initiales from lister_preuves() where id = essai.v('pd2')::bigint $q$, '2/3'); select essai.passe('PV18 clore ensuite', $q$ select clore_preuve(essai.v('pd2')::bigint, 'incident clos') $q$); select essai.comme('maitre'); delete from prive.signalements where salon = 'contexte'; select prive.purger();
select essai.vaut('PV19 registre vidé quand plus rien ne reste', $q$ select count(*) from prive.registre_preuves where message_ref in (essai.v('pm1')::bigint, essai.v('pm2')::bigint, essai.v('pm3')::bigint) $q$, '0');

-- DO. Domaines de messagerie : rien sans source ni date, et une importation ne devine rien
select essai.comme('Patron', 'aal2'); select essai.refuse('DO1 sans source', $q$ select approuver_domaine('sdis-c.example', 'SDIS d''essai', '', current_date) $q$, 'https'); select essai.refuse('DO2 sans date', $q$ select approuver_domaine('sdis-c.example', 'SDIS d''essai', 'https://a.example/x', null) $q$, 'Date de vérification'); select essai.refuse('DO3 date à venir', $q$ select approuver_domaine('sdis-c.example', 'SDIS d''essai', 'https://a.example/x', current_date + 5) $q$, 'à venir');
select essai.vaut('DO4 importation : chaque ligne jugée seule', $q$ select string_agg(domaine || ':' || accepte, ',') from importer_domaines(jsonb_build_array(jsonb_build_object('domaine', 'SDIS-C.example', 'service', 'SDIS C', 'source', 'https://a.example/x', 'verifie_le', current_date), jsonb_build_object('domaine', 'sdis-d.example', 'service', 'SDIS D', 'verifie_le', current_date), jsonb_build_object('domaine', 'orange.fr', 'service', 'SDIS E', 'source', 'https://a.example/x', 'verifie_le', current_date), jsonb_build_object('domaine', 'sdis-f.example', 'service', 'SDIS F', 'source', 'https://a.example/x', 'verifie_le', 'hier matin'))) $q$, 'SDIS-C.example:true,sdis-d.example:false,orange.fr:false,sdis-f.example:false');
select essai.vaut('DO5 enregistré avec sa source, en minuscules', $q$ select service || '|' || source from lister_domaines() where domaine = 'sdis-c.example' $q$, 'SDIS C|https://a.example/x'); select essai.comme('service_role'); select essai.refuse('DO6 correspondance exacte : pas de sous-domaine', $q$ select serveur_creer_code(essai.v('Chloé')::uuid, 'mail.sdis-c.example', 'hS', true, '1') $q$, 'non approuvé'); select essai.comme('Filleul', 'aal2'); select essai.refuse('DO7 un membre n’importe rien', $q$ select importer_domaines('[]') $q$, 'refusé');

-- RG. Régularisation des anciens comptes : seulement sur décision, sans perte de compte
select essai.comme('maitre'); alter table prive.comptes disable trigger exiger_preuve; update prive.comptes set methode = 'mail', verificateur = true, cree_le = now() - interval '90 days' where id = essai.v('Filleul')::uuid; alter table prive.comptes enable trigger exiger_preuve; insert into essai.v select 'rg', count(*)::text from prive.comptes where statut = 'verifie' and methode = 'mail' and not administrateur;
select essai.vaut('RG1 un ancien compte garde son accès tant que rien n’est décidé', $q$ select statut from prive.comptes where id = essai.v('Filleul')::uuid $q$, 'verifie'); 
-- Dans une sous-transaction annulée : les vrais comptes concernés ne changent pas, même le temps de l'essai
do $$ declare a text; b text; c text; d text; r text; begin begin a := prive.regulariser_comptes_mail()::text; perform prive.purger(); select statut || '/' || (verifie_le is null)::text into b from prive.comptes where id = essai.v('Filleul')::uuid;
  perform essai.comme('Filleul'); select count(*) into c from public.messages; perform essai.comme('maitre'); update prive.comptes set a_prouver_depuis = now() - interval '31 days' where id = essai.v('Filleul')::uuid; delete from prive.demandes where user_id = essai.v('Filleul')::uuid; perform prive.purger(); select count(*) into d from prive.comptes where id = essai.v('Filleul')::uuid;
  raise exception '%|%|%|%', a, b, c, d; exception when raise_exception then r := sqlerrm; end;
  perform essai.vaut('RG2 régularisation : tous les comptes concernés, aucun autre', format('select %L', split_part(r, '|', 1)), essai.v('rg')); perform essai.vaut('RG3 compte gardé, 30 jours pour présenter une preuve', format('select %L', split_part(r, '|', 2)), 'en_attente/true'); perform essai.vaut('RG4 plus d’accès entre-temps', format('select %L', split_part(r, '|', 3)), '0'); perform essai.vaut('RG5 sans réponse après 30 jours : effacé', format('select %L', split_part(r, '|', 4)), '0'); end $$;
select essai.comme('maitre'); update prive.comptes set methode = 'parrain', verificateur = false, cree_le = now() where id = essai.v('Filleul')::uuid; select essai.comme('Filleul'); select essai.refuse('RG6 un membre ne régularise personne', 'select prive.regulariser_comptes_mail()', 'permission'); select essai.comme('maitre');

-- V. Version de la charte
select essai.vaut('V1 version enregistrée à l’inscription', $q$ select count(*) from prive.acceptations where compte = essai.v('Filleul')::uuid and version = prive.charte_en_vigueur() $q$, '1');
select essai.comme('Filleul'); select essai.vaut('V2 accès avec la version en vigueur', 'select (count(*) > 0)::text from salons', 'true'); select essai.refuse('V3 un membre ne publie pas de charte', $q$ select prive.publier_charte(99, repeat('a', 600), repeat('b', 600)) $q$, 'permission'); select essai.refuse('V4 ni ne lit les acceptations', 'select * from prive.acceptations', 'permission');
select essai.comme('maitre'); insert into essai.v select 'charte', prive.charte_en_vigueur()::text; select essai.refuse('V5 pas de version sautée', $q$ select prive.publier_charte(prive.charte_en_vigueur() + 2, repeat('a', 600), repeat('b', 600)) $q$, 'prochaine version'); select essai.refuse('V6 texte complet obligatoire', $q$ select prive.publier_charte(prive.charte_en_vigueur() + 1, 'x', 'y') $q$, 'texte complet');
select essai.passe('V7 publier la version suivante', $q$ select prive.publier_charte(prive.charte_en_vigueur() + 1, repeat('a', 600), repeat('b', 600)) $q$); select essai.comme('Filleul');
select essai.vaut('V8 sans nouvel accord : plus aucun message lisible', 'select count(*) from messages', '0'); select essai.refuse('V9 ni écriture', $q$ select envoyer_message(essai.v('cafe')::uuid, 'bonjour') $q$); select essai.vaut('V10 la page le sait', $q$ select (mon_compte() ->> 'charte_acceptee') || '/' || ((mon_compte() ->> 'charte')::int - essai.v('charte')::int) $q$, 'false/1');
select essai.refuse('V11 accepter l’ancienne version', $q$ select accepter_charte(essai.v('charte')::int) $q$, 'vient de changer'); select essai.passe('V12 accepter la nouvelle', $q$ select accepter_charte(essai.v('charte')::int + 1) $q$); select essai.passe('V13 de nouveau dans les salons', $q$ select envoyer_message(essai.v('cafe')::uuid, 'bonjour') $q$);
select essai.comme('Patron', 'aal2'); select essai.passe('V14 l’administration reste accessible sans attendre', 'select lire_reglages()'); select essai.comme('anon'); select essai.refuse('V15 un visiteur n’accepte rien', 'select accepter_charte(1)', 'permission');
select essai.comme('maitre'); select essai.vaut('V16 historique : une ligne par version acceptée', $q$ select count(*) from prive.acceptations where compte = essai.v('Filleul')::uuid $q$, '2'); insert into prive.acceptations (compte, version) select id, prive.charte_en_vigueur() from prive.comptes where id::text in (select val from essai.v) on conflict do nothing;
select essai.vaut('V17 chaque version publiée est archivée mot pour mot, conforme à son empreinte', $q$ select count(*) filter (where charte is null or empreinte <> encode(sha256(convert_to(charte || confidentialite, 'UTF8')), 'hex')) from prive.chartes $q$, '0'); select essai.refuse('V18 une version publiée ne se réécrit pas', $q$ update prive.chartes set charte = replace(charte, 'a', 'b') where version = 1 $q$, 'ne se modifie pas'); select essai.refuse('V19 ni ne s’efface', 'delete from prive.chartes where version = 1', 'ne se modifie pas');
-- N. Notifications de modération et alertes
select essai.comme('maitre'); delete from prive.avis where essai.a_nous(membre); delete from prive.courriels where essai.a_nous(user_id); delete from prive.compteurs where essai.a_nous(user_id);
create function essai.avis(p text) returns text language sql as $$ select coalesce(string_agg(genre || coalesce(':' || motif, '') || case when courriel then ':mail' else '' end, ',' order by id), '') from prive.avis where membre = essai.v(p)::uuid $$;
create function essai.depose(p_auteur text, p_texte text, p_cle text) returns void language plpgsql as $$ declare m bigint; begin insert into public.messages (salon_id, auteur_id, texte) values (essai.v('cafe')::uuid, essai.v(p_auteur)::uuid, p_texte) returning id into m; insert into essai.v values (p_cle, m) on conflict (cle) do update set val = excluded.val; end $$;
create function essai.traite(p_cle text, p_retirer boolean, p_motif text default null) returns void language sql as $$ select public.traiter_signalement((select s.id from prive.signalements s where s.message_id = essai.v(p_cle)::bigint and s.decision is null limit 1), p_retirer, p_motif) $$; alter function essai.traite(text, boolean, text) security invoker;
create function essai.sig(p_cle text) returns bigint language sql security definer as $$ select id from prive.signalements where message_id = essai.v(p_cle)::bigint and decision is null limit 1 $$;
select essai.depose('Habile', 'texte très reconnaissable 1', 'n1'); select essai.depose('Habile', 'texte très reconnaissable 2', 'n2'); select essai.depose('Habile', 'texte très reconnaissable 3', 'n3');
select essai.comme('Filleul'); select signaler(essai.v('n1')::bigint, 'patient'); select essai.comme('maitre'); select essai.vaut('N1 masquage automatique : auteur averti, sans e-mail', $q$ select essai.avis('Habile') $q$, 'masque:patient');
select essai.comme('Patron', 'aal2'); select essai.refuse('N2 motif libre refusé', $q$ select traiter_signalement(essai.sig('n1'), true, 'signalé par Filleul') $q$, 'dans la liste'); select essai.passe('N3 supprimer avec un motif prédéfini', $q$ select traiter_signalement(essai.sig('n1'), true, 'tiers') $q$);
select essai.comme('maitre'); select essai.vaut('N4 suppression notifiée, avec e-mail', $q$ select essai.avis('Habile') $q$, 'masque:patient,retire:tiers:mail'); select essai.vaut('N5 la personne qui a signalé connaît la suite', $q$ select essai.avis('Filleul') $q$, 'signalement_suivi');
select essai.comme('Habile'); select essai.vaut('N6 avis complet : nature, motif, article, humain ou automatique, recours, référence', $q$ select count(*) from mes_avis() where texte ~ 'supprimé définitivement. Motif : .*article 2.*par une personne de l''équipe.*contester.*D-[0-9]+.*saisir la justice' and nouveau $q$, '1');
select essai.vaut('N7 rien sur la personne qui a signalé, ni sur le texte', $q$ select count(*) from mes_avis() where texte ilike '%filleul%' or texte ilike '%reconnaissable%' $q$, '0'); select essai.vaut('N8 avis lus', $q$ select mon_compte() ->> 'avis' $q$, '0');
select essai.comme('maitre'); select essai.vaut('N9 e-mail : ni identité, ni texte du message', $q$ select count(*) filter (where motif ilike '%Filleul%' or motif ilike '%reconnaissable%') || '/' || count(*) from prive.courriels where genre = 'moderation' $q$, '0/1');
select essai.comme('Filleul'); select signaler(essai.v('n2')::bigint, 'propos'); select signaler(essai.v('n3')::bigint, 'spam'); select essai.comme('maitre'); select essai.vaut('N10 signalement sans masquage : l’auteur n’en sait rien', $q$ select essai.avis('Habile') $q$, 'masque:patient,retire:tiers:mail');
select essai.comme('Patron', 'aal2'); select traiter_signalement(essai.sig('n2'), true); select traiter_signalement(essai.sig('n3'), false); select essai.comme('maitre'); select essai.vaut('N11 motif repris du signalement, un seul e-mail par jour, classement non révélé', $q$ select essai.avis('Habile') $q$, 'masque:patient,retire:tiers:mail,retire:propos');
select essai.vaut('N12 signalement classé : réponse à son auteur', $q$ select essai.avis('Filleul') $q$, 'signalement_suivi,signalement_suivi,signalement_classe'); select essai.depose('Habile', 'à restaurer', 'n4'); select essai.comme('Filleul'); select signaler(essai.v('n4')::bigint, 'operationnel');
select essai.comme('Patron', 'aal2'); select traiter_signalement(essai.sig('n4'), false); select essai.comme('maitre'); select essai.vaut('N13 message masqué puis rétabli : auteur averti', $q$ select right(essai.avis('Habile'), 28) $q$, 'masque:operationnel,restaure');
select essai.comme('Filleul'); select essai.refuse('N14 lire la table des avis', 'select * from prive.avis', 'permission'); select essai.vaut('N15 on ne voit que ses avis', $q$ select count(*) from mes_avis() where texte not like 'Votre signalement%' $q$, '0'); select essai.comme('anon'); select essai.refuse('N16 visiteur', 'select * from mes_avis()', 'permission');
select essai.comme('maitre'); update prive.comptes set moderateur = true, verificateur = false, habilite = false where id = essai.v('Habile')::uuid; select essai.comme('Habile', 'aal2'); select essai.refuse('N17 modérateur : pas plus de sept jours', $q$ select suspendre_membre(essai.v('Filleul')::uuid, 169, 'propos') $q$, 'Sept jours'); select essai.passe('N18 modérateur : sept jours', $q$ select suspendre_membre(essai.v('Filleul')::uuid, 168, 'harcelement') $q$);
select essai.comme('Filleul'); select essai.vaut('N19 suspendu : il lit la décision, sa durée et son recours', $q$ select count(*) from mes_avis() where texte ~ 'suspendu jusqu''au .*harcèlement.*contester' $q$, '1'); select essai.comme('Patron', 'aal2'); select essai.passe('N20 administrateur : au-delà', $q$ select suspendre_membre(essai.v('Filleul')::uuid, 720, 'recidive') $q$); select retablir_membre(essai.v('Filleul')::uuid);
select essai.comme('maitre'); select essai.vaut('N21 accès : toujours un e-mail', $q$ select (essai.avis('Filleul') like '%,suspension:harcelement:mail,suspension:recidive:mail,retablissement:mail')::text $q$, 'true'); select essai.depose('Filleul', 'encore là', 'n5');
select essai.comme('Patron', 'aal2'); select essai.refuse('N22 supprimer sans motiver', $q$ select supprimer_message(essai.v('n5')::bigint) $q$, 'motivée');
select essai.comme('maitre'); delete from prive.courriels where essai.a_nous(user_id); delete from prive.alertes where true; insert into prive.demandes (user_id, methode, domaine) select essai.v('Chloé')::uuid, 'parrain', null where not exists (select 1 from prive.demandes);
create function essai.alertes() returns text language sql as $$ select coalesce(string_agg(p.pseudo || ':' || case when c.motif like '%sensible%' then 'urgent' else 'recap' end, ',' order by p.pseudo, c.id), '') from prive.courriels c join public.profils p on p.id = c.user_id where c.genre = 'alerte' and essai.a_nous(c.user_id) $$;
insert into prive.alertes values ('quotidien', now()), ('urgent', now()); select prive.alerter(); select essai.vaut('N23 rien d’urgent : aucun e-mail', 'select essai.alertes()', ''); select essai.depose('Filleul', 'patient reconnaissable', 'n6');
insert into prive.signalements (message_id, auteur_id, par, salon, texte, motif) values (essai.v('n6')::bigint, essai.v('Filleul')::uuid, essai.v('Patron')::uuid, 'Le café du SSSM', 'patient reconnaissable', 'patient'); update prive.alertes set le = now() - interval '30 minutes' where cle = 'urgent'; select prive.alerter(); select essai.vaut('N23b pas plus d’un e-mail par heure', 'select essai.alertes()', '');
update prive.alertes set le = now() - interval '61 minutes' where cle = 'urgent'; select prive.alerter(); select prive.alerter();
select essai.vaut('N24 urgence : modérateurs et administrateurs, une seule fois', 'select essai.alertes()', 'Habile' || essai.v('suffixe') || ':urgent,Patron' || essai.v('suffixe') || ':urgent'); select essai.vaut('N25 alerte sans contenu ni nom', $q$ select count(*) from prive.courriels where genre = 'alerte' and motif ilike any (array['%reconnaissable%','%filleul%','%café%']) $q$, '0');
delete from prive.courriels where essai.a_nous(user_id); delete from prive.alertes where cle = 'quotidien'; do $$ begin if (now() at time zone 'Europe/Paris')::time >= '08:00' then perform prive.alerter(); perform prive.alerter(); perform essai.vaut('N26 récapitulatif : une fois par jour', 'select essai.alertes()', 'Habile' || essai.v('suffixe') || ':recap,Patron' || essai.v('suffixe') || ':recap');
  perform essai.vaut('N27 chacun ne reçoit que ce qu’il peut traiter', $q$ select count(*) from prive.courriels c join public.profils p on p.id = c.user_id where c.genre = 'alerte' and essai.a_nous(c.user_id) and p.pseudo like 'Habile%' and c.motif ~ 'inscription|échéance|Brevo|offre' $q$, '0');
  else perform prive.alerter(); perform essai.vaut('N26 récapitulatif : pas avant 8 h', 'select essai.alertes()', ''); perform essai.vaut('N27 idem', 'select 0', '0'); end if; end $$;
-- Affluence : les annonces coûteuses s'arrêtent, les messages non
delete from prive.presences where essai.a_nous(user_id); create function essai.annonces(p text) returns bigint language sql as $$ select coalesce(sum(temps_reel), 0) from prive.stats_jour where jour = prive.jour() $$;
select essai.vaut('N29 affluence au-delà de 50 présents seulement', $q$ select (prive.affluence() = ((select count(*) from prive.presences where vu_le > now() - interval '90 seconds') > 50))::text $q$, 'true');
do $$ declare avant bigint; calme bigint; begin perform essai.comme('Filleul'); perform battre(essai.v('cafe')::uuid); perform essai.comme('maitre'); create or replace function prive.affluence() returns boolean language sql stable security definer set search_path = '' as 'select true';
  avant := essai.annonces(''); perform essai.comme('Filleul'); perform quitter(); perform battre(essai.v('cafe')::uuid); perform je_tape(essai.v('cafe')::uuid); perform essai.comme('maitre'); calme := essai.annonces('');
  perform essai.vaut('N30 affluence : entrée, sortie et saisie sans annonce', format('select %s', calme - avant), '0'); perform essai.comme('Filleul'); perform envoyer_message(essai.v('cafe')::uuid, 'dans la foule'); perform essai.comme('maitre'); perform essai.vaut('N31 affluence : les messages restent annoncés', format('select (%s > 0)::text', essai.annonces('') - calme), 'true'); end $$;
select essai.vaut('N28 huit motifs, tous rattachés à la charte', $q$ select count(*) from unnest(array['patient','operationnel','tiers','propos','harcelement','spam','compte','recidive']) m where prive.motif_moderation(m) ~ 'charte, article [1-5]' $q$, '8');

-- Durées des signalements
select essai.comme('maitre'); insert into prive.signalements (auteur_id, salon, texte, motif, decision, traite_le, cree_le) select essai.v('Filleul')::uuid, 'essai', t, 'spam', d, now() - a, now() - a from (values ('classé 20 j', 'restaure', interval '20 days'), ('classé 31 j', 'restaure', '31 days'), ('retiré 5 mois', 'retire', '5 months'), ('retiré 7 mois', 'retire', '7 months'), ('attente 5 mois', null, '5 months'), ('attente 7 mois', null, '7 months')) x(t, d, a);
update prive.signalements set traite_le = null where decision is null and salon = 'essai'; select prive.purger();
select essai.vaut('P35 durées des signalements', $q$ select string_agg(texte, ',' order by texte) from prive.signalements where salon = 'essai' $q$, 'attente 5 mois,classé 20 j,retiré 5 mois');

-- L. Statistiques agrégées
-- Sur une journée de 2001 : aucune activité réelle ne s'y mélange
select essai.comme('maitre'); 
insert into prive.activite select date '2001-06-15' - 8, id from public.profils where essai.a_nous(id); insert into prive.activite select date '2001-06-15', essai.v(c)::uuid from unnest(array['Patron', 'Habile']) c;
select prive.agreger('2001-06-15'); select prive.agreger('2001-06-15'); insert into essai.v select 'np', count(*)::text from public.profils where essai.a_nous(id);
select essai.vaut('L1 actifs jour, 7 et 30 jours', $q$ select concat_ws(',', actifs_jour, actifs_7j, actifs_30j) from prive.stats_jour where jour = '2001-06-15' $q$, '2,2,' || essai.v('np'));
select essai.vaut('L2 fidélité : revenus sur base', $q$ select revenus_7j || '/' || base_7j from prive.stats_jour where jour = '2001-06-15' $q$, '2/' || essai.v('np'));
select essai.vaut('L3 inscriptions comptées', $q$ select (inscriptions >= 9)::text from prive.stats_jour where jour = prive.jour() $q$, 'true');
select essai.comme('Patron', 'aal2'); select essai.vaut('L4 statistiques complètes', $q$ select string_agg(k, ',' order by k) from jsonb_object_keys(statistiques()) k $q$, 'capacite,en_attente,heures,inscrits,jours,metiers,presents,quotas,salons,verifies');
select essai.vaut('L5 aucun pseudonyme ni identifiant dans les statistiques', $q$ select (statistiques()::text || export_partenaires()::text) ~ '(Patron|Habile|Filleul|[0-9a-f]{8}-[0-9a-f]{4}-)' $q$, 'false');
select essai.vaut('L6 dossier partenaires : petits effectifs retirés', $q$ select count(*) from jsonb_each_text(export_partenaires() -> 'professions') where value is null or value::int < 5 $q$, '0');
select essai.comme('Filleul', 'aal2'); select essai.refuse('L7 dossier partenaires : membre', 'select export_partenaires()', 'refusé'); select essai.comme('maitre');

-- K. Contrôles généraux : une future modification qui ouvrirait une porte doit faire échouer ces tests
select essai.vaut('K1 RLS active partout', $q$ select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace where c.relkind in ('r','p') and n.nspname in ('public','prive') and not c.relrowsecurity $q$, '0');
select essai.vaut('K2 aucune table ouverte aux anonymes', $q$ select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace where c.relkind in ('r','v','m','p') and n.nspname in ('public','prive') and has_table_privilege('anon', c.oid, 'select,insert,update,delete') $q$, '0');
select essai.vaut('K3 anonymes : une seule fonction', $q$ select string_agg(p.proname, ',') from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname in ('public','prive') and has_function_privilege('anon', p.oid, 'execute') and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e') $q$, 'presents_total');
select essai.vaut('K4 aucune table privée accordée', $q$ select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace where c.relkind = 'r' and n.nspname = 'prive' and has_table_privilege('authenticated', c.oid, 'select,insert,update,delete') $q$, '0');
select essai.vaut('K5 fonctions à droits élevés protégées', $q$ select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname in ('public','prive') and p.prosecdef and not exists (select 1 from unnest(p.proconfig) x where x like 'search_path=%') $q$, '0');
select essai.vaut('K6 fonctions serveur réservées', $q$ select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname like 'serveur\_%' and has_function_privilege('authenticated', p.oid, 'execute') $q$, '0');
select essai.vaut('K7 écriture directe : blocages seulement', $q$ select string_agg(c.relname, ',') from pg_class c join pg_namespace n on n.oid = c.relnamespace where c.relkind = 'r' and n.nspname = 'public' and has_table_privilege('authenticated', c.oid, 'insert,update,delete,truncate') $q$, 'blocages');
select essai.vaut('K8 aucune émission temps réel', $q$ select count(*) from pg_policies where schemaname = 'realtime' and cmd in ('INSERT','ALL') $q$, '0');
select essai.vaut('K10 fonctions internes de Supabase fermées aux membres', $q$ select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.prorettype = 'event_trigger'::regtype and (has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('anon', p.oid, 'execute')) $q$, '0');
create table public.essai_rls_auto (n int);
select essai.vaut('K11 protection automatique des nouvelles tables intacte, si installée', $q$ select (not exists (select 1 from pg_event_trigger where evtname = 'ensure_rls' and evtenabled <> 'D') or (select relrowsecurity from pg_class where oid = 'public.essai_rls_auto'::regclass))::text $q$, 'true');
drop table public.essai_rls_auto;
select essai.vaut('K9 espace justificatifs privé', $q$ select public::text from storage.buckets where id = 'justificatifs' $q$, 'false');

-- T. Traces de sécurité, journal applicatif et incidents
create function essai.trace(p text, p_age interval, p_action text, p_acteur text default null) returns void language sql as $$
  with n as (insert into auth.audit_log_entries (id, payload, created_at) values (gen_random_uuid(), json_strip_nulls(json_build_object('action', p_action, 'actor_id', p_acteur)), now() - p_age) returning id) insert into essai.v select 't:' || p, id::text from n $$;
create function essai.reste(p text) returns text language sql as $$ select count(*)::text from auth.audit_log_entries where id::text = essai.v('t:' || p) $$;
select essai.comme('maitre');
select essai.trace('sans_acteur', '5 months', 'login'), essai.trace('inconnue', '5 months', 'action_future', gen_random_uuid()::text), essai.trace('admin', '5 months', 'user_deleted', '00000000-0000-0000-0000-000000000000'), essai.trace('supprime', '5 months', 'login', essai.v('Alice')),
  essai.trace('ancienne', '7 months', 'login', essai.v('Patron')), essai.trace('ancienne_sans', '7 months', 'user_modified'), essai.trace('session', '20 days', 'token_refreshed', essai.v('Patron')), essai.trace('session_vieille', '31 days', 'token_refreshed', essai.v('Patron')),
  essai.trace('revocation', '5 months', 'token_revoked', essai.v('Patron')), essai.trace('gel_tout', '13 months', 'login'), essai.trace('gel_compte', '10 months', 'login', essai.v('Alice')), essai.trace('gel_autre', '10 months', 'login', essai.v('Patron'));
insert into auth.audit_log_entries (id, payload, created_at) select i, null, now() - interval '5 months' from (select gen_random_uuid() i) x; insert into essai.v select 't:vide', id::text from auth.audit_log_entries where payload is null and created_at = now() - interval '5 months' limit 1;
insert into prive.journal (le, domaine, action, detail) values (now() - interval '14 months', 'moderation', 'essai', 'conservé'), (now() - interval '20 months', 'moderation', 'essai', 'effacé');
select essai.passe('T1 préserver une période', $q$ insert into essai.v select 'g1', prive.preserver_traces('incident essai 1', now() - interval '15 months', now() - interval '12 months') $q$);
select essai.passe('T2 préserver un compte, même supprimé', $q$ insert into essai.v select 'g2', prive.preserver_traces('incident essai 2', now() - interval '11 months', now() - interval '9 months', essai.v('Alice')::uuid) $q$);
select essai.refuse('T3 préservation sans motif refusée', $q$ select prive.preserver_traces('', now()) $q$, 'check');
select essai.passe('T4 effacement programmé', 'select prive.purger_traces()'); select prive.purger();
select essai.vaut('T5 gardé : événement sans acteur', $q$ select essai.reste('sans_acteur') $q$, '1'); select essai.vaut('T6 gardé : événement sans contenu', $q$ select essai.reste('vide') $q$, '1');
select essai.vaut('T7 gardé : type d’événement inconnu', $q$ select essai.reste('inconnue') $q$, '1'); select essai.vaut('T8 gardé : action d’administration', $q$ select essai.reste('admin') $q$, '1');
select essai.vaut('T9 gardé : compte supprimé', $q$ select essai.reste('supprime') $q$, '1'); select essai.vaut('T10 gardé : session révoquée', $q$ select essai.reste('revocation') $q$, '1');
select essai.vaut('T11 effacé après six mois', $q$ select essai.reste('ancienne') || essai.reste('ancienne_sans') $q$, '00');
select essai.vaut('T12 renouvellement de session : 20 jours gardé, 31 jours effacé', $q$ select essai.reste('session') || essai.reste('session_vieille') $q$, '10');
select essai.vaut('T13 incident : période préservée au-delà d’un an', $q$ select essai.reste('gel_tout') $q$, '1'); select essai.vaut('T14 incident : compte visé préservé, les autres effacés', $q$ select essai.reste('gel_compte') || essai.reste('gel_autre') $q$, '10');
select essai.vaut('T15 incident : journal applicatif préservé', $q$ select string_agg(detail, ',') from prive.journal where action = 'essai' $q$, 'conservé');
select prive.lever_preservation(essai.v('g1')::bigint), prive.lever_preservation(essai.v('g2')::bigint); select prive.purger_traces(); select prive.purger();
select essai.vaut('T15b préservation : toujours une date de fin', $q$ select count(*) from prive.preservations where expire_le is null or expire_le > now() + interval '181 days' $q$, '0');
select essai.vaut('T16 levée : l’effacement normal reprend', $q$ select essai.reste('gel_tout') || essai.reste('gel_compte') || (select count(*) from prive.journal where action = 'essai') $q$, '000');
select essai.vaut('T17 préservations inscrites au journal', $q$ select count(*) from prive.journal where action in ('traces préservées', 'préservation levée') and le = now() $q$, '7');
select essai.refuse('T18 consulter sans motif', $q$ select * from prive.consulter_traces('', now() - interval '1 year') $q$, 'motif');
select essai.vaut('T19 consultation motivée', $q$ select count(*) from prive.consulter_traces('contrôle essai', now() - interval '1 year', 'infinity', essai.v('Alice')::uuid) $q$, '2');
select essai.vaut('T19b et inscrite au journal', $q$ select count(*) from prive.journal where action = 'traces de sécurité consultées' and detail = 'contrôle essai' $q$, '1');
create function essai.illisible(nom text, q text) returns void language plpgsql as $$ declare n text; begin begin execute q into n; exception when insufficient_privilege then n := '0'; end; insert into essai.resultats (ok, nom, detail) values (n = '0', nom, 'obtenu ' || n); end $$;
do $$ declare r text; begin foreach r in array array['anon', 'Filleul', 'Patron'] loop perform essai.comme(r, 'aal2');
  perform essai.illisible('T20 traces illisibles : ' || r, 'select count(*) from auth.audit_log_entries'); perform essai.illisible('T21 préservations illisibles : ' || r, 'select count(*) from prive.preservations');
  perform essai.refuse('T22 effacer les traces : ' || r, 'select prive.purger_traces()', 'permission'); perform essai.refuse('T23 consulter les traces : ' || r, $q$ select * from prive.consulter_traces('motif', now()) $q$, 'permission'); end loop; end $$;
select essai.comme('maitre');
-- Nettoyage des identités : un contenu inattendu ne doit jamais bloquer une connexion, ni être altéré
create function essai.identite(c jsonb) returns text language plpgsql as $$ declare r text; begin update auth.identities set identity_data = c where user_id = essai.v('Patron')::uuid returning identity_data::text into r; return r; end $$;
select essai.vaut('T24 identité : contenu inattendu accepté tel quel', $q$ select essai.identite('[]') || essai.identite('"texte"') || essai.identite('null') $q$, '[]"texte"null');
select essai.vaut('T25 identité : rubriques inconnues préservées', $q$ select essai.identite('{"sub": "x", "nouvelle": {"code": 1}, "code": "x"}') $q$, '{"sub": "x", "nouvelle": {"code": 1}}');

-- W. Protection « safeupdate » de Supabase : l'API refuse tout UPDATE ou DELETE sans WHERE, même à l'intérieur des fonctions.
-- L'éditeur SQL ne la charge pas : ces contrôles lisent donc le code réellement installé. L'essai à travers l'API est dans tests/local/essai_api.py.
create function essai.sans_where(p text) returns setof text language sql immutable as $$ select left(m[1], 80) from regexp_matches(regexp_replace(p, '--[^\n]*', '', 'g'),
  '(\mupdate\s+(?:only\s+)?[\w."%]+(?:\s+(?:as\s+)?\w+)?\s+set\M[^;]*|\mdelete\s+from\M[^;]*)', 'gi') m where m[1] !~* '\mwhere\M' $$;
select essai.vaut('W1 aucune fonction avec UPDATE ou DELETE sans WHERE', $q$ select string_agg(p.oid::regprocedure || ' : ' || x, ' / ') from pg_proc p join pg_namespace n on n.oid = p.pronamespace, essai.sans_where(p.prosrc) x where n.nspname in ('public', 'prive') $q$, null);
select essai.vaut('W2 le contrôle précédent sait repérer un oubli', $q$ select count(*) from unnest(array['update prive.reglages set ouvert = true;', 'begin delete from prive.presences; end', 'update a x set b = 1; delete from c where d;', 'update prive.reglages set a = 1 where id; insert into t values (1) on conflict (a) do update set a = 2;']) t, essai.sans_where(t) $q$, '3');
select essai.vaut('W3 protection Supabase active sur l’API', $q$ select (array_to_string(rolconfig, ',') like '%safeupdate%')::text from pg_roles where rolname = 'authenticator' $q$, 'true');
select essai.comme('Patron', 'aal2'); select essai.passe('W4 fermer La Caserne', $q$ select changer_reglages('{"ouvert": false}') $q$); select essai.passe('W5 rouvrir La Caserne', $q$ select changer_reglages('{"ouvert": true}') $q$); select essai.comme('maitre');

-- Z. Les lignes présentes avant l'essai sont toutes là, à l'identique
select essai.comme('maitre'); create table essai.apres as select * from essai.empreintes();
select essai.vaut('Z1 comptes réels intacts', $q$ select string_agg(distinct nom, ', ') from (select * from essai.avant except all select * from essai.apres) x where nom in ('auth.users','auth.identities','prive.comptes','public.profils') $q$, null);
select essai.vaut('Z2 autres données réelles intactes', $q$ select string_agg(distinct nom, ', ') from (select * from essai.avant except all select * from essai.apres) x where nom not in ('auth.users','auth.identities','prive.comptes','public.profils') $q$, null);

select count(*) filter (where ok) as reussis, count(*) filter (where not ok) as echecs, count(*) filter (where ok is null) as a_refaire,
  coalesce(string_agg(case when ok is null then 'À refaire après une première connexion : ' || nom else 'ÉCHEC ' || nom || ' [' || coalesce(detail, '') || ']' end, E'\n' order by n) filter (where ok is not true), 'Tout est conforme') as details from essai.resultats;
rollback;
