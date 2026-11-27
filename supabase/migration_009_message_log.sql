-- =====================================================================
-- Migration 009: permanent message log (owner copy)
-- Messages still disappear from the CHAT after 15 min (and are deleted from public.messages),
-- but every message, edit and delete is also recorded here and kept. Only the admin can read it.
-- Safe to run more than once. Run in Supabase -> SQL Editor.
-- =====================================================================
create table if not exists public.message_log (
  log_id      bigint generated always as identity primary key,
  message_id  uuid not null,
  event       text not null check (event in ('sent','edited','deleted')),
  sender_id   uuid,
  receiver_id uuid,
  type        text,
  content     text,
  media_path  text,
  msg_time    timestamptz,
  logged_at   timestamptz not null default now()
);
create index if not exists message_log_logged_at_idx on public.message_log (logged_at desc);
create index if not exists message_log_message_idx   on public.message_log (message_id);

alter table public.message_log enable row level security;
drop policy if exists message_log_admin_select on public.message_log;
create policy message_log_admin_select on public.message_log for select to authenticated using (public.is_admin());
revoke insert, update, delete on public.message_log from anon, authenticated;
revoke all on public.message_log from anon;

create or replace function public.log_message() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    insert into public.message_log (message_id, event, sender_id, receiver_id, type, content, media_path, msg_time)
    values (new.id, 'sent', new.sender_id, new.receiver_id, new.type, new.content, new.media_path, new."timestamp");
  elsif new.deleted_at is not null and old.deleted_at is null then
    insert into public.message_log (message_id, event, sender_id, receiver_id, type, content, media_path, msg_time)
    values (new.id, 'deleted', new.sender_id, new.receiver_id, new.type, null, null, new."timestamp");
  elsif new.content is distinct from old.content then
    insert into public.message_log (message_id, event, sender_id, receiver_id, type, content, media_path, msg_time)
    values (new.id, 'edited', new.sender_id, new.receiver_id, new.type, new.content, new.media_path, new."timestamp");
  end if;
  return null;
end $$;
drop trigger if exists log_message_trg on public.messages;
create trigger log_message_trg after insert or update on public.messages
  for each row execute function public.log_message();

-- One-time backfill of messages that already exist (skips ones already logged)
insert into public.message_log (message_id, event, sender_id, receiver_id, type, content, media_path, msg_time)
select m.id, 'sent', m.sender_id, m.receiver_id, m.type, m.content, m.media_path, m."timestamp"
from public.messages m
where not exists (select 1 from public.message_log l where l.message_id = m.id)
  and m.deleted_at is null;
