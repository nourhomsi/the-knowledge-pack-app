-- The Knowledge Pack — أدوار وصلاحيات (2026-12-28)
-- أحمد (saied.ibrahim8@gmail.com) = admin: صلاحيات كاملة.
-- رمضان (ramadanelpop638@gmail.com) = client: إرسال + عرض العملاء دون تعديل.
--   * يقرأ العملاء كلهم، ويقرأ البنود المعتمدة/المُرسلة فقط (لا مشروطة/محظورة/مرفوضة).
--   * يحدّث تعليم الإرسال فقط: items.state بين approved وsent مع sent_at،
--     وحالة العميل إلى Contacted عند التعليم أو رجوعها Contact Approved عند التراجع.
--   * يدخل سجل نشاط. لا إدخال/حذف عملاء أو بنود، ولا تعديل أي عمود آخر.
-- أي حساب مسجل بلا دور معروف يُعامل client (أقل صلاحية) احتياطًا.
-- التقييد في RLS + triggers معًا (لا إخفاء أزرار فقط). آمن لإعادة التشغيل.
-- ملحوظة: الدور يدخل JWT عند تسجيل دخول/تجديد جلسة جديد؛ الجلسة القديمة
-- بلا دور تُعامل client حتى تُجدَّد.

-- 1) ضبط الأدوار في app_metadata — أحمد admin أولًا قبل أي تقييد
update auth.users
   set raw_app_meta_data = coalesce(raw_app_meta_data,'{}'::jsonb) || '{"role":"admin"}'::jsonb
 where email = 'saied.ibrahim8@gmail.com';

update auth.users
   set raw_app_meta_data = coalesce(raw_app_meta_data,'{}'::jsonb) || '{"role":"client"}'::jsonb
 where email = 'ramadanelpop638@gmail.com';

-- 2) دوال الدور (SECURITY INVOKER حتى تقرأ JWT الطلب الحالي)
create or replace function public.tkp_role() returns text
language sql stable as $$
  select coalesce(nullif(auth.jwt() -> 'app_metadata' ->> 'role',''), 'client')
$$;

create or replace function public.tkp_is_admin() returns boolean
language sql stable as $$
  select current_user in ('postgres','supabase_admin','service_role')
      or coalesce(auth.jwt() ->> 'role','') = 'service_role'
      or public.tkp_role() = 'admin'
$$;

-- 3) سياسات RLS حسب الدور
drop policy if exists "authenticated full access" on public.customers;
drop policy if exists "admin full access" on public.customers;
drop policy if exists "client read customers" on public.customers;
drop policy if exists "client update customer status" on public.customers;
create policy "admin full access" on public.customers
  for all to authenticated
  using (public.tkp_is_admin()) with check (public.tkp_is_admin());
create policy "client read customers" on public.customers
  for select to authenticated using (true);
create policy "client update customer status" on public.customers
  for update to authenticated using (true) with check (true);

drop policy if exists "authenticated full access" on public.items;
drop policy if exists "admin full access" on public.items;
drop policy if exists "client read sendable items" on public.items;
drop policy if exists "client mark sent" on public.items;
create policy "admin full access" on public.items
  for all to authenticated
  using (public.tkp_is_admin()) with check (public.tkp_is_admin());
create policy "client read sendable items" on public.items
  for select to authenticated using (state in ('approved','sent'));
create policy "client mark sent" on public.items
  for update to authenticated
  using (state in ('approved','sent'))
  with check (state in ('approved','sent'));

drop policy if exists "authenticated full access" on public.activity;
drop policy if exists "admin full access" on public.activity;
drop policy if exists "client insert activity" on public.activity;
drop policy if exists "client read activity" on public.activity;
create policy "admin full access" on public.activity
  for all to authenticated
  using (public.tkp_is_admin()) with check (public.tkp_is_admin());
create policy "client insert activity" on public.activity
  for insert to authenticated with check (true);
create policy "client read activity" on public.activity
  for select to authenticated using (true);

-- 4) triggers: العميل لا يغيّر إلا الحقول المسموحة وبالانتقالات المسموحة
create or replace function public.tkp_guard_customer_update() returns trigger
language plpgsql as $$
begin
  if public.tkp_is_admin() then return new; end if;
  if (to_jsonb(new) - 'status' - 'updated_at')
     is distinct from (to_jsonb(old) - 'status' - 'updated_at') then
    raise exception 'client may only change customer status' using errcode = '42501';
  end if;
  if new.status is distinct from old.status
     and not (new.status = 'Contacted'
              or (old.status = 'Contacted' and new.status = 'Contact Approved')) then
    raise exception 'client status transition not allowed: % -> %', old.status, new.status
      using errcode = '42501';
  end if;
  return new;
end $$;

drop trigger if exists customers_client_guard on public.customers;
create trigger customers_client_guard before update on public.customers
  for each row execute function public.tkp_guard_customer_update();

create or replace function public.tkp_guard_item_update() returns trigger
language plpgsql as $$
begin
  if public.tkp_is_admin() then return new; end if;
  if (to_jsonb(new) - 'state' - 'sent_at' - 'updated_at')
     is distinct from (to_jsonb(old) - 'state' - 'sent_at' - 'updated_at') then
    raise exception 'client may only change item state/sent_at' using errcode = '42501';
  end if;
  if not ((old.state = 'approved' and new.state = 'sent' and new.sent_at is not null)
       or (old.state = 'sent' and new.state = 'approved' and new.sent_at is null)
       or (old.state = new.state and old.state in ('approved','sent'))) then
    raise exception 'client item transition not allowed: % -> %', old.state, new.state
      using errcode = '42501';
  end if;
  return new;
end $$;

drop trigger if exists items_client_guard on public.items;
create trigger items_client_guard before update on public.items
  for each row execute function public.tkp_guard_item_update();
