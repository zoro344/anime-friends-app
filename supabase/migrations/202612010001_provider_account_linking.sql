-- Provider account linking: AniList, MyAnimeList and Simkl.
-- This migration is safe to apply after the equivalent tables
-- have already been created manually in the Supabase SQL Editor.

create table if not exists public.linked_provider_accounts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  provider text not null
    check (provider in ('anilist', 'mal', 'simkl')),
  provider_user_id text not null,
  provider_username text,
  profile_url text,
  linked_at timestamptz not null default now(),
  constraint linked_provider_identity_unique
    unique (provider, provider_user_id),
  constraint linked_provider_user_unique
    unique (user_id, provider)
);

create index if not exists linked_provider_accounts_user_idx
  on public.linked_provider_accounts(user_id);

alter table public.linked_provider_accounts
  enable row level security;

do $$
begin
  if not exists (
    select 1
    from pg_catalog.pg_policies
    where schemaname = 'public'
      and tablename = 'linked_provider_accounts'
      and policyname = 'Users can view their linked provider accounts'
  ) then
    create policy "Users can view their linked provider accounts"
      on public.linked_provider_accounts
      for select
      to authenticated
      using (auth.uid() = user_id);
  end if;
end
$$;

revoke all on public.linked_provider_accounts
  from public, anon, authenticated;

grant select on public.linked_provider_accounts
  to authenticated;

grant all on public.linked_provider_accounts
  to service_role;
