-- Anime Friends: community manga reviews and ratings.
-- Kept separate from anime_reviews so anime and manga IDs never collide.

create table if not exists public.manga_reviews (
  id uuid primary key default gen_random_uuid(),
  manga_id integer not null check (manga_id > 0),
  user_id uuid not null default auth.uid()
    references public.profiles(id) on delete cascade,
  rating smallint not null
    check (rating between 1 and 10),
  review_text text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  constraint manga_reviews_text_length
    check (char_length(trim(review_text)) between 1 and 1500),

  constraint manga_reviews_one_per_user
    unique (manga_id, user_id)
);

create index if not exists manga_reviews_manga_created_idx
  on public.manga_reviews (manga_id, created_at desc);

create index if not exists manga_reviews_user_idx
  on public.manga_reviews (user_id);

alter table public.manga_reviews enable row level security;

drop policy if exists "Authenticated users can read manga reviews"
  on public.manga_reviews;

create policy "Authenticated users can read manga reviews"
  on public.manga_reviews
  for select to authenticated
  using (true);

drop policy if exists "Users can create their own manga reviews"
  on public.manga_reviews;

create policy "Users can create their own manga reviews"
  on public.manga_reviews
  for insert to authenticated
  with check (auth.uid() = user_id);

drop policy if exists "Users can update their own manga reviews"
  on public.manga_reviews;

create policy "Users can update their own manga reviews"
  on public.manga_reviews
  for update to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

drop policy if exists "Users can delete their own manga reviews"
  on public.manga_reviews;

create policy "Users can delete their own manga reviews"
  on public.manga_reviews
  for delete to authenticated
  using (auth.uid() = user_id);

revoke all on public.manga_reviews from anon, authenticated;

grant select, delete on public.manga_reviews to authenticated;

grant insert (manga_id, rating, review_text)
  on public.manga_reviews to authenticated;

grant update (rating, review_text)
  on public.manga_reviews to authenticated;

create or replace function public.set_manga_review_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

revoke all on function public.set_manga_review_updated_at()
  from public, anon, authenticated;

drop trigger if exists manga_reviews_set_updated_at
  on public.manga_reviews;

create trigger manga_reviews_set_updated_at
  before update on public.manga_reviews
  for each row
  execute procedure public.set_manga_review_updated_at();
