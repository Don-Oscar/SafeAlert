-- Ejecutar completo como postgres en SQL Editor o psql, después de la migración.
-- Usuarios e incidentes son sintéticos. ROLLBACK elimina TODOS los datos de prueba.
-- No envía correos, no cambia roles reales y no instala pgTAP permanentemente.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
grant usage on schema extensions to anon, authenticated;
select no_plan();
create temporary table safealert_test_results (result text) on commit drop;
grant select, insert on safealert_test_results to anon, authenticated;

insert into auth.users (id, email, raw_user_meta_data) values
  ('b3000000-0000-4000-8000-000000000001', 'safealert-a@example.invalid',
   '{"full_name":"Usuario A","role":"OPERADOR","avatar_url":"https://example.invalid/a.png"}'),
  ('b3000000-0000-4000-8000-000000000002', 'safealert-b@example.invalid',
   '{"name":"Usuario B"}'),
  ('b3000000-0000-4000-8000-000000000003', 'safealert-op@example.invalid',
   '{"name":"Operador de prueba"}');
update public.profiles set role = 'OPERADOR'
  where id = 'b3000000-0000-4000-8000-000000000003';

insert into safealert_test_results select is(
  (select count(*) from public.categories), 9::bigint, 'Hay exactamente nueve categorias');
insert into safealert_test_results select results_eq(
  'select name from public.categories order by id',
  array['Emergencia médica','Incendio','Accidente de tránsito','Riesgo eléctrico',
    'Fuga de agua','Riesgo en vía pública o infraestructura','Persona en situación de riesgo',
    'Situación de seguridad','Otro'], 'Categorias y orden correctos');
insert into safealert_test_results select is(
  (select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace
   where n.nspname='public' and c.relname in ('profiles','categories','incidents')
   and c.relrowsecurity), 3::bigint, 'RLS activo en las tres tablas');
insert into safealert_test_results select is(
  (select role from public.profiles where id='b3000000-0000-4000-8000-000000000001'),
  'USUARIO', 'Los metadatos no conceden el rol OPERADOR');
insert into safealert_test_results select is(
  (select count(*) from public.profiles where id::text like 'b3000000-%'),
  3::bigint, 'El trigger crea perfiles de nuevos usuarios');
insert into safealert_test_results select is(
  (select count(*) from auth.users u left join public.profiles p on p.id=u.id where p.id is null),
  0::bigint, 'Todos los usuarios anteriores tienen perfil');
insert into safealert_test_results select ok(
  not exists (select 1 from information_schema.columns where table_schema='public'
    and table_name='profiles' and column_name='email'), 'Profiles no expone correo');
insert into safealert_test_results select throws_ok(
  $$insert into public.incidents(user_id,category_id,description,latitude,longitude)
    values ('b3000000-0000-4000-8000-000000000099',1,'Prueba FK',-12,-77)$$,
  '23503', null, 'No acepta un autor inexistente');

-- Visitante: sin lectura, escritura, ni acceso a funciones internas.
set local role anon;
insert into safealert_test_results select throws_ok(
  'select * from public.profiles', '42501', null, 'Anon no lee perfiles');
insert into safealert_test_results select throws_ok(
  'select * from public.categories', '42501', null, 'Anon no lee categorias');
insert into safealert_test_results select throws_ok(
  'select * from public.incidents', '42501', null, 'Anon no lee incidentes');
insert into safealert_test_results select throws_ok(
  $$insert into public.incidents(category_id,description,latitude,longitude) values(1,'Anon',-12,-77)$$,
  '42501', null, 'Anon no crea incidentes');
insert into safealert_test_results select throws_ok(
  $$update public.incidents set status='RESUELTA'$$, '42501', null, 'Anon no actualiza incidentes');
insert into safealert_test_results select throws_ok(
  'delete from public.incidents', '42501', null, 'Anon no elimina incidentes');
reset role;

-- Usuario A.
select set_config('request.jwt.claim.sub','b3000000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"b3000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
set local role authenticated;
insert into safealert_test_results select is(
  (select count(*) from public.profiles), 1::bigint, 'Usuario A solo ve su perfil');
insert into safealert_test_results select is(
  (select full_name from public.profiles), 'Usuario A', 'El perfil visible es el propio');
insert into safealert_test_results select is(
  (select count(*) from public.categories), 9::bigint, 'Usuario lee el catalogo completo');
insert into safealert_test_results select throws_ok(
  $$update public.profiles set role='OPERADOR' where id=auth.uid()$$,
  '42501', null, 'Usuario no puede elevar su rol');
insert into safealert_test_results select throws_ok(
  $$insert into public.profiles(id,role) values(auth.uid(),'OPERADOR')$$,
  '42501', null, 'Usuario no puede insertar un perfil con rol');
insert into safealert_test_results select throws_ok(
  $$insert into public.categories(id,name) values(10,'No permitida')$$,
  '42501', null, 'Usuario no crea categorias');
insert into safealert_test_results select throws_ok(
  $$update public.categories set name='Alterada' where id=1$$,
  '42501', null, 'Usuario no modifica categorias');
insert into safealert_test_results select throws_ok(
  'select safealert_private.sync_auth_profile()',
  '42501', null, 'Las funciones internas no son invocables por el cliente');
insert into safealert_test_results select lives_ok(
  $$insert into public.incidents(category_id,description,latitude,longitude)
    values(1,'Prueba bloque 3 A',-12.046374,-77.042793)$$,
  'Usuario crea un incidente propio sin elegir id, estado ni fechas');
insert into safealert_test_results select is(
  (select count(*) from public.incidents where user_id=auth.uid() and description='Prueba bloque 3 A'),
  1::bigint, 'El incidente creado pertenece al usuario actual');
insert into safealert_test_results select ok(
  (select status='ACTIVA' and resolved_at is null and created_at is not null
   from public.incidents where description='Prueba bloque 3 A'), 'Estado y fechas iniciales correctos');
insert into safealert_test_results select ok(
  (select latitude=-12.046 and longitude=-77.043 from public.incidents
   where description='Prueba bloque 3 A'), 'El servidor redondea la ubicacion a tres decimales');
insert into safealert_test_results select throws_ok(
  $$insert into public.incidents(user_id,category_id,description,latitude,longitude)
    values('b3000000-0000-4000-8000-000000000002',1,'Suplantacion',-12,-77)$$,
  '42501', null, 'Usuario no crea incidentes a nombre de otra persona');
insert into safealert_test_results select throws_ok(
  $$insert into public.incidents(category_id,description,latitude,longitude,status)
    values(1,'Resuelto al crear',-12,-77,'RESUELTA')$$,
  '42501', null, 'Usuario no elige un estado inicial resuelto');
insert into safealert_test_results select throws_ok(
  $$insert into public.incidents(category_id,description,latitude,longitude)
    values(99,'Categoria inexistente',-12,-77)$$, '23503', null, 'Categoria debe existir');
insert into safealert_test_results select throws_ok(
  $$insert into public.incidents(category_id,description,latitude,longitude)
    values(1,'   ',-12,-77)$$, '23514', null, 'Descripcion vacia rechazada');
insert into safealert_test_results select throws_ok(
  $$insert into public.incidents(category_id,description,latitude,longitude)
    values(1,'Ubicacion invalida',91,-77)$$, '23514', null, 'Coordenadas fuera de rango rechazadas');
insert into safealert_test_results select lives_ok(
  $$update public.incidents set description='Prueba bloque 3 A corregida'
    where user_id=auth.uid() and description='Prueba bloque 3 A'$$, 'Autor corrige su reporte activo');
insert into safealert_test_results select is(
  (select count(*) from public.incidents where description='Prueba bloque 3 A corregida'),
  1::bigint, 'La correccion realmente se guardo');
insert into safealert_test_results select throws_ok(
  $$update public.incidents set status='RESUELTA' where user_id=auth.uid()$$,
  '42501', null, 'Usuario no resuelve su propio incidente');
insert into safealert_test_results select throws_ok(
  $$update public.incidents set user_id='b3000000-0000-4000-8000-000000000002'
    where user_id=auth.uid()$$, '42501', null, 'Usuario no cambia autoria');
insert into safealert_test_results select throws_ok(
  $$update public.incidents set created_at='2000-01-01' where user_id=auth.uid()$$,
  '42501', null, 'Usuario no falsifica fecha de creacion');
insert into safealert_test_results select throws_ok(
  $$update public.incidents set resolved_at=now() where user_id=auth.uid()$$,
  '42501', null, 'Usuario no falsifica fecha de resolucion');
insert into safealert_test_results select throws_ok(
  'delete from public.incidents where user_id=auth.uid()', '42501', null, 'Usuario no elimina reportes');
reset role;

-- Usuario B: lectura compartida, sin edicion del reporte ajeno.
select set_config('request.jwt.claim.sub','b3000000-0000-4000-8000-000000000002',true);
select set_config('request.jwt.claims','{"sub":"b3000000-0000-4000-8000-000000000002","role":"authenticated"}',true);
set local role authenticated;
insert into safealert_test_results select is(
  (select count(*) from public.incidents where description='Prueba bloque 3 A corregida'),
  1::bigint, 'Otro usuario puede leer el incidente publico');
insert into safealert_test_results select results_eq(
  $$with changed as (update public.incidents set description='Cambio ajeno'
    where description='Prueba bloque 3 A corregida' returning id) select count(*) from changed$$,
  array[0::bigint], 'RLS impide editar el incidente de otro usuario');
insert into safealert_test_results select results_eq(
  $$with changed as (update public.incidents set status='RESUELTA'
    where description='Prueba bloque 3 A corregida' returning id) select count(*) from changed$$,
  array[0::bigint], 'RLS impide resolver el incidente de otro usuario');
insert into safealert_test_results select is(
  (select count(*) from public.profiles where id='b3000000-0000-4000-8000-000000000001'),
  0::bigint, 'Usuario B no accede al perfil de A');
reset role;

-- Operador: solo estado en incidentes ajenos, sin administrar personas.
select set_config('request.jwt.claim.sub','b3000000-0000-4000-8000-000000000003',true);
select set_config('request.jwt.claims','{"sub":"b3000000-0000-4000-8000-000000000003","role":"authenticated"}',true);
set local role authenticated;
insert into safealert_test_results select is(
  (select count(*) from public.incidents where description='Prueba bloque 3 A corregida'),
  1::bigint, 'Operador ve incidentes de otras personas');
insert into safealert_test_results select throws_ok(
  $$update public.incidents set description='Cambio por operador'
    where description='Prueba bloque 3 A corregida'$$,
  '42501', null, 'Operador no altera contenido ajeno');
insert into safealert_test_results select throws_ok(
  $$update public.profiles set role='OPERADOR'
    where id='b3000000-0000-4000-8000-000000000002'$$,
  '42501', null, 'Operador no concede roles');
insert into safealert_test_results select throws_ok(
  $$update public.incidents set status='EN_ATENCION'
    where description='Prueba bloque 3 A corregida'$$,
  '23514', null, 'No existe un tercer estado');
insert into safealert_test_results select lives_ok(
  $$update public.incidents set status='RESUELTA'
    where description='Prueba bloque 3 A corregida'$$, 'Operador puede resolver');
insert into safealert_test_results select ok(
  (select status='RESUELTA' and resolved_at is not null and resolved_at>=created_at
   from public.incidents where description='Prueba bloque 3 A corregida'),
  'Resolucion guarda estado y fecha del servidor');
insert into safealert_test_results select throws_ok(
  $$update public.incidents set status='ACTIVA'
    where description='Prueba bloque 3 A corregida'$$, '23514', null, 'No se reabren incidentes resueltos');
insert into safealert_test_results select is(
  (select count(*) from public.profiles), 1::bigint, 'Operador tampoco lee perfiles ajenos');
insert into safealert_test_results select lives_ok(
  $$insert into public.incidents(category_id,description,latitude,longitude)
    values(9,'Prueba propia de operador',-12,-77)$$, 'Operador conserva la funcion de reportar');
insert into safealert_test_results select throws_ok(
  'delete from public.incidents', '42501', null, 'Operador no elimina incidentes');
reset role;

-- Un refresh de metadatos no debe borrar ni otorgar roles.
update auth.users set raw_user_meta_data='{"name":"Operador actualizado","role":"USUARIO"}'
  where id='b3000000-0000-4000-8000-000000000003';
update auth.users set raw_user_meta_data='{"full_name":"Usuario actualizado","role":"OPERADOR"}'
  where id='b3000000-0000-4000-8000-000000000001';
insert into safealert_test_results select is(
  (select role from public.profiles where id='b3000000-0000-4000-8000-000000000003'),
  'OPERADOR', 'Sincronizar Google conserva el rol administrado');
insert into safealert_test_results select is(
  (select role from public.profiles where id='b3000000-0000-4000-8000-000000000001'),
  'USUARIO', 'Actualizar metadatos tampoco eleva privilegios');
insert into safealert_test_results select is(
  (select full_name from public.profiles where id='b3000000-0000-4000-8000-000000000001'),
  'Usuario actualizado', 'Sincroniza el nombre actualizado de Auth');
insert into safealert_test_results select throws_ok(
  $$delete from auth.users where id='b3000000-0000-4000-8000-000000000001'$$,
  '23503', null, 'Eliminar una cuenta no borra en cascada sus reportes');

select set_config('request.jwt.claim.sub','b3000000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"b3000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
set local role authenticated;
insert into safealert_test_results select results_eq(
  $$with changed as (update public.incidents set description='Cambio tras resolucion'
    where description='Prueba bloque 3 A corregida' returning id) select count(*) from changed$$,
  array[0::bigint], 'Autor no edita un reporte ya resuelto');
reset role;

insert into safealert_test_results select * from finish();
do $$
declare failures text;
begin
  select string_agg(result, E'\n') into failures from safealert_test_results
    where result like 'not ok%' or result like '# Looks like%';
  if failures is not null then
    raise exception 'FALLO EN PRUEBAS RLS:%', E'\n' || failures;
  end if;
end;
$$;
select count(*) filter (where result like 'ok %') as pruebas_aprobadas,
       count(*) filter (where result like 'not ok%') as pruebas_fallidas,
       'Datos sinteticos y cambios de prueba revertidos por ROLLBACK' as limpieza
from safealert_test_results;
rollback;
