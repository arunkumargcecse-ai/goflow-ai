-- Durable owner-scoped worker execution records for Project VEL.
-- Existing vel_characters, vel_media_assets and vel_generation_jobs remain the
-- canonical Studio character/media/generation tables; do not duplicate them.

create unique index if not exists vel_characters_id_user_uidx
  on public.vel_characters (id, user_id);
create unique index if not exists vel_generation_jobs_id_user_uidx
  on public.vel_generation_jobs (id, user_id);
create unique index if not exists vel_studio_renders_id_user_uidx
  on public.vel_studio_renders (id, user_id);

-- Enforce tenant ownership at the database boundary even if a future API route
-- accidentally submits a foreign tenant's related UUID.
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'vel_characters_project_owner_fk') then
    alter table public.vel_characters add constraint vel_characters_project_owner_fk
      foreign key (project_id, user_id) references public.vel_projects (id, user_id)
      on delete set null (project_id);
  end if;
  if not exists (select 1 from pg_constraint where conname = 'vel_characters_reference_owner_fk') then
    alter table public.vel_characters add constraint vel_characters_reference_owner_fk
      foreign key (reference_asset_id, user_id) references public.vel_media_assets (id, user_id)
      on delete set null (reference_asset_id);
  end if;
  if not exists (select 1 from pg_constraint where conname = 'vel_media_project_owner_fk') then
    alter table public.vel_media_assets add constraint vel_media_project_owner_fk
      foreign key (project_id, user_id) references public.vel_projects (id, user_id)
      on delete set null (project_id);
  end if;
  if not exists (select 1 from pg_constraint where conname = 'vel_media_character_owner_fk') then
    alter table public.vel_media_assets add constraint vel_media_character_owner_fk
      foreign key (character_id, user_id) references public.vel_characters (id, user_id)
      on delete set null (character_id);
  end if;
  if not exists (select 1 from pg_constraint where conname = 'vel_generation_jobs_project_owner_fk') then
    alter table public.vel_generation_jobs add constraint vel_generation_jobs_project_owner_fk
      foreign key (project_id, user_id) references public.vel_projects (id, user_id)
      on delete set null (project_id);
  end if;
  if not exists (select 1 from pg_constraint where conname = 'vel_generation_jobs_character_owner_fk') then
    alter table public.vel_generation_jobs add constraint vel_generation_jobs_character_owner_fk
      foreign key (character_id, user_id) references public.vel_characters (id, user_id)
      on delete set null (character_id);
  end if;
  if not exists (select 1 from pg_constraint where conname = 'vel_generation_jobs_source_owner_fk') then
    alter table public.vel_generation_jobs add constraint vel_generation_jobs_source_owner_fk
      foreign key (source_asset_id, user_id) references public.vel_media_assets (id, user_id)
      on delete set null (source_asset_id);
  end if;
  if not exists (select 1 from pg_constraint where conname = 'vel_generation_jobs_output_owner_fk') then
    alter table public.vel_generation_jobs add constraint vel_generation_jobs_output_owner_fk
      foreign key (output_asset_id, user_id) references public.vel_media_assets (id, user_id)
      on delete set null (output_asset_id);
  end if;
end $$;

create table if not exists public.vel_studio_worker_jobs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  render_id uuid,
  generation_job_id uuid,
  provider text not null check (char_length(provider) between 1 and 80),
  external_job_id text,
  worker_name text,
  status text not null default 'queued'
    check (status in ('queued','claimed','running','completed','failed','cancelled')),
  progress smallint not null default 0 check (progress between 0 and 100),
  attempt_count integer not null default 0 check (attempt_count >= 0),
  request_data jsonb not null default '{}'::jsonb,
  result_data jsonb not null default '{}'::jsonb,
  error_message text,
  lease_token uuid,
  lease_expires_at timestamptz,
  heartbeat_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  started_at timestamptz,
  completed_at timestamptz,
  constraint vel_studio_worker_jobs_target_check
    check (num_nonnulls(render_id, generation_job_id) = 1),
  constraint vel_studio_worker_jobs_render_owner_fk
    foreign key (render_id, user_id) references public.vel_studio_renders (id, user_id)
    on delete cascade,
  constraint vel_studio_worker_jobs_generation_owner_fk
    foreign key (generation_job_id, user_id) references public.vel_generation_jobs (id, user_id)
    on delete cascade
);

create index if not exists vel_studio_worker_jobs_user_created_idx
  on public.vel_studio_worker_jobs (user_id, created_at desc);
create index if not exists vel_studio_worker_jobs_claim_idx
  on public.vel_studio_worker_jobs (status, lease_expires_at, created_at)
  where status in ('queued','claimed','running');
create unique index if not exists vel_studio_worker_jobs_provider_external_uidx
  on public.vel_studio_worker_jobs (user_id, provider, external_job_id)
  where external_job_id is not null;

create or replace function public.vel_studio_worker_jobs_touch_updated_at()
returns trigger language plpgsql set search_path = pg_catalog, public as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists vel_studio_worker_jobs_touch on public.vel_studio_worker_jobs;
create trigger vel_studio_worker_jobs_touch before update on public.vel_studio_worker_jobs
for each row execute function public.vel_studio_worker_jobs_touch_updated_at();

alter table public.vel_studio_worker_jobs enable row level security;

drop policy if exists vel_studio_worker_jobs_select_own on public.vel_studio_worker_jobs;
create policy vel_studio_worker_jobs_select_own on public.vel_studio_worker_jobs
for select to authenticated using (user_id = (select auth.uid()));

-- Deliberately no authenticated INSERT/UPDATE/DELETE policies: only the trusted
-- worker dispatcher may mutate queue state using its server-side credential.
comment on table public.vel_studio_worker_jobs is
  'User-owned durable worker lifecycle metadata. Worker mutation is server-only; media bytes stay in private Storage.';
