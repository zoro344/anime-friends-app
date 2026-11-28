-- Keep chat working, but stop creating a notification row for every message.

drop trigger if exists chat_message_notification_trigger
  on public.messages;

drop function if exists public.notify_new_chat_message();
