
-- أم عمر للأكل البيتي
-- Supabase Database Schema

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- 1. Profiles
CREATE TABLE IF NOT EXISTS public.profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  role TEXT NOT NULL DEFAULT 'customer'
    CHECK (role IN ('admin', 'customer'))
);

CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS BOOLEAN
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.profiles
    WHERE id = auth.uid()
      AND role = 'admin'
  );
$$;

-- 2. Products
CREATE TABLE IF NOT EXISTS public.products (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  description TEXT DEFAULT '',
  price NUMERIC(10,2) NOT NULL CHECK (price >= 0),
  available BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.products
ADD COLUMN IF NOT EXISTS available BOOLEAN NOT NULL DEFAULT TRUE;

-- 3. Delivery Areas
CREATE TABLE IF NOT EXISTS public.delivery_areas (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  fee NUMERIC(10,2) NOT NULL DEFAULT 0 CHECK (fee >= 0),
  active BOOLEAN NOT NULL DEFAULT TRUE
);

ALTER TABLE public.delivery_areas
ADD COLUMN IF NOT EXISTS active BOOLEAN NOT NULL DEFAULT TRUE;

ALTER TABLE public.delivery_areas
ADD COLUMN IF NOT EXISTS fee NUMERIC(10,2) NOT NULL DEFAULT 0;

-- 4. Restaurant Settings
CREATE TABLE IF NOT EXISTS public.settings (
  id INTEGER PRIMARY KEY CHECK (id = 1),
  whatsapp_number TEXT NOT NULL DEFAULT '201032171350'
);

INSERT INTO public.settings (id, whatsapp_number)
VALUES (1, '201032171350')
ON CONFLICT (id) DO NOTHING;

-- 5. Orders
CREATE TABLE IF NOT EXISTS public.orders (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  customer_name TEXT NOT NULL,
  customer_phone TEXT NOT NULL,
  second_phone TEXT,
  delivery_area_id UUID,
  order_type TEXT,
  payment_method TEXT DEFAULT 'cash',
  fulfillment TEXT NOT NULL DEFAULT 'delivery'
    CHECK (fulfillment IN ('delivery', 'pickup')),
  area_name TEXT,
  address TEXT,
  notes TEXT,
  items JSONB NOT NULL DEFAULT '[]'::jsonb,
  subtotal NUMERIC(10,2) NOT NULL DEFAULT 0,
  delivery_fee NUMERIC(10,2) NOT NULL DEFAULT 0,
  total NUMERIC(10,2) NOT NULL DEFAULT 0,
  status TEXT NOT NULL DEFAULT 'new',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.orders
ADD COLUMN IF NOT EXISTS second_phone TEXT,
ADD COLUMN IF NOT EXISTS delivery_area_id UUID,
ADD COLUMN IF NOT EXISTS order_type TEXT,
ADD COLUMN IF NOT EXISTS payment_method TEXT DEFAULT 'cash',
ADD COLUMN IF NOT EXISTS fulfillment TEXT DEFAULT 'delivery',
ADD COLUMN IF NOT EXISTS area_name TEXT,
ADD COLUMN IF NOT EXISTS items JSONB DEFAULT '[]'::jsonb,
ADD COLUMN IF NOT EXISTS subtotal NUMERIC(10,2) DEFAULT 0,
ADD COLUMN IF NOT EXISTS delivery_fee NUMERIC(10,2) DEFAULT 0,
ADD COLUMN IF NOT EXISTS total NUMERIC(10,2) DEFAULT 0,
ADD COLUMN IF NOT EXISTS status TEXT DEFAULT 'new';

-- 6. Enable Row Level Security
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.delivery_areas ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.orders ENABLE ROW LEVEL SECURITY;

-- 7. Policies: Profiles
DROP POLICY IF EXISTS "users read own profile" ON public.profiles;

CREATE POLICY "users read own profile"
ON public.profiles
FOR SELECT
TO authenticated
USING (id = auth.uid());

-- 8. Policies: Products
DROP POLICY IF EXISTS "public read available products" ON public.products;
DROP POLICY IF EXISTS "admins manage products" ON public.products;

CREATE POLICY "public read available products"
ON public.products
FOR SELECT
USING (available = TRUE OR public.is_admin());

CREATE POLICY "admins manage products"
ON public.products
FOR ALL
TO authenticated
USING (public.is_admin())
WITH CHECK (public.is_admin());

-- 9. Policies: Delivery Areas
DROP POLICY IF EXISTS "public read active areas" ON public.delivery_areas;
DROP POLICY IF EXISTS "admins manage areas" ON public.delivery_areas;

CREATE POLICY "public read active areas"
ON public.delivery_areas
FOR SELECT
USING (active = TRUE OR public.is_admin());

CREATE POLICY "admins manage areas"
ON public.delivery_areas
FOR ALL
TO authenticated
USING (public.is_admin())
WITH CHECK (public.is_admin());

-- 10. Policies: Settings
DROP POLICY IF EXISTS "public read restaurant settings" ON public.settings;
DROP POLICY IF EXISTS "admins manage settings" ON public.settings;

CREATE POLICY "public read restaurant settings"
ON public.settings
FOR SELECT
USING (TRUE);

CREATE POLICY "admins manage settings"
ON public.settings
FOR ALL
TO authenticated
USING (public.is_admin())
WITH CHECK (public.is_admin());

-- 11. Policies: Orders
DROP POLICY IF EXISTS "customers create orders" ON public.orders;
DROP POLICY IF EXISTS "admins read orders" ON public.orders;
DROP POLICY IF EXISTS "admins update orders" ON public.orders;

CREATE POLICY "customers create orders"
ON public.orders
FOR INSERT
TO anon, authenticated
WITH CHECK (TRUE);

CREATE POLICY "admins read orders"
ON public.orders
FOR SELECT
TO authenticated
USING (public.is_admin());

CREATE POLICY "admins update orders"
ON public.orders
FOR UPDATE
TO authenticated
USING (public.is_admin())
WITH CHECK (public.is_admin());

-- 12. Permissions
GRANT SELECT ON public.products TO anon, authenticated;
GRANT SELECT ON public.delivery_areas TO anon, authenticated;
GRANT SELECT ON public.settings TO anon, authenticated;
GRANT INSERT ON public.orders TO anon, authenticated;

-- 13. Refresh API schema
NOTIFY pgrst, 'reload schema';
