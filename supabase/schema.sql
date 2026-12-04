-- Buku Kas Harian: skema buku kas bersama (Supabase / Postgres)
-- Jalankan sekali di SQL Editor. Aman dijalankan ulang.

create extension if not exists pgcrypto;

-- ---------- tabel ----------
create table if not exists public.books (
  id          uuid primary key default gen_random_uuid(),
  name        text not null default 'Buku Kas Keluarga' check (char_length(name) between 1 and 60),
  invite_code text not null unique default upper(substr(encode(gen_random_bytes(6), 'hex'), 1, 8)),
  custom      jsonb not null default '{"exp":[],"inc":[]}'::jsonb,
  created_by  uuid not null default auth.uid() references auth.users(id) on delete cascade,
  created_at  timestamptz not null default now()
);

create table if not exists public.members (
  book_id      uuid not null references public.books(id) on delete cascade,
  user_id      uuid not null references auth.users(id) on delete cascade,
  display_name text not null check (char_length(display_name) between 1 and 30),
  joined_at    timestamptz not null default now(),
  primary key (book_id, user_id)
);

create table if not exists public.transactions (
  id         text primary key check (char_length(id) between 4 and 40),
  book_id    uuid not null references public.books(id) on delete cascade,
  t          text not null check (t in ('inc','exp','trf')),
  a          bigint not null check (a > 0 and a < 10000000000000),
  c          text not null default 'Lainnya' check (char_length(c) <= 40),
  n          text not null default '' check (char_length(n) <= 120),
  d          date not null,
  acc        text not null check (acc in ('cash','bank','qris')),
  to_acc     text check (to_acc in ('cash','bank','qris')),
  ts         bigint not null,
  created_by uuid not null default auth.uid() references auth.users(id),
  deleted    boolean not null default false,
  updated_at timestamptz not null default now()
);
create index if not exists transactions_book_updated on public.transactions (book_id, updated_at);

-- updated_at selalu dari server; pencatat dan buku tidak bisa diubah setelah dibuat
create or replace function public.tx_guard() returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  if tg_op = 'UPDATE' then
    new.created_by := old.created_by;
    new.book_id    := old.book_id;
  elsif auth.uid() is not null then
    new.created_by := auth.uid();
  end if;
  return new;
end $$;
drop trigger if exists trg_tx_guard on public.transactions;
create trigger trg_tx_guard before insert or update on public.transactions
  for each row execute function public.tx_guard();

-- ---------- akses ----------
create or replace function public.is_member(b uuid) returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from public.members where book_id = b and user_id = auth.uid());
$$;

alter table public.books        enable row level security;
alter table public.members      enable row level security;
alter table public.transactions enable row level security;

drop policy if exists books_select on public.books;
drop policy if exists books_update on public.books;
create policy books_select on public.books for select to authenticated using (public.is_member(id));
create policy books_update on public.books for update to authenticated using (public.is_member(id)) with check (public.is_member(id));

drop policy if exists members_select on public.members;
drop policy if exists members_update_self on public.members;
drop policy if exists members_delete_self on public.members;
create policy members_select on public.members for select to authenticated using (public.is_member(book_id));
create policy members_update_self on public.members for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy members_delete_self on public.members for delete to authenticated using (user_id = auth.uid());

drop policy if exists tx_select on public.transactions;
drop policy if exists tx_insert on public.transactions;
drop policy if exists tx_update on public.transactions;
create policy tx_select on public.transactions for select to authenticated using (public.is_member(book_id));
-- semua anggota bisa melihat; hanya pencatatnya yang bisa menambah/mengubah/menghapus catatannya sendiri
create policy tx_insert on public.transactions for insert to authenticated with check (public.is_member(book_id) and created_by = auth.uid());
create policy tx_update on public.transactions for update to authenticated using (public.is_member(book_id) and created_by = auth.uid()) with check (public.is_member(book_id) and created_by = auth.uid());

revoke all on public.books, public.members, public.transactions from anon;
grant select, update on public.books to authenticated;
grant select, update, delete on public.members to authenticated;
grant select, insert, update on public.transactions to authenticated;

-- ---------- buat / gabung buku ----------
create or replace function public.create_book(p_name text, p_display text) returns public.books
language plpgsql security definer set search_path = public as $$
declare b public.books;
begin
  if auth.uid() is null then raise exception 'Belum masuk'; end if;
  insert into public.books (name, created_by)
    values (left(coalesce(nullif(trim(p_name), ''), 'Buku Kas Keluarga'), 60), auth.uid())
    returning * into b;
  insert into public.members (book_id, user_id, display_name)
    values (b.id, auth.uid(), left(coalesce(nullif(trim(p_display), ''), 'Saya'), 30));
  return b;
end $$;

create or replace function public.join_book(p_code text, p_display text) returns uuid
language plpgsql security definer set search_path = public as $$
declare bid uuid;
begin
  if auth.uid() is null then raise exception 'Belum masuk'; end if;
  select id into bid from public.books where invite_code = upper(trim(p_code));
  if bid is null then raise exception 'Kode undangan tidak ditemukan'; end if;
  insert into public.members (book_id, user_id, display_name)
    values (bid, auth.uid(), left(coalesce(nullif(trim(p_display), ''), 'Anggota'), 30))
    on conflict (book_id, user_id) do update set display_name = excluded.display_name;
  return bid;
end $$;

revoke all on function public.create_book(text, text) from public, anon;
revoke all on function public.join_book(text, text)   from public, anon;
revoke all on function public.is_member(uuid)         from public, anon;
grant execute on function public.create_book(text, text) to authenticated;
grant execute on function public.join_book(text, text)   to authenticated;
grant execute on function public.is_member(uuid)         to authenticated;

-- ---------- realtime ----------
do $$
begin
  begin alter publication supabase_realtime add table public.transactions; exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.members;      exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.books;        exception when duplicate_object then null; end;
end $$;
