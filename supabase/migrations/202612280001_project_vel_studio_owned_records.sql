-- Durable, tenant-scoped persistence for Studio resources that currently live in
-- shared SQLite tables. This is additive; legacy SQLite data is NOT auto-migrated.
-- Backend route cutover must happen before these tables are used in production.

create unique index if not exists vel_projects_id_user_uidx
  on public.vel_projects (id, user_id);
create unique index if not exists vel_media_assets_id_user_uidx
  on public.vel_media_assets (id, user_id);

create table if not exists public.vel_studio_shot_maps (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  project_id uuid,
  reference_asset_id uuid not null,
  map_data jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, user_id),
  constraint vel_studio_shot_maps_project_owner_fk
    foreign key (project_id, user_id)
    references public.vel_projects (id, user_id) on delete cascade,
  constraint vel_studio_shot_maps_reference_owner_fk
    foreign key (reference_asset_id, user_id)
    references public.vel_media_assets (id, user_id) on delete cascade
);

create table if not exists public.vel_studio_analyses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  project_id uuid,
  reference_asset_id uuid not null,
  analysis_data jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  unique (id, user_id),
  constraint vel_studio_analyses_project_owner_fk
    foreign key (project_id, user_id)
    references public.vel_projects (id, user_id) on delete cascade,
  constraint vel_studio_analyses_reference_owner_fk
    foreign key (reference_asset_id, user_id)
    references public.vel_media_assets (id, user_id) on delete cascade
);

create table if not exists public.vel_studio_renders (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  project_id uuid,
  source_asset_id uuid,
  output_asset_id uuid,
  status text not null default 'queued'
    check (status in ('queued','validating','running','completed','failed','cancelled')),
  progress smallint not null default 0 check (progress between 0 and 100),
  request_data jsonb not null default '{}'::jsonb,
  result_data jsonb not null default '{}'::jsonb,
  error_message text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  completed_at timestamptz,
  unique (id, user_id),
  constraint vel_studio_renders_project_owner_fk
    foreign key (project_id, user_id)
    references public.vel_projects (id, user_id) on delete cascade,
  constraint vel_studio_renders_source_owner_fk
    foreign key (source_asset_id, user_id)
    references public.vel_media_assets (id, user_id) on delete set null,
  constraint vel_studio_renders_output_owner_fk
    foreign key (output_asset_id, user_id)
    references public.vel_media_assets (id, user_id) on delete set null
);

create index if not exists vel_studio_shot_maps_user_created_idx
  on public.vel_studio_shot_maps (user_id, created_at desc);
create index if not exists vel_studio_analyses_user_created_idx
  on public.vel_studio_analyses (user_id, created_at desc);
create index if not exists vel_studio_renders_user_created_idx
  on public.vel_studio_renders (user_id, created_at desc);
create index if not exists vel_studio_renders_status_created_idx
  on public.vel_studio_renders (status, created_at);

create or replace function public.vel_studio_touch_updated_at()
returns trigger language plpgsql set search_path = pg_catalog, public as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists vel_studio_shot_maps_touch on public.vel_studio_shot_maps;
create trigger vel_studio_shot_maps_touch before update on public.vel_studio_shot_maps
for each row execute function public.vel_studio_touch_updated_at();
drop trigger if exists vel_studio_renders_touch on public.vel_studio_renders;
create trigger vel_studio_renders_touch before update on public.vel_studio_renders
for each row execute function public.vel_studio_touch_updated_at();

alter table public.vel_studio_shot_maps enable row level security;
alter table public.vel_studio_analyses enable row level security;
alter table public.vel_studio_renders enable row level security;

drop policy if exists vel_studio_shot_maps_select_own on public.vel_studio_shot_maps;
create policy vel_studio_shot_maps_select_own on public.vel_studio_shot_maps
for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists vel_studio_shot_maps_insert_own on public.vel_studio_shot_maps;
create policy vel_studio_shot_maps_insert_own on public.vel_studio_shot_maps
for insert to authenticated with check (user_id = (select auth.uid()));
drop policy if exists vel_studio_shot_maps_update_own on public.vel_studio_shot_maps;
create policy vel_studio_shot_maps_update_own on public.vel_studio_shot_maps
for update to authenticated using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));
drop policy if exists vel_studio_shot_maps_delete_own on public.vel_studio_shot_maps;
create policy vel_studio_shot_maps_delete_own on public.vel_studio_shot_maps
for delete to authenticated using (user_id = (select auth.uid()));

drop policy if exists vel_studio_analyses_select_own on public.vel_studio_analyses;
create policy vel_studio_analyses_select_own on public.vel_studio_analyses
for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists vel_studio_analyses_insert_own on public.vel_studio_analyses;
create policy vel_studio_analyses_insert_own on public.vel_studio_analyses
for insert to authenticated with check (user_id = (select auth.uid()));
drop policy if exists vel_studio_analyses_update_own on public.vel_studio_analyses;
create policy vel_studio_analyses_update_own on public.vel_studio_analyses
for update to authenticated using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));
drop policy if exists vel_studio_analyses_delete_own on public.vel_studio_analyses;
create policy vel_studio_analyses_delete_own on public.vel_studio_analyses
for delete to authenticated using (user_id = (select auth.uid()));

drop policy if exists vel_studio_renders_select_own on public.vel_studio_renders;
create policy vel_studio_renders_select_own on public.vel_studio_renders
for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists vel_studio_renders_insert_own on public.vel_studio_renders;
create policy vel_studio_renders_insert_own on public.vel_studio_renders
for insert to authenticated with check (user_id = (select auth.uid()));
drop policy if exists vel_studio_renders_update_own on public.vel_studio_renders;
create policy vel_studio_renders_update_own on public.vel_studio_renders
for update to authenticated using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));
drop policy if exists vel_studio_renders_delete_own on public.vel_studio_renders;
create policy vel_studio_renders_delete_own on public.vel_studio_renders
for delete to authenticated using (user_id = (select auth.uid()));

comment on table public.vel_studio_shot_maps is
  'User-owned persistent reference-video shot maps. Frame bytes are private Storage objects.';
comment on table public.vel_studio_analyses is
  'User-owned reference-video analysis metadata. Frame bytes are private Storage objects.';
comment on table public.vel_studio_renders is
  'User-owned durable render requests and lifecycle state; worker output bytes live in private Storage.';
