-- The Knowledge Pack — رابط محادثة ماسنجر الأصلية (2026-12-29، منذ إصدار 2.3)
-- بطلب أحمد: «ضيف زر محادثة ماسنجر الأصلية وارفعهم». عملاء وارد صفحة
-- فيسبوك لا أرقام هواتف لهم، فقناة التواصل هي محادثة ماسنجر الأصلية في
-- وارد الصفحة (Meta Business Suite). يُحفظ رابط المحادثة على بطاقة العميل
-- ويفتحه زر «افتح محادثة ماسنجر» في التطبيق لأحمد ورمضان.
-- الصلاحيات: القراءة لأحمد ورمضان (سياسة قراءة العملاء القائمة). رمضان لا
-- يعدّل الرابط: trigger التحديث (0004) يمنع تغيير أي عمود غير الحالة وحالة
-- الوارد وموعد المتابعة، وtrigger الإدخال أدناه يصفّر الرابط في إضافات رمضان
-- (يضعه أحمد/المنظومة فقط). آمن لإعادة التشغيل. يتطلب 0002–0004 قبله.

alter table public.customers
  add column if not exists messenger_thread_url text default '';

-- منع تكرار نفس المحادثة على بطاقتين
create unique index if not exists customers_messenger_thread_url_uidx
  on public.customers(messenger_thread_url)
  where coalesce(messenger_thread_url,'') <> '';

-- trigger الإدخال: نفس قواعد 0004 + تصفير رابط المحادثة لإضافات رمضان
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
  -- حقول التأهيل/القرار ورابط المحادثة يملؤها أحمد أو المنظومة، لا إضافة رمضان
  new.evidence := ''; new.packaging_need := ''; new.packaging_type := '';
  new.confidence := ''; new.opportunity := ''; new.quality := '';
  new.verified_date := null; new.app_note := '';
  new.messenger_thread_url := '';
  return new;
end $$;
