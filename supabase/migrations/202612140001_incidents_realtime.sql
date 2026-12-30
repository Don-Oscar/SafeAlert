do $$
begin
  if not exists (select 1 from pg_publication where pubname='supabase_realtime' and pubinsert and pubupdate) then
    raise exception 'Revisar la publicación supabase_realtime';
  end if;
  if not exists (select 1 from pg_class where oid='public.incidents'::regclass and relrowsecurity) then
    raise exception 'Se requiere RLS en incidents';
  end if;
  if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='incidents') then
    alter publication supabase_realtime add table public.incidents;
  end if;
end $$;

select p.pubinsert, p.pubupdate, t.tablename, c.relrowsecurity
from pg_publication p join pg_publication_tables t using (pubname)
join pg_class c on c.oid='public.incidents'::regclass
where p.pubname='supabase_realtime' and t.schemaname='public' and t.tablename='incidents';
