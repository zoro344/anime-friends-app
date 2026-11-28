-- One private conversation per accepted friend pair.
create table if not exists public.conversations (
  id uuid primary key default gen_random_uuid(),
  user_one_id uuid not null references public.profiles(id) on delete cascade,
  user_two_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint conversations_distinct_users check (user_one_id < user_two_id),
  constraint conversations_unique_pair unique (user_one_id, user_two_id)
);

create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(trim(body)) between 1 and 4000),
  created_at timestamptz not null default now(),
  read_at timestamptz
);

create index if not exists conversations_user_one_idx
  on public.conversations(user_one_id);

create index if not exists conversations_user_two_idx
  on public.conversations(user_two_id);

create index if not exists messages_conversation_created_idx
  on public.messages(conversation_id, created_at);

create index if not exists messages_unread_idx
  on public.messages(conversation_id, sender_id)
  where read_at is null;

alter table public.conversations enable row level security;
alter table public.messages enable row level security;

-- Only participants who are still accepted friends can read a conversation.
create policy "Participants can read accepted conversations"
on public.conversations
for select
to authenticated
using (
  auth.uid() in (user_one_id, user_two_id)
  and exists (
    select 1
    from public.friend_requests f
    where f.status = 'accepted'
      and (
        (f.sender_id = user_one_id and f.receiver_id = user_two_id)
        or
        (f.sender_id = user_two_id and f.receiver_id = user_one_id)
      )
  )
);

-- Conversation creation is performed through the RPC below.
revoke all on public.conversations from anon, authenticated;
grant select on public.conversations to authenticated;

-- Messages are readable only by participants in an accepted friendship.
create policy "Participants can read accepted messages"
on public.messages
for select
to authenticated
using (
  exists (
    select 1
    from public.conversations c
    join public.friend_requests f
      on f.status = 'accepted'
     and (
       (f.sender_id = c.user_one_id and f.receiver_id = c.user_two_id)
       or
       (f.sender_id = c.user_two_id and f.receiver_id = c.user_one_id)
     )
    where c.id = conversation_id
      and auth.uid() in (c.user_one_id, c.user_two_id)
  )
);

-- Only a participant can send a message as themselves.
create policy "Participants can send accepted messages"
on public.messages
for insert
to authenticated
with check (
  sender_id = auth.uid()
  and exists (
    select 1
    from public.conversations c
    join public.friend_requests f
      on f.status = 'accepted'
     and (
       (f.sender_id = c.user_one_id and f.receiver_id = c.user_two_id)
       or
       (f.sender_id = c.user_two_id and f.receiver_id = c.user_one_id)
     )
    where c.id = conversation_id
      and auth.uid() in (c.user_one_id, c.user_two_id)
  )
);

-- Only the recipient can mark a message as read.
create policy "Recipients can mark messages read"
on public.messages
for update
to authenticated
using (
  sender_id <> auth.uid()
  and exists (
    select 1
    from public.conversations c
    join public.friend_requests f
      on f.status = 'accepted'
     and (
       (f.sender_id = c.user_one_id and f.receiver_id = c.user_two_id)
       or
       (f.sender_id = c.user_two_id and f.receiver_id = c.user_one_id)
     )
    where c.id = conversation_id
      and auth.uid() in (c.user_one_id, c.user_two_id)
  )
)
with check (
  sender_id <> auth.uid()
  and read_at is not null
  and exists (
    select 1
    from public.conversations c
    join public.friend_requests f
      on f.status = 'accepted'
     and (
       (f.sender_id = c.user_one_id and f.receiver_id = c.user_two_id)
       or
       (f.sender_id = c.user_two_id and f.receiver_id = c.user_one_id)
     )
    where c.id = conversation_id
      and auth.uid() in (c.user_one_id, c.user_two_id)
  )
);

revoke all on public.messages from anon, authenticated;
grant select, insert on public.messages to authenticated;
grant update (read_at) on public.messages to authenticated;

-- Create or retrieve the conversation for an accepted friend.
create or replace function public.get_or_create_direct_conversation(
  p_other_user_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_user_one uuid;
  v_user_two uuid;
  v_conversation_id uuid;
begin
  if v_user_id is null then
    raise exception 'You must be signed in.';
  end if;

  if p_other_user_id is null or p_other_user_id = v_user_id then
    raise exception 'Invalid conversation participant.';
  end if;

  if not exists (
    select 1
    from public.friend_requests f
    where f.status = 'accepted'
      and (
        (f.sender_id = v_user_id and f.receiver_id = p_other_user_id)
        or
        (f.sender_id = p_other_user_id and f.receiver_id = v_user_id)
      )
  ) then
    raise exception 'You can only chat with accepted friends.';
  end if;

  v_user_one := least(v_user_id, p_other_user_id);
  v_user_two := greatest(v_user_id, p_other_user_id);

  insert into public.conversations (user_one_id, user_two_id)
  values (v_user_one, v_user_two)
  on conflict (user_one_id, user_two_id) do nothing;

  select c.id
  into v_conversation_id
  from public.conversations c
  where c.user_one_id = v_user_one
    and c.user_two_id = v_user_two;

  return v_conversation_id;
end;
$$;

revoke all on function public.get_or_create_direct_conversation(uuid)
  from public, anon;

grant execute on function public.get_or_create_direct_conversation(uuid)
  to authenticated;
