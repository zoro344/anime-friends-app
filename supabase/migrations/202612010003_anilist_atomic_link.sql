-- Atomically save the verified AniList identity and consume its challenge.
-- Local migration file only. It has NOT been applied to Supabase.

create or replace function public.complete_anilist_profile_verification(
  p_user_id uuid,
  p_code_hash text,
  p_provider_user_id text,
  p_provider_username text,
  p_profile_url text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_challenge_id uuid;
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception 'service_role_required';
  end if;

  if p_user_id is null
     or p_code_hash !~ '^[a-f0-9]{64}$'
     or p_provider_user_id is null
     or p_provider_user_id !~ '^[0-9]+$'
     or p_provider_username is null
     or length(p_provider_username) < 1
     or length(p_provider_username) > 64
     or p_profile_url is null
     or p_profile_url !~ '^https://anilist[.]co/user/'
  then
    raise exception 'invalid_verification_data';
  end if;

  select c.id
    into v_challenge_id
    from public.provider_verification_challenges as c
   where c.user_id = p_user_id
     and c.provider = 'anilist'
     and c.code_hash = p_code_hash
     and c.expires_at > pg_catalog.now()
     and c.consumed_at is null
   for update;

  if v_challenge_id is null then
    raise exception 'challenge_invalid_or_expired';
  end if;

  insert into public.linked_provider_accounts (
    user_id,
    provider,
    provider_user_id,
    provider_username,
    profile_url
  )
  values (
    p_user_id,
    'anilist',
    p_provider_user_id,
    p_provider_username,
    p_profile_url
  );

  update public.provider_verification_challenges
     set consumed_at = pg_catalog.now()
   where id = v_challenge_id;
end;
$$;

revoke all on function public.complete_anilist_profile_verification(
  uuid, text, text, text, text
) from public, anon, authenticated;

grant execute on function public.complete_anilist_profile_verification(
  uuid, text, text, text, text
) to service_role;
