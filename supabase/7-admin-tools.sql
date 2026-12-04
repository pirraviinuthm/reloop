-- ReLoop update 7: admin tools.
--   * Admins moderate only: they cannot list materials, post requests or place orders.
--   * Members can report listings; admins review the reports.
--   * Admins can suspend and reactivate members.
--   * Admins can cancel an open order, which puts the material back on the marketplace.
-- Run once in Supabase > SQL Editor (new query), after 6-members-and-demo-accounts.sql.
-- Safe to run again. It does not replace your checkout function.

-- 1. Suspended members ---------------------------------------------------------
alter table profiles add column if not exists suspended boolean not null default false;

create or replace function is_suspended() returns boolean
language sql security definer stable set search_path = public as
$$ select coalesce((select suspended from profiles where id = auth.uid()), false) $$;

-- only admins can suspend or reactivate, and never another admin
create or replace function set_suspended(p_user uuid, p_flag boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'Only admins can do this'; end if;
  if exists (select 1 from profiles where id = p_user and role = 'admin') then
    raise exception 'Admin accounts cannot be suspended';
  end if;
  update profiles set suspended = p_flag where id = p_user;
end $$;
revoke all on function set_suspended(uuid, boolean) from public;
grant execute on function set_suspended(uuid, boolean) to authenticated;

-- 2. Only active members can create listings and wanted requests -----------------
drop policy if exists "listings: owner insert" on listings;
create policy "listings: owner insert" on listings for insert to authenticated
  with check (owner = auth.uid() and not is_admin() and not is_suspended());
drop policy if exists "wanted: owner insert" on wanted;
create policy "wanted: owner insert" on wanted for insert to authenticated
  with check (owner = auth.uid() and not is_admin() and not is_suspended());

-- 3. Only active members can place orders (checks every new order, however it is created)
create or replace function guard_new_order() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if is_admin() then raise exception 'Admin accounts cannot place orders'; end if;
  if is_suspended() then raise exception 'Your account is suspended, so you cannot place orders'; end if;
  if new.buyer_name is null then
    select name into new.buyer_name from profiles where id = coalesce(new.buyer, auth.uid());
  end if;
  return new;
end $$;
drop trigger if exists guard_new_order on orders;
create trigger guard_new_order before insert on orders
  for each row execute function guard_new_order();

-- 4. Member reports ------------------------------------------------------------
create table if not exists reports(
  id bigint generated always as identity primary key,
  listing_id bigint references listings(id) on delete set null,
  listing_title text,
  reporter uuid references auth.users(id) on delete set null default auth.uid(),
  reason text not null check (char_length(reason) between 3 and 60),
  details text check (details is null or char_length(details) <= 500),
  status text not null default 'open' check (status in ('open', 'dismissed', 'removed')),
  created_at timestamptz not null default now(),
  resolved_at timestamptz);
-- one open report per member per listing
create unique index if not exists reports_one_open on reports(listing_id, reporter) where status = 'open';

alter table reports enable row level security;
drop policy if exists "reports: members create" on reports;
drop policy if exists "reports: own or admin read" on reports;
drop policy if exists "reports: admin update" on reports;
drop policy if exists "reports: admin delete" on reports;
create policy "reports: members create" on reports for insert to authenticated
  with check (reporter = auth.uid() and not is_admin());
create policy "reports: own or admin read" on reports for select to authenticated
  using (reporter = auth.uid() or is_admin());
create policy "reports: admin update" on reports for update to authenticated using (is_admin());
create policy "reports: admin delete" on reports for delete to authenticated using (is_admin());
grant select, insert, update, delete on reports to authenticated;

-- 5. Admins can cancel open orders and return the stock ---------------------------
alter table orders drop constraint if exists orders_status_check;
alter table orders add constraint orders_status_check
  check (status in ('Pending Pickup', 'Ready for Pickup', 'Completed', 'Cancelled'));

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
    if lid is null then  -- older orders do not store the listing id: match by title, category and seller
      select id into lid from listings
       where title = it->>'t' and category = it->>'c' and owner = any(o.seller_ids)
       order by created_at desc limit 1;
    end if;
    if lid is not null then update listings set kg = kg + (it->>'qty')::numeric where id = lid; end if;
  end loop;
  update orders set status = 'Cancelled' where id = o.id;
end $$;
revoke all on function admin_cancel_order(text) from public;
grant execute on function admin_cancel_order(text) to authenticated;

-- Check: should show your two admins and every member as not suspended.
select p.name, p.role, p.suspended from profiles p order by p.role, p.name;
