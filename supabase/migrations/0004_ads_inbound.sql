-- The Knowledge Pack — تبويب «وارد الإعلانات» (2026-12-29، منذ إصدار 2.1)
-- محادثات حملة فيسبوك (واتساب/ماسنجر) تُدخل يدويًا بسرعة من التطبيق لأن
-- رسائل الصفحة/واتساب لا تُقرأ آليًا. كل وارد بطاقة عميل في جدول customers
-- نفسه بمصدر واضح وحالة متابعة خاصة بالوارد.
-- الصلاحيات: أحمد (admin) كامل. رمضان (client) يضيف واردًا ويحدّث حالة
-- الوارد وموعد متابعته فقط؛ لا يحرر/يحذف عملاء قائمين ولا يعتمد بنودًا.
-- إضافة رمضان العادية بانتظار مراجعة أحمد (0003) تبقى كما هي.
-- التقييد في RLS + triggers معًا. آمن لإعادة التشغيل. يتطلب 0002 و0003 قبله.

-- 1) أعمدة الوارد على جدول العملاء
alter table public.customers
  add column if not exists inbound_channel text,
  add column if not exists inquiry text default '',
  add column if not exists inbound_status text,
  add column if not exists inbound_at timestamptz;

alter table public.customers drop constraint if exists customers_inbound_channel_check;
alter table public.customers add constraint customers_inbound_channel_check
  check (inbound_channel is null or inbound_channel in ('whatsapp','messenger'));

alter table public.customers drop constraint if exists customers_inbound_status_check;
alter table public.customers add constraint customers_inbound_status_check
  check (inbound_status is null or inbound_status in
    ('new','needs_reply','replied','interested','quote_requested','closed'));

create index if not exists customers_inbound_idx
  on public.customers(inbound_channel, inbound_status, next_follow_up);

-- 2) سياسة إدخال العميل: إضافة بانتظار المراجعة (0003) أو وارد إعلانات صحيح
drop policy if exists "client add pending customer" on public.customers;
create policy "client add pending customer" on public.customers
  for insert to authenticated
  with check (
    not public.tkp_is_admin()
    and (
      (status = 'Pending Review' and source = 'إضافة من رمضان'
       and inbound_channel is null)
      or
      (status = 'New Lead'
       and inbound_channel in ('whatsapp','messenger')
       and source = case inbound_channel
                      when 'whatsapp' then 'وارد إعلانات – واتساب'
                      else 'وارد إعلانات – ماسنجر' end
       and inbound_status in ('new','needs_reply','replied','interested','quote_requested','closed')
       and (inbound_channel <> 'whatsapp' or coalesce(phone,'') <> ''))
    )
  );

-- 3) trigger الإدخال: نفس القيد حتى لو تغيرت السياسات، وتصفير حقول التأهيل
create or replace function public.tkp_guard_customer_insert() returns trigger
language plpgsql as $$
begin
  if public.tkp_is_admin() then
    if new.inbound_channel is not null and new.inbound_at is null then
      new.inbound_at := now();
    end if;
    return new;
  end if;
  if new.inbound_channel is not null then
    if new.inbound_channel not in ('whatsapp','messenger')
       or new.status is distinct from 'New Lead'
       or new.source is distinct from (case new.inbound_channel
             when 'whatsapp' then 'وارد إعلانات – واتساب'
             else 'وارد إعلانات – ماسنجر' end)
       or new.inbound_status not in ('new','needs_reply','replied','interested','quote_requested','closed')
       or (new.inbound_channel = 'whatsapp' and coalesce(new.phone,'') = '') then
      raise exception 'client may only add valid ads-inbound customers'
        using errcode = '42501';
    end if;
    new.inbound_at := coalesce(new.inbound_at, now());
  elsif new.status is distinct from 'Pending Review'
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

-- 4) trigger التحديث: العميل يغيّر حالة العميل بانتقالات تعليم الإرسال فقط،
--    وحالة الوارد وموعد المتابعة لصفوف الوارد فقط. لا أي عمود آخر.
create or replace function public.tkp_guard_customer_update() returns trigger
language plpgsql as $$
begin
  if public.tkp_is_admin() then return new; end if;
  if (to_jsonb(new) - 'status' - 'inbound_status' - 'next_follow_up' - 'updated_at')
     is distinct from (to_jsonb(old) - 'status' - 'inbound_status' - 'next_follow_up' - 'updated_at') then
    raise exception 'client may only change customer status / inbound status / follow-up'
      using errcode = '42501';
  end if;
  if (new.inbound_status is distinct from old.inbound_status
      or new.next_follow_up is distinct from old.next_follow_up)
     and old.inbound_channel is null then
    raise exception 'client may only update follow-up on ads-inbound customers'
      using errcode = '42501';
  end if;
  if new.inbound_status is not null
     and new.inbound_status not in ('new','needs_reply','replied','interested','quote_requested','closed') then
    raise exception 'invalid inbound status: %', new.inbound_status
      using errcode = '42501';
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
