begin;

select plan(12);

select ok(
  (select c.relrowsecurity from pg_class c join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relname = 'vel_studio_shot_maps'),
  'shot maps have row-level security enabled'
);
select ok(
  (select c.relrowsecurity from pg_class c join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relname = 'vel_studio_analyses'),
  'analyses have row-level security enabled'
);
select ok(
  (select c.relrowsecurity from pg_class c join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relname = 'vel_studio_renders'),
  'renders have row-level security enabled'
);

select is(
  (select count(*)::int from pg_policies
   where schemaname = 'public'
     and tablename in ('vel_studio_shot_maps','vel_studio_analyses','vel_studio_renders')
     and roles = array['authenticated']::name[]
     and (
       (cmd = 'SELECT' and qual like '%auth.uid()%')
       or (cmd = 'INSERT' and with_check like '%auth.uid()%')
       or (cmd = 'UPDATE' and qual like '%auth.uid()%' and with_check like '%auth.uid()%')
       or (cmd = 'DELETE' and qual like '%auth.uid()%')
     )),
  12,
  'all 12 owner-scoped CRUD policies target authenticated and check auth.uid()'
);

select ok(exists (
  select 1 from pg_constraint
  where conrelid = 'public.vel_studio_shot_maps'::regclass
    and conname = 'vel_studio_shot_maps_project_owner_fk'
), 'shot maps enforce project ownership with a composite foreign key');
select ok(exists (
  select 1 from pg_constraint
  where conrelid = 'public.vel_studio_shot_maps'::regclass
    and conname = 'vel_studio_shot_maps_reference_owner_fk'
), 'shot maps enforce reference asset ownership with a composite foreign key');
select ok(exists (
  select 1 from pg_constraint
  where conrelid = 'public.vel_studio_analyses'::regclass
    and conname = 'vel_studio_analyses_project_owner_fk'
), 'analyses enforce project ownership with a composite foreign key');
select ok(exists (
  select 1 from pg_constraint
  where conrelid = 'public.vel_studio_analyses'::regclass
    and conname = 'vel_studio_analyses_reference_owner_fk'
), 'analyses enforce reference asset ownership with a composite foreign key');
select ok(exists (
  select 1 from pg_constraint
  where conrelid = 'public.vel_studio_renders'::regclass
    and conname = 'vel_studio_renders_project_owner_fk'
), 'renders enforce project ownership with a composite foreign key');
select ok(exists (
  select 1 from pg_constraint
  where conrelid = 'public.vel_studio_renders'::regclass
    and conname = 'vel_studio_renders_source_owner_fk'
), 'renders enforce source asset ownership with a composite foreign key');
select ok(exists (
  select 1 from pg_constraint
  where conrelid = 'public.vel_studio_renders'::regclass
    and conname = 'vel_studio_renders_output_owner_fk'
), 'renders enforce output asset ownership with a composite foreign key');

select * from finish();
rollback;
