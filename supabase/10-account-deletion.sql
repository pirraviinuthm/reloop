-- ReLoop update 10: members can request account deletion; admins carry it out.
--   * A member requests deletion (with an optional reason) from their Profile, and can cancel while it is pending.
--   * Every admin is notified of a new request.
--   * An admin deletes the account: sign-in, profile, listings, wanted requests and notifications are removed.
--     Past orders are kept (with the member's name) so other members' order history stays correct.
--   * Refused when the member still has open orders, when the target is an admin, or when the caller is not an admin.
-- Run once in Supabase > SQL Editor (new query), after 9-supply-offers.sql. Safe to run again.

alter table profiles add column if not exists delete_requested_at timestamptz;
alter table profiles add column if not exists delete_reason text check (delete_reason is null or char_length(delete_reason) <= 300);

-- member: ask for deletion
create or replace function request_account_deletion(p_reason text default null) returns void
language plpgsql security definer set search_path = public as $$
declare nm text;
begin
  if auth.uid() is null then raise exception 'Sign in first'; end if;
  if is_admin() then raise exception 'Admin accounts cannot be deleted this way'; end if;
  update profiles set delete_requested_at = now(), delete_reason = nullif(left(trim(p_reason), 300), '')
   where id = auth.uid() and delete_requested_at is null
   returning name into nm;
  if found then
    begin
      insert into notifications(user_id, title, body, link)
      select p.id, 'Account deletion request',
             coalesce(nm, 'A member') || ' asked to delete their account.'
               || coalesce(' Reason: "' || nullif(left(trim(p_reason), 120), '') || '"', ''),
             'users'
        from profiles p where p.role = 'admin';
    exception when others then null;
    end;
  end if;
end $$;

-- member: changed their mind
create or replace function cancel_account_deletion() returns void
language plpgsql security definer set search_path = public as $$
begin
  update profiles set delete_requested_at = null, delete_reason = null where id = auth.uid();
end $$;

-- admin: delete a member's account
create or replace function admin_delete_user(p_user uuid) returns void
language plpgsql security definer set search_path = public, auth as $$
declare nm text;
begin
  if not is_admin() then raise exception 'Only admins can delete accounts'; end if;
  if p_user = auth.uid() then raise exception 'You cannot delete your own account'; end if;
  select name into nm from profiles where id = p_user;
  if not found then raise exception 'Account not found'; end if;
  if exists (select 1 from profiles where id = p_user and role = 'admin') then
    raise exception 'Admin accounts cannot be deleted';
  end if;
  if exists (select 1 from orders where status in ('Pending Pickup', 'Ready for Pickup')
             and (buyer = p_user or p_user = any(coalesce(seller_ids, '{}')))) then
    raise exception '% still has open orders. Complete or cancel them first.', coalesce(nm, 'This member');
  end if;
  delete from listings where owner = p_user;
  delete from wanted where owner = p_user;
  begin delete from notifications where user_id = p_user; exception when others then null; end;
  delete from auth.users where id = p_user;   -- also removes the profile, offers and sign-in
end $$;

revoke all on function request_account_deletion(text) from public;
revoke all on function cancel_account_deletion() from public;
revoke all on function admin_delete_user(uuid) from public;
grant execute on function request_account_deletion(text) to authenticated;
grant execute on function cancel_account_deletion() to authenticated;
grant execute on function admin_delete_user(uuid) to authenticated;
