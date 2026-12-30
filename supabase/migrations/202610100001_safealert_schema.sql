-- SafeAlert / bloque 3. Ejecutar una sola vez en el proyecto correcto.
-- Todo se confirma junto: tablas, semillas, permisos, RLS y perfiles existentes.
begin;

create schema safealert_private;
revoke all on schema safealert_private from public, anon, authenticated;

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  avatar_url text,
  role text not null default 'USUARIO'
    constraint profiles_role_check check (role in ('USUARIO', 'OPERADOR')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.categories (
  id smallint primary key,
  name text not null unique
);

create table public.incidents (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid()
    references public.profiles(id) on delete restrict,
  category_id smallint not null
    references public.categories(id) on delete restrict,
  description text not null
    constraint incidents_description_check
    check (char_length(btrim(description)) between 1 and 4000),
  ai_summary text,
  image_url text,
  ai_image_analysis text,
  visible_elements text[] not null default '{}',
  latitude numeric(6,3) not null
    constraint incidents_latitude_check check (latitude between -90 and 90),
  longitude numeric(6,3) not null
    constraint incidents_longitude_check check (longitude between -180 and 180),
  approximate_address text,
  status text not null default 'ACTIVA'
    constraint incidents_status_check check (status in ('ACTIVA', 'RESUELTA')),
  created_at timestamptz not null default now(),
  resolved_at timestamptz,
  constraint incidents_resolution_check check (
    (status = 'ACTIVA' and resolved_at is null)
    or (status = 'RESUELTA' and resolved_at is not null
        and resolved_at >= created_at)
  )
);

create index incidents_user_created_idx on public.incidents (user_id, created_at desc);
create index incidents_category_created_idx on public.incidents (category_id, created_at desc);
create index incidents_status_created_idx on public.incidents (status, created_at desc);

comment on table public.profiles is
  'Perfil privado del usuario. No duplica el correo de auth.users. Rol administrado fuera del cliente.';
comment on table public.incidents is
  'Reportes públicos dentro de la aplicación: lectura solo con sesión iniciada.';
comment on column public.incidents.latitude is
  'Coordenada aproximada, redondeada por PostgreSQL a tres decimales. No guardar GPS preciso.';
comment on column public.incidents.longitude is
  'Coordenada aproximada, redondeada por PostgreSQL a tres decimales. No guardar GPS preciso.';
comment on column public.incidents.approximate_address is
  'Referencia de zona o vía; no solicitar dirección particular exacta.';

insert into public.categories (id, name) values
  (1, 'Emergencia médica'),
  (2, 'Incendio'),
  (3, 'Accidente de tránsito'),
  (4, 'Riesgo eléctrico'),
  (5, 'Fuga de agua'),
  (6, 'Riesgo en vía pública o infraestructura'),
  (7, 'Persona en situación de riesgo'),
  (8, 'Situación de seguridad'),
  (9, 'Otro');

-- Solo este trigger escribe los datos de Google en profiles.
-- Ignora cualquier role enviado en los metadatos editables del usuario.
create function safealert_private.sync_auth_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name, avatar_url)
  values (
    new.id,
    left(coalesce(new.raw_user_meta_data ->> 'full_name',
                  new.raw_user_meta_data ->> 'name'), 120),
    case when coalesce(new.raw_user_meta_data ->> 'avatar_url',
                       new.raw_user_meta_data ->> 'picture') like 'https://%'
      then left(coalesce(new.raw_user_meta_data ->> 'avatar_url',
                         new.raw_user_meta_data ->> 'picture'), 2048)
      else null end
  )
  on conflict (id) do update set
    full_name = excluded.full_name,
    avatar_url = excluded.avatar_url,
    updated_at = now();
  return new;
end;
$$;
revoke all on function safealert_private.sync_auth_profile() from public, anon, authenticated;

create trigger safealert_auth_profile_insert
after insert on auth.users
for each row execute function safealert_private.sync_auth_profile();

create trigger safealert_auth_profile_update
after update of raw_user_meta_data on auth.users
for each row execute function safealert_private.sync_auth_profile();

-- Incluye a quienes ya iniciaron sesión en el bloque 2. Todos nacen USUARIO.
insert into public.profiles (id, full_name, avatar_url)
select id,
  left(coalesce(raw_user_meta_data ->> 'full_name', raw_user_meta_data ->> 'name'), 120),
  case when coalesce(raw_user_meta_data ->> 'avatar_url', raw_user_meta_data ->> 'picture') like 'https://%'
    then left(coalesce(raw_user_meta_data ->> 'avatar_url', raw_user_meta_data ->> 'picture'), 2048)
    else null end
from auth.users;

-- RLS controla filas. Este trigger separa cambios de contenido y de estado.
-- Es SECURITY INVOKER: consulta el rol con los permisos del usuario actual.
create function safealert_private.guard_incident_update()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  content_changed boolean :=
    (to_jsonb(new) - 'status' - 'resolved_at')
    is distinct from (to_jsonb(old) - 'status' - 'resolved_at');
begin
  if new.id is distinct from old.id
     or new.user_id is distinct from old.user_id
     or new.created_at is distinct from old.created_at then
    raise exception 'No se puede cambiar la identidad, autoria o fecha de un incidente.'
      using errcode = '42501';
  end if;

  if current_user = 'authenticated' then
    if content_changed and (
      old.user_id is distinct from auth.uid()
      or old.status <> 'ACTIVA' or new.status <> 'ACTIVA'
    ) then
      raise exception 'Solo el autor puede corregir el contenido de un incidente activo.'
        using errcode = '42501';
    end if;

    if new.status is distinct from old.status and not exists (
      select 1 from public.profiles
      where id = auth.uid() and role = 'OPERADOR'
    ) then
      raise exception 'Solo un operador puede resolver incidentes.' using errcode = '42501';
    end if;
  end if;

  if new.status is distinct from old.status then
    if old.status <> 'ACTIVA' or new.status <> 'RESUELTA' then
      raise exception 'La unica transicion permitida es ACTIVA a RESUELTA.'
        using errcode = '23514';
    end if;
    new.resolved_at := statement_timestamp();
  else
    new.resolved_at := old.resolved_at;
  end if;
  return new;
end;
$$;
revoke all on function safealert_private.guard_incident_update() from public, anon, authenticated;

create trigger safealert_incident_update
before update on public.incidents
for each row execute function safealert_private.guard_incident_update();

alter table public.profiles enable row level security;
alter table public.categories enable row level security;
alter table public.incidents enable row level security;

-- Revocar también PUBLIC evita permisos heredados por todos los roles.
revoke all on table public.profiles, public.categories, public.incidents
  from public, anon, authenticated;
grant select on table public.profiles, public.categories, public.incidents to authenticated;

-- No hay INSERT/UPDATE de profiles ni escrituras de categories desde Flutter.
-- ID, fecha, estado inicial y fecha de resolución los controla el servidor.
grant insert (
  user_id, category_id, description, ai_summary, image_url, ai_image_analysis,
  visible_elements, latitude, longitude, approximate_address
) on public.incidents to authenticated;
grant update (
  category_id, description, ai_summary, image_url, ai_image_analysis,
  visible_elements, latitude, longitude, approximate_address, status
) on public.incidents to authenticated;

create policy profiles_read_own on public.profiles
  for select to authenticated using (id = (select auth.uid()));

create policy categories_read_authenticated on public.categories
  for select to authenticated using (true);

create policy incidents_read_authenticated on public.incidents
  for select to authenticated using (true);

create policy incidents_insert_own on public.incidents
  for insert to authenticated with check (
    user_id = (select auth.uid()) and status = 'ACTIVA' and resolved_at is null
  );

create policy incidents_update_own_active on public.incidents
  for update to authenticated
  using (user_id = (select auth.uid()) and status = 'ACTIVA')
  with check (user_id = (select auth.uid()) and status = 'ACTIVA');

create policy incidents_update_operator on public.incidents
  for update to authenticated
  using (exists (
    select 1 from public.profiles where id = (select auth.uid()) and role = 'OPERADOR'
  ))
  with check (exists (
    select 1 from public.profiles where id = (select auth.uid()) and role = 'OPERADOR'
  ));

-- Sin políticas DELETE; tampoco hay grants DELETE, TRUNCATE o REFERENCES al cliente.
-- Las funciones privadas no se exponen como RPC y nadie recibe OPERADOR automáticamente.
notify pgrst, 'reload schema';
commit;
