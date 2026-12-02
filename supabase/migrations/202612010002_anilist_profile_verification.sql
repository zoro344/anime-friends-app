create table if not exists public.provider_verification_challenges (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  provider text not null check (provider = 'anilist'),
  code_hash text not null check (code_hash ~ '^[a-f0-9]{64}$'),
  expires_at timestamptz not null,
  consumed_at timestamptz,
  created_at timestamptz not null default now(),
  constraint provider_verification_challenge_user_unique
    unique (user_id, provider)
);

create index if not exists provider_verification_challenges_expiry_idx
  on public.provider_verification_challenges(expires_at);

alter table public.provider_verification_challenges
  enable row level security;

revoke all on public.provider_verification_challenges
  from public, anon, authenticated;

grant all on public.provider_verification_challenges
  to service_role;
