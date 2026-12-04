-- Enforce same-tenant references across all VEL records.
-- RLS protects row visibility; these triggers also protect referential ownership
-- when a client changes a foreign-key field on an otherwise-owned row.

create or replace function public.vel_validate_tenant_links()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  linked_user_id uuid;
  linked_project_id uuid;
begin
  if tg_table_name = 'vel_characters' then
    if new.project_id is not null then
      select p.user_id into linked_user_id from public.vel_projects p where p.id = new.project_id;
      if linked_user_id is distinct from new.user_id then
        raise exception 'VEL project must belong to the same user' using errcode = '23514';
      end if;
    end if;
    if new.reference_asset_id is not null then
      select m.user_id into linked_user_id from public.vel_media_assets m where m.id = new.reference_asset_id;
      if linked_user_id is distinct from new.user_id then
        raise exception 'VEL reference asset must belong to the same user' using errcode = '23514';
      end if;
    end if;

  elsif tg_table_name = 'vel_media_assets' then
    if new.project_id is not null then
      select p.user_id into linked_user_id from public.vel_projects p where p.id = new.project_id;
      if linked_user_id is distinct from new.user_id then
        raise exception 'VEL project must belong to the same user' using errcode = '23514';
      end if;
    end if;
    if new.character_id is not null then
      select c.user_id, c.project_id into linked_user_id, linked_project_id
      from public.vel_characters c where c.id = new.character_id;
      if linked_user_id is distinct from new.user_id then
        raise exception 'VEL character must belong to the same user' using errcode = '23514';
      end if;
      if new.project_id is not null and linked_project_id is not null and linked_project_id <> new.project_id then
        raise exception 'VEL character and media must belong to the same project' using errcode = '23514';
      end if;
    end if;

  elsif tg_table_name = 'vel_generation_jobs' then
    if new.project_id is not null then
      select p.user_id into linked_user_id from public.vel_projects p where p.id = new.project_id;
      if linked_user_id is distinct from new.user_id then
        raise exception 'VEL project must belong to the same user' using errcode = '23514';
      end if;
    end if;
    if new.character_id is not null then
      select c.user_id, c.project_id into linked_user_id, linked_project_id
      from public.vel_characters c where c.id = new.character_id;
      if linked_user_id is distinct from new.user_id then
        raise exception 'VEL character must belong to the same user' using errcode = '23514';
      end if;
      if new.project_id is not null and linked_project_id is not null and linked_project_id <> new.project_id then
        raise exception 'VEL character and job must belong to the same project' using errcode = '23514';
      end if;
    end if;
    if new.source_asset_id is not null then
      select m.user_id, m.project_id into linked_user_id, linked_project_id
      from public.vel_media_assets m where m.id = new.source_asset_id;
      if linked_user_id is distinct from new.user_id then
        raise exception 'VEL source asset must belong to the same user' using errcode = '23514';
      end if;
      if new.project_id is not null and linked_project_id is not null and linked_project_id <> new.project_id then
        raise exception 'VEL source asset and job must belong to the same project' using errcode = '23514';
      end if;
    end if;
    if new.output_asset_id is not null then
      select m.user_id, m.project_id into linked_user_id, linked_project_id
      from public.vel_media_assets m where m.id = new.output_asset_id;
      if linked_user_id is distinct from new.user_id then
        raise exception 'VEL output asset must belong to the same user' using errcode = '23514';
      end if;
      if new.project_id is not null and linked_project_id is not null and linked_project_id <> new.project_id then
        raise exception 'VEL output asset and job must belong to the same project' using errcode = '23514';
      end if;
    end if;
  end if;
  return new;
end;
$$;

revoke all on function public.vel_validate_tenant_links() from public, anon, authenticated;

drop trigger if exists vel_characters_validate_tenant_links on public.vel_characters;
create trigger vel_characters_validate_tenant_links
before insert or update of user_id, project_id, reference_asset_id on public.vel_characters
for each row execute function public.vel_validate_tenant_links();

drop trigger if exists vel_media_validate_tenant_links on public.vel_media_assets;
create trigger vel_media_validate_tenant_links
before insert or update of user_id, project_id, character_id on public.vel_media_assets
for each row execute function public.vel_validate_tenant_links();

drop trigger if exists vel_jobs_validate_tenant_links on public.vel_generation_jobs;
create trigger vel_jobs_validate_tenant_links
before insert or update of user_id, project_id, character_id, source_asset_id, output_asset_id on public.vel_generation_jobs
for each row execute function public.vel_validate_tenant_links();
