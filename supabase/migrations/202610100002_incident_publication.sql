-- SafeAlert / bloque 4. Aplicar una vez después del bloque 3.
begin;

alter table public.incidents add column client_request_id uuid not null default gen_random_uuid();
alter table public.incidents add constraint incidents_user_request_key unique (user_id, client_request_id);
grant insert (client_request_id) on public.incidents to authenticated;
comment on column public.incidents.image_url is
  'Ruta relativa de un JPEG en el bucket privado incident-images. No guardar URLs firmadas que caducan.';

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('incident-images', 'incident-images', false, 5242880, array['image/jpeg']);

create policy safealert_image_insert_own on storage.objects for insert to authenticated
with check (
  bucket_id = 'incident-images'
  and name ~ ('^' || (select auth.uid())::text || '/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.jpg$')
);

create policy safealert_image_read on storage.objects for select to authenticated
using (
  bucket_id = 'incident-images' and (
    (storage.foldername(name))[1] = (select auth.uid())::text
    or exists (select 1 from public.incidents i where i.image_url = name)
  )
);

create policy safealert_image_delete_unpublished on storage.objects for delete to authenticated
using (
  bucket_id = 'incident-images'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and not exists (select 1 from public.incidents i where i.image_url = name)
);
-- Sin policy UPDATE: no sobrescribir imágenes ya cargadas.

create function safealert_private.guard_incident_image()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' then
    if new.client_request_id is distinct from old.client_request_id
       or new.image_url is distinct from old.image_url then
      raise exception 'La foto y el identificador de publicacion no se pueden reemplazar.' using errcode='42501';
    end if;
    return new;
  end if;
  if new.image_url is not null then
    if auth.uid() is not null and new.user_id is distinct from auth.uid() then
      raise exception 'La imagen debe pertenecer a la sesion actual.' using errcode='42501';
    end if;
    if new.image_url <> new.user_id::text || '/' || new.client_request_id::text || '.jpg' then
      raise exception 'La imagen debe pertenecer al autor y a esta publicacion.' using errcode='42501';
    end if;
    -- Privilegio limitado al trigger privado: FOR SHARE no requiere conceder
    -- UPDATE de archivos al cliente. No modifica storage.objects.
    perform 1 from storage.objects where bucket_id='incident-images' and name=new.image_url for share;
    if not found then
      raise exception 'No se encontro la imagen cargada.' using errcode='23503';
    end if;
  end if;
  return new;
end;
$$;
revoke all on function safealert_private.guard_incident_image() from public, anon, authenticated;
create trigger safealert_incident_image before insert or update on public.incidents
for each row execute function safealert_private.guard_incident_image();

create function public.publish_incident(
  p_owner_id uuid, p_request_id uuid, p_category_id smallint, p_description text,
  p_latitude numeric, p_longitude numeric, p_image_path text default null
) returns uuid language plpgsql security invoker set search_path = '' as $$
declare incident_id uuid;
begin
  if auth.uid() is null or p_owner_id is distinct from auth.uid() then
    raise exception 'Inicia sesion para publicar.' using errcode='42501';
  end if;
  if p_request_id is null then
    raise exception 'Falta el identificador de publicacion.' using errcode='22023';
  end if;
  -- Serializa reintentos concurrentes de este usuario y solicitud.
  perform pg_advisory_xact_lock(hashtextextended(auth.uid()::text || p_request_id::text, 0));
  select id into incident_id from public.incidents
    where user_id=auth.uid() and client_request_id=p_request_id;
  if found then return incident_id; end if;
  insert into public.incidents (user_id, client_request_id, category_id, description, latitude, longitude, image_url)
  values (auth.uid(), p_request_id, p_category_id, btrim(p_description), round(p_latitude,3), round(p_longitude,3), p_image_path)
  returning id into incident_id;
  return incident_id;
end;
$$;
revoke all on function public.publish_incident(uuid,uuid,smallint,text,numeric,numeric,text) from public, anon;
grant execute on function public.publish_incident(uuid,uuid,smallint,text,numeric,numeric,text) to authenticated;
notify pgrst, 'reload schema';
commit;
