-- Apply only after Supabase Storage is enabled and storage.objects exists.
insert into storage.buckets (id, name, public, file_size_limit)
values ('vel-assets', 'vel-assets', false, 536870912)
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit;

drop policy if exists vel_storage_select_own on storage.objects;
create policy vel_storage_select_own on storage.objects
for select to authenticated using (
  bucket_id = 'vel-assets' and (storage.foldername(name))[1] = (select auth.uid())::text
);
drop policy if exists vel_storage_insert_own on storage.objects;
create policy vel_storage_insert_own on storage.objects
for insert to authenticated with check (
  bucket_id = 'vel-assets' and (storage.foldername(name))[1] = (select auth.uid())::text
);
drop policy if exists vel_storage_update_own on storage.objects;
create policy vel_storage_update_own on storage.objects
for update to authenticated using (
  bucket_id = 'vel-assets' and (storage.foldername(name))[1] = (select auth.uid())::text
) with check (
  bucket_id = 'vel-assets' and (storage.foldername(name))[1] = (select auth.uid())::text
);
drop policy if exists vel_storage_delete_own on storage.objects;
create policy vel_storage_delete_own on storage.objects
for delete to authenticated using (
  bucket_id = 'vel-assets' and (storage.foldername(name))[1] = (select auth.uid())::text
);
