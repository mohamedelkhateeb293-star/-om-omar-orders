-- نفّذ هذا الملف في Supabase SQL Editor.
create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  role text not null default 'customer' check (role in ('admin','customer'))
);
create or replace function public.is_admin()
returns boolean language sql stable security definer
set search_path = public
as $$ select exists(select 1 from public.profiles where id = auth.uid() and role = 'admin'); $$;

create table if not exists public.products (
 id uuid primary key default gen_random_uuid(),
 name text not null,
 description text default '',
 price numeric(10,2) not null check(price >= 0),
 available boolean not null default true,
 created_at timestamptz not null default now()
);
create table if not exists public.delivery_areas (
 id uuid primary key default gen_random_uuid(),
 name text not null,
 fee numeric(10,2) not null check(fee >= 0),
 active boolean not null default true
);
create table if not exists public.settings (
 id integer primary key check(id=1),
 whatsapp_number text not null default '201032171350'
);
insert into public.settings(id,whatsapp_number) values(1,'201032171350') on conflict(id) do nothing;
create table if not exists public.orders (
 id uuid primary key default gen_random_uuid(),
 customer_name text not null,
 customer_phone text not null,
 second_phone text,
 fulfillment text not null check(fulfillment in ('delivery','pickup')),
 area_name text,
 address text,
 notes text,
 items jsonb not null,
 subtotal numeric(10,2) not null,
 delivery_fee numeric(10,2) not null,
 total numeric(10,2) not null,
 status text not null default 'new',
 created_at timestamptz not null default now()
);

alter table public.profiles enable row level security;
alter table public.products enable row level security;
alter table public.delivery_areas enable row level security;
alter table public.settings enable row level security;
alter table public.orders enable row level security;

create policy "users read own profile" on public.profiles for select to authenticated using (id=auth.uid());
create policy "public read available products" on public.products for select using (available=true or public.is_admin());
create policy "admins manage products" on public.products for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "public read active areas" on public.delivery_areas for select using (active=true or public.is_admin());
create policy "admins manage areas" on public.delivery_areas for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "public read restaurant settings" on public.settings for select using (true);
create policy "admins manage settings" on public.settings for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "customers create orders" on public.orders for insert with check (true);
create policy "admins read orders" on public.orders for select to authenticated using (public.is_admin());
create policy "admins update orders" on public.orders for update to authenticated using (public.is_admin()) with check (public.is_admin());

-- بعد إنشاء مستخدم الإدارة من Authentication، نفّذ الأمر التالي مع استبدال UUID
-- بمعرّف المستخدم الحقيقي من Authentication > Users:
-- insert into public.profiles (id, role) values ('ADMIN-USER-UUID', 'admin');
