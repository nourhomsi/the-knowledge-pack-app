-- The Knowledge Pack — رد جاهز للمراجعة والنسخ + بنود إرسال ماسنجر
-- (2026-12-29، منذ إصدار 2.4)
-- بطلب أحمد: «خلي الردود دة تظهر لرمضان قبل ما يضغط زر إرسال ماسنجر»
-- و«يستطيع تعديلها بما يناسب شغله»، وإصلاح «زر إنشاء رسالة واعتماد
-- للإرسال لا يعمل».
-- 1) customers.prepared_reply: نص رد جاهز يظهر في بطاقة وارد الإعلانات
--    وملف العميل قبل زر «افتح محادثة ماسنجر»، قابل للتحرير والنسخ.
--    القراءة لأحمد ورمضان؛ رمضان يعدّل هذا الحقل فقط (لعملاء الوارد)
--    ويحفظه فيبقى ظاهرًا له ولأحمد. التعديل/الحفظ ليس اعتمادًا ولا إرسالًا،
--    والردود المزروعة لم يعتمدها أحمد للإرسال بعد.
-- 2) items.channel يقبل 'messenger': سبب عطل زر إنشاء الرسالة أن عملاء
--    وارد ماسنجر بلا هاتف/بريد، فكان النموذج يقف عند «لا وجهة إرسال»
--    والقنوات المسموحة واتساب/بريد فقط. الآن قناة ماسنجر بوجهة هي رابط
--    المحادثة الأصلية، فيُنشأ البند ويُعتمد وينزل في صفحة الإرسال.
-- آمن لإعادة التشغيل. يتطلب 0002–0005 قبله.

alter table public.customers
  add column if not exists prepared_reply text default '';

alter table public.items drop constraint if exists items_channel_check;
alter table public.items add constraint items_channel_check
  check (channel in ('whatsapp','email','messenger'));

-- trigger الإدخال: نفس قواعد 0005 + تصفير الرد الجاهز في إضافات رمضان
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
  -- حقول التأهيل/القرار ورابط المحادثة والرد الجاهز يملؤها أحمد أو المنظومة
  new.evidence := ''; new.packaging_need := ''; new.packaging_type := '';
  new.confidence := ''; new.opportunity := ''; new.quality := '';
  new.verified_date := null; new.app_note := '';
  new.messenger_thread_url := '';
  new.prepared_reply := '';
  return new;
end $$;

-- trigger التحديث: رمضان يغيّر الحالة وحالة الوارد وموعد المتابعة
-- ونص الرد الجاهز (لعملاء الوارد فقط) — لا أي عمود آخر.
create or replace function public.tkp_guard_customer_update() returns trigger
language plpgsql as $$
begin
  if public.tkp_is_admin() then return new; end if;
  if (to_jsonb(new) - 'status' - 'inbound_status' - 'next_follow_up'
        - 'prepared_reply' - 'updated_at')
     is distinct from (to_jsonb(old) - 'status' - 'inbound_status'
        - 'next_follow_up' - 'prepared_reply' - 'updated_at') then
    raise exception 'client may only change customer status / inbound status / follow-up / prepared reply'
      using errcode = '42501';
  end if;
  if (new.inbound_status is distinct from old.inbound_status
      or new.next_follow_up is distinct from old.next_follow_up
      or new.prepared_reply is distinct from old.prepared_reply)
     and old.inbound_channel is null then
    raise exception 'client may only update follow-up / prepared reply on ads-inbound customers'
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
