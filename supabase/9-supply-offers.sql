-- ReLoop update 9: "I can supply this" on the Wanted board.
--   * A member offers to supply a wanted request: how much, where and when to pick it up, and a note.
--   * The member who posted the request is notified and told where to pick it up.
--   * When the requester marks it collected (or declines), the supplier is notified.
-- Run once in Supabase > SQL Editor (new query), after 8-admin-notifications.sql. Safe to run again.

create table if not exists supply_offers(
  id bigint generated always as identity primary key,
  wanted_id bigint references wanted(id) on delete cascade,
  wanted_title text,
  requester uuid references auth.users(id) on delete cascade,
  supplier uuid references auth.users(id) on delete cascade default auth.uid(),
  supplier_name text,
  kg numeric not null check (kg > 0),
  place text not null check (char_length(place) between 2 and 120),
  pickup_time text check (pickup_time is null or char_length(pickup_time) <= 80),
  note text check (note is null or char_length(note) <= 300),
  status text not null default 'offered' check (status in ('offered', 'collected', 'declined')),
  created_at timestamptz not null default now());
-- one open offer per member per request
create unique index if not exists supply_offers_one_open on supply_offers(wanted_id, supplier) where status = 'offered';

-- fill in the request details and check the offer before it is saved
create or replace function prepare_supply_offer() returns trigger
language plpgsql security definer set search_path = public as $$
declare w wanted;
begin
  select * into w from wanted where id = new.wanted_id;
  if not found then raise exception 'This request no longer exists'; end if;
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
drop trigger if exists prepare_supply_offer on supply_offers;
create trigger prepare_supply_offer before insert on supply_offers
  for each row execute function prepare_supply_offer();

alter table supply_offers enable row level security;
drop policy if exists "offers: members create" on supply_offers;
drop policy if exists "offers: parties read" on supply_offers;
drop policy if exists "offers: requester update" on supply_offers;
drop policy if exists "offers: supplier or admin delete" on supply_offers;
create policy "offers: members create" on supply_offers for insert to authenticated
  with check (supplier = auth.uid());
create policy "offers: parties read" on supply_offers for select to authenticated
  using (supplier = auth.uid() or requester = auth.uid() or is_admin());
create policy "offers: requester update" on supply_offers for update to authenticated
  using (requester = auth.uid()) with check (requester = auth.uid());
create policy "offers: supplier or admin delete" on supply_offers for delete to authenticated
  using (supplier = auth.uid() or is_admin());
grant select, insert, update, delete on supply_offers to authenticated;

-- new offer -> the requester: where and when to pick it up
create or replace function notify_supply_offer() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  begin
    insert into notifications(user_id, title, body, link)
    values (new.requester,
            coalesce(new.supplier_name, 'A member') || ' can supply ' || coalesce(new.wanted_title, 'your request'),
            new.kg || ' kg is ready for you. Pick it up at ' || new.place
              || coalesce(', ' || nullif(new.pickup_time, ''), '') || '.'
              || coalesce(' Note: "' || nullif(new.note, '') || '"', ''),
            'wanted');
  exception when others then null;
  end;
  return new;
end $$;
drop trigger if exists notify_supply_offer on supply_offers;
create trigger notify_supply_offer after insert on supply_offers
  for each row execute function notify_supply_offer();

-- requester marks it collected or declines -> the supplier
create or replace function notify_supply_answer() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if old.status = 'offered' and new.status <> 'offered' then
    begin
      insert into notifications(user_id, title, body, link)
      values (new.supplier,
              case when new.status = 'collected' then 'Your material was collected'
                   else 'Your offer was declined' end,
              case when new.status = 'collected'
                   then 'Thanks! ' || new.kg || ' kg for "' || coalesce(new.wanted_title, 'a request') || '" got a second life instead of going to waste.'
                   else 'The member no longer needs your ' || new.kg || ' kg for "' || coalesce(new.wanted_title, 'their request') || '".' end,
              'wanted');
    exception when others then null;
    end;
  end if;
  return new;
end $$;
drop trigger if exists notify_supply_answer on supply_offers;
create trigger notify_supply_answer after update on supply_offers
  for each row execute function notify_supply_answer();

-- let members actually delete their own notifications (the policy above needs this permission too)
grant delete on public.notifications to authenticated;
