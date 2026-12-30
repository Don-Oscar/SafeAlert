-- Solo lectura. Sin descripciones, fotos ni datos privados de usuarios.
select 'bucket privado' as comprobacion, (not public)::text as resultado
from storage.buckets where id='incident-images'
union all select 'limite bytes',file_size_limit::text from storage.buckets where id='incident-images'
union all select 'tipos de imagen',array_to_string(allowed_mime_types,',') from storage.buckets where id='incident-images'
union all select 'politicas Storage',count(*)::text from pg_policies
  where schemaname='storage' and tablename='objects' and policyname like 'safealert_image_%'
union all select 'funcion publicar',count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public' and p.proname='publish_incident'
union all select 'incidentes registrados',count(*)::text from public.incidents
union all select 'fotos almacenadas',count(*)::text from storage.objects where bucket_id='incident-images'
union all select 'usuarios sinteticos',count(*)::text from auth.users where id::text like 'b4000000-%';
