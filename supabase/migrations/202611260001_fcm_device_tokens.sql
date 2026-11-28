create table if not exists public.user_fcm_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  token text not null unique,
  platform text not null default 'android'
    check (platform = 'android'),
  updated_at timestamptz not null default now()
);

create index if not exists user_fcm_tokens_user_id_idx
  on public.user_fcm_tokens(user_id);

alter table public.user_fcm_tokens enable row level security;

drop policy if exists "Users can read their own FCM tokens"
  on public.user_fcm_tokens;
create policy "Users can read their own FCM tokens"
  on public.user_fcm_tokens
  for select to authenticated
  using (auth.uid() = user_id);

drop policy if exists "Users can register their own FCM tokens"
  on public.user_fcm_tokens;
create policy "Users can register their own FCM tokens"
  on public.user_fcm_tokens
  for insert to authenticated
  with check (auth.uid() = user_id);

drop policy if exists "Users can update their own FCM tokens"
  on public.user_fcm_tokens;
create policy "Users can update their own FCM tokens"
  on public.user_fcm_tokens
  for update to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

drop policy if exists "Users can remove their own FCM tokens"
  on public.user_fcm_tokens;
create policy "Users can remove their own FCM tokens"
  on public.user_fcm_tokens
  for delete to authenticated
  using (auth.uid() = user_id);

grant select, insert, update, delete
  on public.user_fcm_tokens to authenticated;
