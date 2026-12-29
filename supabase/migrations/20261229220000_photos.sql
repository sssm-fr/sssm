-- La Caserne : correctif n° 8, FACULTATIF. Photographies des salons, changées depuis l'administration. À exécuter après correctif_admission.sql, ou plus tard.
-- Sans lui, ou sans photo, chaque salon garde son habillage par défaut. Rejouable. Ne touche ni aux comptes, ni aux preuves, ni aux réglages.
begin;
do $$ begin if to_regprocedure('prive.admission_prouvee(text)') is null then raise exception 'Installez d''abord la dernière version de correctif_admission.sql'; end if; end $$;
create table if not exists prive.photos (
  code text primary key check (code ~ '^[a-z][a-z0-9-]{1,40}$'),
  petite text not null, grande text not null,        -- deux tailles déjà allégées par la page : téléphone et ordinateur
  credit text not null check (length(credit) between 3 and 120),
  source text not null check (length(source) between 5 and 300),
  ajoute_par uuid references public.profils on delete set null, ajoute_le timestamptz not null default now()
);
alter table prive.photos enable row level security; revoke all on prive.photos from public, anon, authenticated, service_role;
-- Espace privé : lu par les membres seulement, écrit par un administrateur en double authentification. 300 Ko au plus par fichier
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values ('photos', 'photos', false, 307200, array['image/webp','image/jpeg'])
  on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;
create or replace function prive.peut_voir_photos() returns boolean language sql stable security definer set search_path = '' as $$ select prive.acces_conversations() or prive.est_admin() $$;
-- Toutes les règles d'un même espace de fichiers sont évaluées à chaque dépôt, y compris celui d'un candidat : elle doit donc être appelable par tous
create or replace function prive.peut_changer_photos() returns boolean language sql stable security definer set search_path = '' as $$ select prive.est_admin() $$;
drop policy if exists caserne_photos_lire on storage.objects; create policy caserne_photos_lire on storage.objects for select to authenticated using (bucket_id = 'photos' and (select prive.peut_voir_photos()));
drop policy if exists caserne_photos_deposer on storage.objects; create policy caserne_photos_deposer on storage.objects for insert to authenticated with check (bucket_id = 'photos' and name ~ '^[a-z][a-z0-9-]{1,40}/[0-9a-f-]{36}$' and (select prive.peut_changer_photos()));
drop policy if exists caserne_photos_effacer on storage.objects; create policy caserne_photos_effacer on storage.objects for delete to authenticated using (bucket_id = 'photos' and (select prive.peut_changer_photos()));
-- La source n'est montrée qu'à l'administrateur. Le crédit accompagne toujours la photo
create or replace function public.lister_photos() returns table (code text, petite text, grande text, credit text, source text, ajoute_le timestamptz) language plpgsql stable security definer set search_path = '' as $$
begin perform prive.exiger(prive.peut_voir_photos()); return query select p.code, p.petite, p.grande, p.credit, case when prive.est_admin() then p.source end, p.ajoute_le from prive.photos p order by p.code; end $$;
-- Fichiers qui ne servent plus. Une heure de marge : un autre administrateur est peut-être en train d'envoyer une photo
create or replace function prive.photos_inutiles(p_anciennes text[]) returns setof text language sql stable security definer set search_path = '' as $$
  select o.name from storage.objects o where o.bucket_id = 'photos' and (o.name = any (p_anciennes) or o.created_at < now() - interval '1 hour') and not exists (select 1 from prive.photos p where o.name in (p.petite, p.grande)) limit 100 $$;
create or replace function public.definir_photo(p_code text, p_petite text, p_grande text, p_credit text, p_source text, p_droits boolean) returns setof text language plpgsql security definer set search_path = '' as $$
declare a text[]; begin perform prive.exiger(prive.est_admin());
  if not exists (select 1 from public.salons s where s.code = p_code) then raise exception 'Salon inconnu'; end if;
  if p_droits is not true then raise exception 'Confirmez l''accord de l''auteur et l''absence de personne reconnaissable'; end if;
  if length(trim(coalesce(p_credit, ''))) not between 3 and 120 then raise exception 'Indiquez le crédit : entre 3 et 120 caractères'; end if;
  if length(trim(coalesce(p_source, ''))) not between 5 and 300 then raise exception 'Indiquez la source et l''accord obtenu : entre 5 et 300 caractères'; end if;
  if p_petite is null or p_grande is null or p_petite = p_grande or (select count(*) from storage.objects o where o.bucket_id = 'photos' and o.name in (p_petite, p_grande) and o.name like p_code || '/%') <> 2 then raise exception 'La photo n''a pas été reçue en entier : recommencez'; end if;
  select array[p.petite, p.grande] into a from prive.photos p where p.code = p_code;
  insert into prive.photos (code, petite, grande, credit, source, ajoute_par) values (p_code, p_petite, p_grande, trim(p_credit), trim(p_source), auth.uid())
    on conflict (code) do update set petite = excluded.petite, grande = excluded.grande, credit = excluded.credit, source = excluded.source, ajoute_par = excluded.ajoute_par, ajoute_le = now();
  perform prive.noter('administration', 'photo de salon changée', null, p_code); perform prive.diffuser('{}'::jsonb, 'photos', 'caserne'); return query select * from prive.photos_inutiles(coalesce(a, '{}')); end $$;
-- Sans code : tous les salons reviennent à l'habillage par défaut
create or replace function public.retirer_photo(p_code text default null) returns setof text language plpgsql security definer set search_path = '' as $$
declare a text[]; begin perform prive.exiger(prive.est_admin());
  select array_agg(n) into a from prive.photos p cross join lateral unnest(array[p.petite, p.grande]) n where p_code is null or p.code = p_code;
  delete from prive.photos p where p_code is null or p.code = p_code; if not found then raise exception 'Ce salon a déjà son habillage par défaut'; end if;
  perform prive.noter('administration', 'habillage par défaut rétabli', null, coalesce(p_code, 'tous les salons')); perform prive.diffuser('{}'::jsonb, 'photos', 'caserne'); return query select * from prive.photos_inutiles(a); end $$;
revoke all on function prive.photos_inutiles(text[]) from public, anon, authenticated, service_role; revoke all on function prive.peut_voir_photos(), prive.peut_changer_photos() from public, anon, service_role; grant execute on function prive.peut_voir_photos(), prive.peut_changer_photos() to authenticated;
revoke all on function public.lister_photos(), public.definir_photo(text, text, text, text, text, boolean), public.retirer_photo(text) from public, anon, service_role;
grant execute on function public.lister_photos(), public.definir_photo(text, text, text, text, text, boolean), public.retirer_photo(text) to authenticated;
commit;
select 'Espace des photos privé' as controle, (not public)::text as resultat, 'true' as attendu from storage.buckets where id = 'photos'
union all select 'Règles d''accès aux photos', count(*)::text, '3' from pg_policies where policyname like 'caserne_photos%'
union all select 'Photos en place', count(*)::text, 'pour information' from prive.photos;
