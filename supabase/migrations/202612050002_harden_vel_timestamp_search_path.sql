-- Harden the shared timestamp trigger against mutable search_path resolution.
create or replace function public.vel_set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = pg_catalog.now();
  return new;
end;
$$;
