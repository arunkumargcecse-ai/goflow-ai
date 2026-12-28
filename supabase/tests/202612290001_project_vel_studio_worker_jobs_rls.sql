begin;

select plan(8);

select ok(
  (select c.relrowsecurity from pg_class c join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relname = 'vel_studio_worker_jobs'),
  'worker jobs have row-level security enabled'
);
select is(
  (select count(*)::int from pg_policies
   where schemaname = 'public' and tablename = 'vel_studio_worker_jobs'
     and roles = array['authenticated']::name[]),
  1,
  'worker jobs expose only the authenticated owner read policy'
);
select ok(exists (
  select 1 from pg_constraint
  where conrelid = 'public.vel_studio_worker_jobs'::regclass
    and conname = 'vel_studio_worker_jobs_render_owner_fk'
), 'worker render reference is constrained to the same owner');
select ok(exists (
  select 1 from pg_constraint
  where conrelid = 'public.vel_studio_worker_jobs'::regclass
    and conname = 'vel_studio_worker_jobs_generation_owner_fk'
), 'worker generation reference is constrained to the same owner');
select ok(exists (
  select 1 from pg_constraint
  where conrelid = 'public.vel_studio_worker_jobs'::regclass
    and conname = 'vel_studio_worker_jobs_target_check'
), 'worker job must reference exactly one durable render or generation job');
select ok(exists (
  select 1 from pg_indexes
  where schemaname = 'public' and tablename = 'vel_studio_worker_jobs'
    and indexname = 'vel_studio_worker_jobs_claim_idx'
), 'worker queue has a partial claim/lease index');
select ok(exists (
  select 1 from pg_constraint
  where conrelid = 'public.vel_characters'::regclass
    and conname = 'vel_characters_project_owner_fk'
), 'character project references are tenant constrained');
select ok(exists (
  select 1 from pg_constraint
  where conrelid = 'public.vel_generation_jobs'::regclass
    and conname = 'vel_generation_jobs_source_owner_fk'
), 'generation source references are tenant constrained');

select * from finish();
rollback;
