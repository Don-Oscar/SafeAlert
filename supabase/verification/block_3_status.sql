-- Solo lectura. No muestra nombres, correos ni UUID de usuarios reales.
select 'tablas con RLS' as comprobacion,
  count(*)::text as resultado
from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relname in ('profiles','categories','incidents') and c.relrowsecurity
union all select 'politicas RLS', count(*)::text from pg_policies
  where schemaname='public' and tablename in ('profiles','categories','incidents')
union all select 'categorias', count(*)::text from public.categories
union all select 'usuarios Auth sin perfil', count(*)::text from auth.users u
  left join public.profiles p on p.id=u.id where p.id is null
union all select 'perfiles', count(*)::text from public.profiles
union all select 'incidentes', count(*)::text from public.incidents
union all select 'operadores reales', count(*)::text from public.profiles where role='OPERADOR'
union all select 'usuarios sinteticos de prueba', count(*)::text from auth.users
  where id::text like 'b3000000-%';
