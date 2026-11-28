-- Support Google OAuth accounts that do not have an Anime Friends username yet.
-- Existing profiles remain complete.

alter table public.profiles
add column if not exists is_profile_complete boolean not null default true;


create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  requested_username text;
  requested_display_name text;
  requested_avatar_url text;
  profile_complete boolean;
begin
  requested_username :=
    lower(trim(coalesce(new.raw_user_meta_data ->> 'username', '')));

  requested_display_name :=
    left(
      coalesce(
        nullif(trim(new.raw_user_meta_data ->> 'display_name'), ''),
        nullif(trim(new.raw_user_meta_data ->> 'name'), ''),
        nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''),
        ''
      ),
      40
    );

  requested_avatar_url :=
    coalesce(
      nullif(trim(new.raw_user_meta_data ->> 'avatar_url'), ''),
      nullif(trim(new.raw_user_meta_data ->> 'picture'), '')
    );

  if requested_avatar_url !~* '^https?://' then
    requested_avatar_url := null;
  end if;

  profile_complete :=
    requested_username ~ '^[a-z0-9_]{3,24}$';

  if not profile_complete then
    requested_username :=
      'user_' || substr(replace(new.id::text, '-', ''), 1, 19);
  end if;

  if requested_display_name is not null
     and char_length(requested_display_name) > 40 then
    raise exception 'Display name is too long.';
  end if;

  insert into public.profiles (
    id,
    username,
    display_name,
    avatar_url,
    is_profile_complete
  )
  values (
    new.id,
    requested_username,
    nullif(requested_display_name, ''),
    requested_avatar_url,
    profile_complete
  );

  return new;
end;
$$;

revoke all on function public.handle_new_user()
from PUBLIC, anon, authenticated;
