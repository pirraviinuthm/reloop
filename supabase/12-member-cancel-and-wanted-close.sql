-- ReLoop update 12: members can cancel orders, and wanted requests can be closed.
--   Orders
--   * The buyer can cancel an order while it is still waiting for the seller (Pending Pickup).
--   * A seller can decline an order for their listings while it is not yet collected.
--   * The material goes back on the marketplace and the other person is notified (with the reason, if given).
--   Wanted requests
--   * The person who posted a request can mark it fulfilled (it leaves the public board) or reopen it.
--     Marking it fulfilled declines any offers still waiting, and those suppliers are told.
--   * Nobody can offer to supply a fulfilled request.
-- Run once in Supabase > SQL Editor (new query), after 11-admin-delete-orders.sql. Safe to run again.

-- 1. Orders: who cancelled, and why ----------------------------------------------
alter table orders add column if not exists cancelled_by text check (cancelled_by is null or cancelled_by in ('buyer', 'seller', 'admin'));
alter table orders add column if not exists cancel_reason text check (cancel_reason is null or char_length(cancel_reason) <= 200);

-- the status rules: also let the cancel function below through
create or replace function enforce_order_flow() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.updated_at := now();
  if new.status = old.status or is_admin() then return new; end if;
  if new.status = 'Cancelled' and current_setting('reloop.cancel', true) = 'on' then return new; end if;
  if old.status = 'Pending Pickup' and new.status = 'Ready for Pickup' and auth.uid() = any(old.seller_ids) then return new; end if;
  if old.status = 'Ready for Pickup' and new.status = 'Completed' and old.buyer = auth.uid() then return new; end if;
  raise exception 'That status change is not allowed';
end $$;

create or replace function cancel_order(p_code text, p_reason text default null) returns void
language plpgsql security definer set search_path = public as $$
declare o orders; it jsonb; lid bigint; who text; why text := nullif(left(trim(coalesce(p_reason, '')), 200), '');
begin
  if auth.uid() is null then raise exception 'Sign in first'; end if;
  select * into o from orders where code = p_code for update;
  if not found then raise exception 'Order not found'; end if;
  if o.status in ('Completed', 'Cancelled') then raise exception 'This order is already closed'; end if;
  if o.buyer = auth.uid() then
    if o.status <> 'Pending Pickup' then
      raise exception 'The seller has already prepared this order. Contact them, or ask an admin to cancel it.';
    end if;
    who := 'buyer';
  elsif auth.uid() = any(o.seller_ids) then
    who := 'seller';
  else
    raise exception 'You can only cancel your own orders';
  end if;

  -- put the material back on the marketplace
  for it in select value from jsonb_array_elements(o.items) loop
    lid := nullif(it->>'id', '')::bigint;
    if lid is null then
      select id into lid from listings
       where title = it->>'t' and category = it->>'c' and owner = any(o.seller_ids)
       order by created_at desc limit 1;
    end if;
    if lid is not null then update listings set kg = kg + (it->>'qty')::numeric where id = lid; end if;
  end loop;

  perform set_config('reloop.cancel', 'on', true);
  update orders set status = 'Cancelled', cancelled_by = who, cancel_reason = why where id = o.id;
  perform set_config('reloop.cancel', 'off', true);

  -- tell the other side
  begin
    if who = 'buyer' then
      insert into notifications(user_id, title, body, link)
      select s, 'Order #' || o.code || ' was cancelled',
             coalesce(o.buyer_name, 'The buyer') || ' cancelled this order. The material is back on the marketplace.'
               || coalesce(' Reason: "' || why || '"', ''),
             'sales'
        from unnest(o.seller_ids) s;
    else
      insert into notifications(user_id, title, body, link)
      values (o.buyer, 'Order #' || o.code || ' was declined',
              'The seller could not fulfil this order, so it was cancelled. You have not been charged.'
                || coalesce(' Reason: "' || why || '"', ''),
              'orders');
    end if;
  exception when others then null;
  end;
end $$;
revoke all on function cancel_order(text, text) from public;
grant execute on function cancel_order(text, text) to authenticated;

-- admins: also record that an admin cancelled it
create or replace function admin_cancel_order(p_code text) returns void
language plpgsql security definer set search_path = public as $$
declare o orders; it jsonb; lid bigint;
begin
  if not is_admin() then raise exception 'Only admins can cancel orders'; end if;
  select * into o from orders where code = p_code for update;
  if not found then raise exception 'Order not found'; end if;
  if o.status in ('Completed', 'Cancelled') then raise exception 'Only open orders can be cancelled'; end if;
  for it in select value from jsonb_array_elements(o.items) loop
    lid := nullif(it->>'id', '')::bigint;
    if lid is null then
      select id into lid from listings
       where title = it->>'t' and category = it->>'c' and owner = any(o.seller_ids)
       order by created_at desc limit 1;
    end if;
    if lid is not null then update listings set kg = kg + (it->>'qty')::numeric where id = lid; end if;
  end loop;
  update orders set status = 'Cancelled', cancelled_by = 'admin' where id = o.id;
end $$;
revoke all on function admin_cancel_order(text) from public;
grant execute on function admin_cancel_order(text) to authenticated;

-- 2. Wanted requests: fulfilled / reopened ----------------------------------------
alter table wanted add column if not exists fulfilled_at timestamptz;

create or replace function set_wanted_fulfilled(p_id bigint, p_done boolean default true) returns void
language plpgsql security definer set search_path = public as $$
declare w wanted;
begin
  select * into w from wanted where id = p_id for update;
  if not found then raise exception 'This request no longer exists'; end if;
  if w.owner is distinct from auth.uid() and not is_admin() then
    raise exception 'Only the member who posted this request can change it';
  end if;
  if p_done then
    update wanted set fulfilled_at = coalesce(fulfilled_at, now()) where id = p_id;
    -- offers still waiting are no longer needed (their suppliers get a notification)
    update supply_offers set status = 'declined' where wanted_id = p_id and status = 'offered';
  else
    update wanted set fulfilled_at = null where id = p_id;
  end if;
end $$;
revoke all on function set_wanted_fulfilled(bigint, boolean) from public;
grant execute on function set_wanted_fulfilled(bigint, boolean) to authenticated;

-- no new offers on a fulfilled request (same checks as update 9, plus this one)
create or replace function prepare_supply_offer() returns trigger
language plpgsql security definer set search_path = public as $$
declare w wanted;
begin
  select * into w from wanted where id = new.wanted_id;
  if not found then raise exception 'This request no longer exists'; end if;
  if w.fulfilled_at is not null then raise exception 'This request has already been fulfilled'; end if;
  if is_admin() then raise exception 'Admin accounts cannot supply materials'; end if;
  if is_suspended() then raise exception 'Your account is suspended, so you cannot supply materials'; end if;
  if w.owner = auth.uid() then raise exception 'You cannot supply your own request'; end if;
  new.supplier := auth.uid();
  new.requester := w.owner;
  new.wanted_title := w.title;
  new.status := 'offered';
  select name into new.supplier_name from profiles where id = auth.uid();
  return new;
end $$;
