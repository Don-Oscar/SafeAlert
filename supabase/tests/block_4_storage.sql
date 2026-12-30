-- Pruebas con metadatos sintéticos de Storage, sin subir archivos reales.
begin;
-- Emula el contexto de borrado de la API solo en esta transacción de pruebas.
-- No existen bytes reales y todos los nombres probados tienen UUID sintético.
set local storage.allow_delete_query = 'true';
create extension if not exists pgtap with schema extensions;
set local search_path=public,extensions;
grant usage on schema extensions to anon,authenticated;
select no_plan();
create temporary table safealert_test_results(result text) on commit drop;
grant select,insert on safealert_test_results to anon,authenticated;
insert into auth.users(id,email) values
('b4000000-0000-4000-8000-000000000001','a-b4@example.invalid'),
('b4000000-0000-4000-8000-000000000002','b-b4@example.invalid');
insert into safealert_test_results select ok((select not public and file_size_limit=5242880
  and allowed_mime_types=array['image/jpeg'] from storage.buckets where id='incident-images'),
  'Bucket privado, JPEG y limite de 5 MiB');
select set_config('request.jwt.claim.sub','b4000000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"b4000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
set local role authenticated;
insert into safealert_test_results select lives_ok(
  $$insert into storage.objects(bucket_id,name) values('incident-images',
  'b4000000-0000-4000-8000-000000000001/40000000-0000-4000-8000-000000000001.jpg')$$,
  'Usuario carga una foto en su carpeta');
insert into safealert_test_results select throws_ok(
  $$insert into storage.objects(bucket_id,name) values('incident-images',
  'b4000000-0000-4000-8000-000000000002/40000000-0000-4000-8000-000000000001.jpg')$$,
  '42501',null,'No puede cargar en carpeta ajena');
insert into safealert_test_results select throws_ok(
  $$insert into storage.objects(bucket_id,name) values('incident-images',
  'b4000000-0000-4000-8000-000000000001/no-es-uuid.jpg')$$,
  '42501',null,'La ruta exige UUID');
insert into safealert_test_results select lives_ok(
  $$select public.publish_incident('b4000000-0000-4000-8000-000000000001','40000000-0000-4000-8000-000000000001',
  2::smallint,'Prueba B4 foto',-12.046374,-77.042793,
  'b4000000-0000-4000-8000-000000000001/40000000-0000-4000-8000-000000000001.jpg')$$,
  'Publica incidente con foto existente');
insert into safealert_test_results select is((select count(*) from public.incidents where description='Prueba B4 foto'),
  1::bigint,'Se guardo un incidente con foto');
insert into safealert_test_results select lives_ok(
  $$select public.publish_incident('b4000000-0000-4000-8000-000000000001','40000000-0000-4000-8000-000000000001',
  2::smallint,'Reintento cambiado',-12,-77,null)$$, 'Reintento idempotente devuelve el original');
insert into safealert_test_results select is((select count(*) from public.incidents where user_id=auth.uid()),
  1::bigint,'El reintento no duplica registros');
insert into safealert_test_results select ok((select latitude=-12.046 and longitude=-77.043 and status='ACTIVA'
  from public.incidents where description='Prueba B4 foto'),'Ubicacion aproximada y estado inicial');
insert into safealert_test_results select results_eq(
  $$with d as(delete from storage.objects where bucket_id='incident-images' and name=
  'b4000000-0000-4000-8000-000000000001/40000000-0000-4000-8000-000000000001.jpg' returning id) select count(*) from d$$,
  array[0::bigint],'No elimina foto vinculada a incidente');
insert into safealert_test_results select results_eq(
  $$with d as(update storage.objects set name='alterado.jpg' where bucket_id='incident-images' returning id) select count(*) from d$$,
  array[0::bigint],'No sobrescribe ni renombra fotos');
insert into safealert_test_results select throws_ok(
  $$update public.incidents set image_url=null where description='Prueba B4 foto'$$,
  '42501',null,'No desvincula foto publicada');
insert into safealert_test_results select throws_ok(
  $$select public.publish_incident('b4000000-0000-4000-8000-000000000002','40000000-0000-4000-8000-000000000003',
  2::smallint,'Otra cuenta',-12,-77,null)$$, '42501',null,'No publica al cambiar de cuenta');
insert into safealert_test_results select throws_ok(
  $$select public.publish_incident('b4000000-0000-4000-8000-000000000001','40000000-0000-4000-8000-000000000003',
  2::smallint,'Sin archivo',-12,-77,
  'b4000000-0000-4000-8000-000000000001/40000000-0000-4000-8000-000000000003.jpg')$$,
  '23503',null,'No publica una foto inexistente');
insert into safealert_test_results select lives_ok(
  $$select public.publish_incident('b4000000-0000-4000-8000-000000000001','40000000-0000-4000-8000-000000000004',
  9::smallint,'Prueba B4 sin foto',-12,-77,null)$$, 'Puede publicar sin foto');
insert into storage.objects(bucket_id,name) values('incident-images',
  'b4000000-0000-4000-8000-000000000001/40000000-0000-4000-8000-000000000005.jpg');
reset role;
select set_config('request.jwt.claim.sub','b4000000-0000-4000-8000-000000000002',true);
select set_config('request.jwt.claims','{"sub":"b4000000-0000-4000-8000-000000000002","role":"authenticated"}',true);
set local role authenticated;
insert into safealert_test_results select is((select count(*) from storage.objects where bucket_id='incident-images'
  and name like 'b4000000-%'),1::bigint,'Otro usuario solo ve la foto publicada, no la temporal');
insert into safealert_test_results select throws_ok(
  $$insert into public.incidents(category_id,description,latitude,longitude,image_url,client_request_id) values
  (1,'Foto ajena',-12,-77,'b4000000-0000-4000-8000-000000000001/40000000-0000-4000-8000-000000000005.jpg',
  '40000000-0000-4000-8000-000000000005')$$,'42501',null,'Insert directo tampoco permite foto ajena');
reset role;
set local role anon;
insert into safealert_test_results select is((select count(*) from storage.objects where bucket_id='incident-images'),
  0::bigint,'Anon no lee fotos');
insert into safealert_test_results select throws_ok(
  $$select public.publish_incident('b4000000-0000-4000-8000-000000000001','40000000-0000-4000-8000-000000000006',
  1::smallint,'Anon',-12,-77,null)$$,'42501',null,'Anon no ejecuta publicacion');
reset role;
insert into safealert_test_results select * from finish();
do $$ declare errors text; begin
  select string_agg(result,E'\n') into errors from safealert_test_results where result like 'not ok%' or result like '# Looks like%';
  if errors is not null then raise exception 'Pruebas fallidas: %',errors; end if;
end $$;
select count(*) filter(where result like 'ok %') as aprobadas,
  count(*) filter(where result like 'not ok%') as fallidas from safealert_test_results;
rollback;
