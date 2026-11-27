-- =====================================================================
-- Migration 011: lets the ADMIN delete entries from the permanent message log.
-- Safe to run more than once. Run after migration_009_message_log.sql.
-- =====================================================================
grant delete on public.message_log to authenticated;
drop policy if exists message_log_admin_delete on public.message_log;
create policy message_log_admin_delete on public.message_log for delete to authenticated using (public.is_admin());
-- (non-admins still cannot delete: row-level security hides every row from them)
