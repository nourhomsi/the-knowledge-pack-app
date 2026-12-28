-- The Knowledge Pack — إضافة العميل (رمضان) بمراجعة أحمد (2026-12-28، منذ إصدار 1.7)
-- رمضان (client) يستطيع إضافة عميل جديد من التطبيق، لكن الإضافة تُحفظ دائمًا
-- بحالة 'Pending Review' (بانتظار مراجعة أحمد) ومصدر 'إضافة من رمضان'،
-- ولا تدخل بنود الإرسال ولا تُرسل لها رسائل قبل اعتماد أحمد.
-- أحمد (admin) يعتمدها فتصبح 'New Lead' أو يرفضها فتصبح 'Rejected':
-- المرفوضة تختفي من واجهة رمضان (RLS) ومن القوائم الفعالة، ويبقى سجل النشاط.
-- العميل لا يستطيع: إدخال حالة معتمدة، اعتماد إضافته بنفسه، تعديل/حذف أي عميل.
-- التقييد في RLS + triggers معًا. آمن لإعادة التشغيل. يتطلب 0002_roles.sql قبله.

-- 1) قراءة العميل: كل العملاء عدا المرفوضين من أحمد
drop policy if exists "client read customers" on public.customers;
create policy "client read customers" on public.customers
  for select to authenticated
  using (coalesce(status,'') <> 'Rejected');

-- 2) إدخال العميل: حالة الانتظار والمصدر الصحيح فقط
drop policy if exists "client add pending customer" on public.customers;
create policy "client add pending customer" on public.customers
  for insert to authenticated
  with check (not public.tkp_is_admin()
              and status = 'Pending Review'
              and source = 'إضافة من رمضان');

-- 3) trigger إدخال: نفس القيد حتى لو تغيرت السياسات، وتصفير حقول لا يملكها العميل
create or replace function public.tkp_guard_customer_insert() returns trigger
language plpgsql as $$
begin
  if public.tkp_is_admin() then return new; end if;
  if new.status is distinct from 'Pending Review'
     or new.source is distinct from 'إضافة من رمضان' then
    raise exception 'client may only add customers pending Ahmed review'
      using errcode = '42501';
  end if;
  -- حقول التأهيل/القرار يملؤها أحمد أو المنظومة، لا إضافة رمضان
  new.evidence := ''; new.packaging_need := ''; new.packaging_type := '';
  new.confidence := ''; new.opportunity := ''; new.quality := '';
  new.verified_date := null; new.app_note := '';
  return new;
end $$;

drop trigger if exists customers_client_insert_guard on public.customers;
create trigger customers_client_insert_guard before insert on public.customers
  for each row execute function public.tkp_guard_customer_insert();

-- 4) تشديد trigger التحديث: العميل لا يحرّك عميلًا بانتظار المراجعة أو مرفوضًا
--    إلى Contacted (اعتماد ذاتي مقنّع)؛ تعليم الإرسال يبقى كما في 0002.
create or replace function public.tkp_guard_customer_update() returns trigger
language plpgsql as $$
begin
  if public.tkp_is_admin() then return new; end if;
  if (to_jsonb(new) - 'status' - 'updated_at')
     is distinct from (to_jsonb(old) - 'status' - 'updated_at') then
    raise exception 'client may only change customer status' using errcode = '42501';
  end if;
  if new.status is distinct from old.status
     and not ((new.status = 'Contacted'
               and coalesce(old.status,'') not in ('Pending Review','Rejected'))
              or (old.status = 'Contacted' and new.status = 'Contact Approved')) then
    raise exception 'client status transition not allowed: % -> %', old.status, new.status
      using errcode = '42501';
  end if;
  return new;
end $$;
