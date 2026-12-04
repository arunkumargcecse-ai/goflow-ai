-- Project VEL multi-user data foundation.
-- Safe to apply to an existing Supabase project: creates new VEL tables/bucket only.
-- All user data is isolated by auth.uid(); service-role credentials stay server-side.

create extension if not exists pgcrypto;

create table if not exists public.vel_projects (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  name text not null check (char_length(name) between 1 and 160),
  description text not null default '',
  project_data jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.vel_characters (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  project_id uuid references public.vel_projects(id) on delete cascade,
  name text not null check (char_length(name) between 1 and 160),
  profile jsonb not null default '{}'::jsonb,
  reference_asset_id uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.vel_media_assets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  project_id uuid references public.vel_projects(id) on delete set null,
  character_id uuid references public.vel_characters(id) on delete set null,
  bucket_id text not null default 'vel-assets',
  object_key text not null,
  original_filename text not null,
  content_type text not null,
  size_bytes bigint not null check (size_bytes >= 0),
  media_kind text not null check (media_kind in ('reference_video','character_image','generated_image','generated_video','audio','other')),
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  unique (bucket_id, object_key)
);

alter table public.vel_characters
  drop constraint if exists vel_characters_reference_asset_id_fkey;
alter table public.vel_characters
  add constraint vel_characters_reference_asset_id_fkey
  foreign key (reference_asset_id) references public.vel_media_assets(id) on delete set null;

create table if not exists public.vel_generation_jobs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  project_id uuid references public.vel_projects(id) on delete set null,
  character_id uuid references public.vel_characters(id) on delete set null,
  source_asset_id uuid references public.vel_media_assets(id) on delete set null,
  output_asset_id uuid references public.vel_media_assets(id) on delete set null,
  provider text not null default 'pending',
  workflow text not null default 'wan2.2-animate',
  status text not null default 'queued'
    check (status in ('queued','validating','running','completed','failed','cancelled')),
  progress smallint not null default 0 check (progress between 0 and 100),
  request_data jsonb not null default '{}'::jsonb,
  result_data jsonb not null default '{}'::jsonb,
  error_message text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  completed_at timestamptz
);

create index if not exists vel_projects_user_updated_idx
  on public.vel_projects(user_id, updated_at desc);
create index if not exists vel_characters_user_project_idx
  on public.vel_characters(user_id, project_id, created_at desc);
create index if not exists vel_media_user_project_idx
  on public.vel_media_assets(user_id, project_id, created_at desc);
create index if not exists vel_jobs_user_created_idx
  on public.vel_generation_jobs(user_id, created_at desc);
create index if not exists vel_jobs_status_created_idx
  on public.vel_generation_jobs(status, created_at);

create or replace function public.vel_set_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists vel_projects_set_updated_at on public.vel_projects;
create trigger vel_projects_set_updated_at before update on public.vel_projects
for each row execute function public.vel_set_updated_at();

drop trigger if exists vel_characters_set_updated_at on public.vel_characters;
create trigger vel_characters_set_updated_at before update on public.vel_characters
for each row execute function public.vel_set_updated_at();

drop trigger if exists vel_jobs_set_updated_at on public.vel_generation_jobs;
create trigger vel_jobs_set_updated_at before update on public.vel_generation_jobs
for each row execute function public.vel_set_updated_at();

alter table public.vel_projects enable row level security;
alter table public.vel_characters enable row level security;
alter table public.vel_media_assets enable row level security;
alter table public.vel_generation_jobs enable row level security;

drop policy if exists "vel_projects_select_own" on public.vel_projects;
create policy "vel_projects_select_own" on public.vel_projects
for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists "vel_projects_insert_own" on public.vel_projects;
create policy "vel_projects_insert_own" on public.vel_projects
for insert to authenticated with check (user_id = (select auth.uid()));
drop policy if exists "vel_projects_update_own" on public.vel_projects;
create policy "vel_projects_update_own" on public.vel_projects
for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
drop policy if exists "vel_projects_delete_own" on public.vel_projects;
create policy "vel_projects_delete_own" on public.vel_projects
for delete to authenticated using (user_id = (select auth.uid()));

drop policy if exists "vel_characters_select_own" on public.vel_characters;
create policy "vel_characters_select_own" on public.vel_characters
for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists "vel_characters_insert_own" on public.vel_characters;
create policy "vel_characters_insert_own" on public.vel_characters
for insert to authenticated with check (
  user_id = (select auth.uid()) and
  (project_id is null or exists (
    select 1 from public.vel_projects p
    where p.id = project_id and p.user_id = (select auth.uid())
  ))
);
drop policy if exists "vel_characters_update_own" on public.vel_characters;
create policy "vel_characters_update_own" on public.vel_characters
for update to authenticated using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));
drop policy if exists "vel_characters_delete_own" on public.vel_characters;
create policy "vel_characters_delete_own" on public.vel_characters
for delete to authenticated using (user_id = (select auth.uid()));

drop policy if exists "vel_media_select_own" on public.vel_media_assets;
create policy "vel_media_select_own" on public.vel_media_assets
for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists "vel_media_insert_own" on public.vel_media_assets;
create policy "vel_media_insert_own" on public.vel_media_assets
for insert to authenticated with check (user_id = (select auth.uid()));
drop policy if exists "vel_media_update_own" on public.vel_media_assets;
create policy "vel_media_update_own" on public.vel_media_assets
for update to authenticated using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));
drop policy if exists "vel_media_delete_own" on public.vel_media_assets;
create policy "vel_media_delete_own" on public.vel_media_assets
for delete to authenticated using (user_id = (select auth.uid()));

drop policy if exists "vel_jobs_select_own" on public.vel_generation_jobs;
create policy "vel_jobs_select_own" on public.vel_generation_jobs
for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists "vel_jobs_insert_own" on public.vel_generation_jobs;
create policy "vel_jobs_insert_own" on public.vel_generation_jobs
for insert to authenticated with check (user_id = (select auth.uid()));
drop policy if exists "vel_jobs_update_own" on public.vel_generation_jobs;
create policy "vel_jobs_update_own" on public.vel_generation_jobs
for update to authenticated using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));
drop policy if exists "vel_jobs_delete_own" on public.vel_generation_jobs;
create policy "vel_jobs_delete_own" on public.vel_generation_jobs
for delete to authenticated using (user_id = (select auth.uid()));

insert into storage.buckets (id, name, public, file_size_limit)
values ('vel-assets', 'vel-assets', false, 536870912)
on conflict (id) do update
set public = false, file_size_limit = excluded.file_size_limit;

drop policy if exists "vel_storage_select_own" on storage.objects;
create policy "vel_storage_select_own" on storage.objects
for select to authenticated using (
  bucket_id = 'vel-assets' and (storage.foldername(name))[1] = (select auth.uid())::text
);
drop policy if exists "vel_storage_insert_own" on storage.objects;
create policy "vel_storage_insert_own" on storage.objects
for insert to authenticated with check (
  bucket_id = 'vel-assets' and (storage.foldername(name))[1] = (select auth.uid())::text
);
drop policy if exists "vel_storage_update_own" on storage.objects;
create policy "vel_storage_update_own" on storage.objects
for update to authenticated using (
  bucket_id = 'vel-assets' and (storage.foldername(name))[1] = (select auth.uid())::text
) with check (
  bucket_id = 'vel-assets' and (storage.foldername(name))[1] = (select auth.uid())::text
);
drop policy if exists "vel_storage_delete_own" on storage.objects;
create policy "vel_storage_delete_own" on storage.objects
for delete to authenticated using (
  bucket_id = 'vel-assets' and (storage.foldername(name))[1] = (select auth.uid())::text
);

comment on table public.vel_projects is 'Project VEL user-owned project drafts and production metadata.';
comment on table public.vel_characters is 'Project VEL character profiles and continuity references.';
comment on table public.vel_media_assets is 'Private Project VEL media object metadata; bytes live in private Supabase Storage.';
comment on table public.vel_generation_jobs is 'Project VEL generation job lifecycle and result metadata.';
