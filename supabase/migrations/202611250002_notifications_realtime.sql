-- Anime Friends: Supabase notifications and social realtime.

create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  actor_id uuid references public.profiles(id) on delete set null,
  type text not null check (
    type in ('friend_request', 'friend_accepted', 'chat_message', 'watch_join')
  ),
  related_id uuid,
  read_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists notifications_user_created_idx
on public.notifications (user_id, created_at desc);

alter table public.notifications enable row level security;

drop policy if exists "Users can read their own notifications"
on public.notifications;

create policy "Users can read their own notifications"
on public.notifications
for select
to authenticated
using (auth.uid() = user_id);

drop policy if exists "Users can mark their own notifications read"
on public.notifications;

create policy "Users can mark their own notifications read"
on public.notifications
for update
to authenticated
using (auth.uid() = user_id)
with check (auth.uid() = user_id);

revoke all on public.notifications from anon, authenticated;
grant select on public.notifications to authenticated;
grant update (read_at) on public.notifications to authenticated;

-- Create a notification for the recipient of a new friend request,
-- and notify the sender when the request is accepted.
create or replace function public.notify_friend_request_changes()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' and new.status = 'pending' then
    insert into public.notifications (
      user_id, actor_id, type, related_id
    )
    values (
      new.receiver_id, new.sender_id, 'friend_request', new.id
    );

  elsif tg_op = 'UPDATE'
    and old.status = 'pending'
    and new.status = 'accepted' then
    insert into public.notifications (
      user_id, actor_id, type, related_id
    )
    values (
      new.sender_id, new.receiver_id, 'friend_accepted', new.id
    );
  end if;

  return new;
end;
$$;

drop trigger if exists friend_request_notification_trigger
on public.friend_requests;

create trigger friend_request_notification_trigger
after insert or update of status
on public.friend_requests
for each row
execute function public.notify_friend_request_changes();

-- Backfill pending requests that existed before this migration.
insert into public.notifications (
  user_id, actor_id, type, related_id
)
select
  fr.receiver_id, fr.sender_id, 'friend_request', fr.id
from public.friend_requests fr
where fr.status = 'pending'
and not exists (
  select 1
  from public.notifications n
  where n.user_id = fr.receiver_id
    and n.type = 'friend_request'
    and n.related_id = fr.id
);

-- Enable Realtime only for tables not already in the publication.
do $$
declare
  table_name text;
begin
  if exists (
    select 1 from pg_publication
    where pubname = 'supabase_realtime'
  ) then
    foreach table_name in array array[
      'friend_requests',
      'messages',
      'notifications'
    ] loop
      if to_regclass(format('public.%I', table_name)) is not null
        and not exists (
          select 1
          from pg_publication_tables
          where pubname = 'supabase_realtime'
            and schemaname = 'public'
            and tablename = table_name
        ) then
        execute format(
          'alter publication supabase_realtime add table public.%I',
          table_name
        );
      end if;
    end loop;
  end if;
end;
$$;
