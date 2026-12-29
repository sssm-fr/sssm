\timing off
create table if not exists public.mesures(etape text, n int, ms numeric, octets bigint);
alter table prive.reglages drop constraint reglages_capacite_check;
update prive.reglages set ouvert=true, capacite=20000 where id;
-- 10 000 comptes, insérés directement
alter table auth.users disable trigger user;
insert into auth.users (id,aud,role,email,email_confirmed_at) select gen_random_uuid(),'authenticated','authenticated','c'||g||'@charge.invalid',now() from generate_series(1,10000) g;
insert into prive.comptes (id,statut,verifie_le,methode) select id,'verifie',now(),'mail' from auth.users where email like '%@charge.invalid';
insert into public.profils (id,pseudo,metier) select id,'Membre '||substr(email,2,position('@' in email)-2),(array['medecin','infirmier','autre'])[1+(random()*2)::int] from auth.users where email like '%@charge.invalid';
insert into prive.acceptations (compte,version) select id, prive.charte_en_vigueur() from auth.users where email like '%@charge.invalid';
alter table public.messages disable trigger user;
insert into public.messages (salon_id,auteur_id,texte,cree_le) select s.id,p.id,repeat('mot ',20),now()-random()*interval '7 days' from (select id,row_number() over () n from public.profils order by random() limit 10000) p join (select id,row_number() over (order by ordre) n from public.salons where etat='ouvert') s on s.n=1+p.n%5, generate_series(1,4);
alter table public.messages enable trigger user;
insert into prive.activite select d::date,p.id from (select id from public.profils order by random() limit 1000) p, generate_series(prive.jour()-60,prive.jour(),'1 day') d on conflict do nothing;
analyze;
create or replace function public.mesure(p_etape text,p_n int,p_q text) returns void language plpgsql as $$ declare t timestamptz; o bigint; m numeric; x numeric:=0; begin for i in 1..5 loop t:=clock_timestamp(); execute 'select coalesce(length(json_agg(x)::text),0) from ('||p_q||') x' into o; x:=x+extract(epoch from clock_timestamp()-t)*1000; end loop; insert into public.mesures values (p_etape,p_n,round(x/5,1),o); end $$;
grant all on public.mesures to authenticated; grant execute on function public.mesure to authenticated;
create or replace function public.essai_n(n int) returns void language plpgsql as $$ declare u uuid; sal uuid:=(select id from public.salons where code='cafe'); begin
 delete from prive.presences where true; insert into prive.presences (user_id,salon_id) select id,(select id from public.salons where etat='ouvert' order by random()+0*length(p.id::text) limit 1) from (select id from public.profils order by random() limit n) p; analyze prive.presences;
 select user_id into u from prive.presences limit 1; perform set_config('request.jwt.claims',json_build_object('sub',u,'role','authenticated','aal','aal1')::text,true); execute 'set local role authenticated';
 perform public.mesure('présents (liste des identifiants)',n,'select * from public.presents()');
 perform public.mesure('profils : avant, tout l''annuaire',n,'select id,pseudo,metier,presence,departement from public.profils');
 perform public.mesure('profils : maintenant, 100 utiles',n,'select id,pseudo,metier,presence,departement from public.profils where id in (select id from public.presents() limit 100)');
 perform public.mesure('50 derniers messages d''un salon',n,format('select id,salon_id,auteur_id,texte,reponse_a,cree_le from public.messages where salon_id=%L order by id desc limit 50',sal));
 perform public.mesure('nouveaux messages (relève de 20 s)',n,format('select id from public.messages where salon_id=%L and id>(select max(id)-1 from public.messages) order by id limit 100',sal));
 perform public.mesure('signe de vie (45 s)',n,format('select public.battre(%L)',sal));
 perform public.mesure('mon compte (60 s)',n,'select public.mon_compte()');
 execute 'reset role'; end $$;
select public.essai_n(50); select public.essai_n(100); select public.essai_n(300); select public.essai_n(500);
select essai_t from (select 1) z(essai_t);
do $$ declare t timestamptz:=clock_timestamp(); begin perform prive.purger(); insert into public.mesures values('entretien (10 min)',10000,round(extract(epoch from clock_timestamp()-t)*1000,1),0); t:=clock_timestamp(); perform prive.chaque_minute(); insert into public.mesures values('tâche de la minute',10000,round(extract(epoch from clock_timestamp()-t)*1000,1),0); end $$;
select etape,n,ms||' ms',octets from public.mesures order by etape,n;
select 'base, Mo', round(pg_database_size(current_database())/1048576.0); select 'messages, Mo pour '||count(*), round(pg_total_relation_size('public.messages')/1048576.0,1) from public.messages;
