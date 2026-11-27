-- =====================================================================
-- Migration 010: admin can always see when each user logs in / was last active
-- (even if the user chose to hide their online status from other users).
-- Stored in its own table so other users can never read it. Safe to run more than once.
-- =====================================================================
create table if not exists public.user_activity (
  user_id        uuid primary key references public.users(id) on delete cascade,
  last_login_at  timestamptz,
  last_active_at timestamptz
);
alter table public.user_activity enable row level security;
drop policy if exists user_activity_admin_select on public.user_activity;
create policy user_activity_admin_select on public.user_activity for select to authenticated using (public.is_admin());
revoke insert, update, delete on public.user_activity from anon, authenticated;
revoke all on public.user_activity from anon;

-- The user's own app reports activity. p_login = true when the app is opened / signed in.
create or replace function public.record_activity(p_login boolean default false) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or not public.is_approved() then return; end if;
  insert into public.user_activity (user_id, last_login_at, last_active_at)
  values (auth.uid(), case when p_login then now() end, now())
  on conflict (user_id) do update
    set last_active_at = now(),
        last_login_at  = case when p_login then now() else public.user_activity.last_login_at end;
end $$;
revoke execute on function public.record_activity(boolean) from public, anon;
grant  execute on function public.record_activity(boolean) to authenticated;
