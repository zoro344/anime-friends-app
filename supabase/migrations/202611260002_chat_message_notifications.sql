-- Anime Friends: create an in-app notification for each incoming chat message.
-- related_id stores the conversation ID for future notification navigation.

create or replace function public.notify_new_chat_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.notifications (
    user_id,
    actor_id,
    type,
    related_id
  )
  select
    case
      when new.sender_id = c.user_one_id then c.user_two_id
      else c.user_one_id
    end,
    new.sender_id,
    'chat_message',
    c.id
  from public.conversations c
  where c.id = new.conversation_id
    and new.sender_id in (c.user_one_id, c.user_two_id);

  return new;
end;
$$;

revoke all on function public.notify_new_chat_message()
  from public, anon, authenticated;

drop trigger if exists chat_message_notification_trigger
  on public.messages;

create trigger chat_message_notification_trigger
after insert on public.messages
for each row
execute function public.notify_new_chat_message();
