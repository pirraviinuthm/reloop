-- ReLoop update 11: admins can delete orders from the Orders tab (one at a time or several at once).
--   * Only collected (Completed) or Cancelled orders can be deleted. Open orders must be cancelled first,
--     because cancelling is what puts their material back on the marketplace.
--   * Only admins can do this. Returns how many orders were deleted.
-- Run once in Supabase > SQL Editor (new query), after 10-account-deletion.sql. Safe to run again.

create or replace function admin_delete_orders(p_codes text[]) returns integer
language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  if not is_admin() then raise exception 'Only admins can delete orders'; end if;
  if p_codes is null or array_length(p_codes, 1) is null then return 0; end if;
  if exists (select 1 from orders where code = any(p_codes) and status not in ('Completed', 'Cancelled')) then
    raise exception 'Open orders cannot be deleted. Cancel them first so their material goes back on the marketplace.';
  end if;
  delete from orders where code = any(p_codes) and status in ('Completed', 'Cancelled');
  get diagnostics n = row_count;
  return n;
end $$;

revoke all on function admin_delete_orders(text[]) from public;
grant execute on function admin_delete_orders(text[]) to authenticated;
