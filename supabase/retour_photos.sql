-- La Caserne : retour en arrière du correctif n° 8. Retirez d'abord les photos depuis Administration > Photographies : cela efface les fichiers.
-- Les salons reprennent leur habillage par défaut. L'espace de fichiers « photos », privé, reste en place, vide et sans coût.
begin;
drop policy if exists caserne_photos_lire on storage.objects; drop policy if exists caserne_photos_deposer on storage.objects; drop policy if exists caserne_photos_effacer on storage.objects;
drop function if exists public.lister_photos(); drop function if exists public.definir_photo(text, text, text, text, text, boolean); drop function if exists public.retirer_photo(text);
drop function if exists prive.photos_inutiles(text[]); drop function if exists prive.peut_voir_photos(); drop function if exists prive.peut_changer_photos(); drop table if exists prive.photos;
commit;
select 'Photographies retirées' as controle, (to_regclass('prive.photos') is null)::text as resultat, 'true' as attendu;
