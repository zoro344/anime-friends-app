-- Profile avatar storage and trusted profile completion.

-- Do not let clients directly modify the completion flag.
revoke update (is_profile_complete)
on public.profiles from authenticated;

-- Mark a profile complete when its username is changed to a valid one.
create or replace function public.mark_profile_complete()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.username ~ '^[a-z0-9_]{3,24}$' then
    new.is_profile_complete := true;
  end if;

  return new;
end;
$$;

drop trigger if exists profiles_mark_complete
on public.profiles;

create trigger profiles_mark_complete
before update of username on public.profiles
for each row
execute procedure public.mark_profile_complete();

-- Public avatar images, limited to 5 MB and common image formats.
insert into storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
values (
  'profile-avatars',
  'profile-avatars',
  true,
  5242880,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

-- Users may upload only into their own folder.
drop policy if exists "Users upload own profile avatars"
on storage.objects;

create policy "Users upload own profile avatars"
on storage.objects
for insert
to authenticated
with check (
  bucket_id = 'profile-avatars'
  and (storage.foldername(name))[1] = auth.uid()::text
);

-- Users may replace only their own avatars.
drop policy if exists "Users update own profile avatars"
on storage.objects;

create policy "Users update own profile avatars"
on storage.objects
for update
to authenticated
using (
  bucket_id = 'profile-avatars'
  and (storage.foldername(name))[1] = auth.uid()::text
)
with check (
  bucket_id = 'profile-avatars'
  and (storage.foldername(name))[1] = auth.uid()::text
);

-- Users may delete only their own avatars.
drop policy if exists "Users delete own profile avatars"
on storage.objects;

create policy "Users delete own profile avatars"
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'profile-avatars'
  and (storage.foldername(name))[1] = auth.uid()::text
);
