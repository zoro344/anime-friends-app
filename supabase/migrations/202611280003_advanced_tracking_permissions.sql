-- Allow authenticated users to update advanced tracking fields.
-- Existing row-level security policies continue to enforce ownership.

grant update (rewatch_count, priority, notes)
  on public.anime_library to authenticated;

grant update (reread_count, priority, notes)
  on public.manga_library to authenticated;
