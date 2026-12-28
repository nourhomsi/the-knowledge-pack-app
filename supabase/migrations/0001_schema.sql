-- The Knowledge Pack — مخطط Supabase
-- الجداول: customers (العملاء) / items (بنود الاعتماد والإرسال) / activity (سجل النشاط)
-- الأمان: Row Level Security مفعّلة؛ لا وصول إلا لمستخدم مسجل الدخول (أحمد والعميل).
-- مفتاح anon/publishable وحده لا يكفي لقراءة أي بيانات دون تسجيل دخول.

create table if not exists public.customers (
  lead_id         text primary key,
  name            text not null,
  category        text default '',
  products        text default '',
  governorate     text default '',
  city            text default '',
  website         text default '',
  facebook        text default '',
  instagram       text default '',
  linkedin        text default '',
  phone           text default '',
  email           text default '',
  contact_person  text default '',
  source          text default '',
  evidence        text default '',
  packaging_need  text default '',
  packaging_type  text default '',
  priority        text default 'C' check (priority in ('A','B','C')),
  confidence      text default '',
  status          text default 'New Lead',
  notes           text default '',
  opportunity     text default '',
  quality         text default '',
  verified_date   date,
  app_note        text default '',
  next_follow_up  date,
  updated_at      timestamptz not null default now()
);

create table if not exists public.items (
  item_key      text primary key,          -- رقم البند كنص، أو lead-<Lead ID> للبنود غير المرقمة
  item_number   integer,
  lead_id       text references public.customers(lead_id) on delete set null,
  customer_name text not null,
  category      text default '',
  governorate   text default '',
  priority      text default 'C',
  channel       text not null check (channel in ('whatsapp','email')),
  destination   text default '',
  subject       text default '',
  message       text default '',
  condition     text default '',
  state         text not null default 'conditional'
                check (state in ('approved','conditional','blocked','sent','rejected')),
  sent_at       timestamptz,
  updated_at    timestamptz not null default now()
);

create table if not exists public.activity (
  id          bigint generated always as identity primary key,
  client_id   text unique,                 -- معرف من جهاز العميل لمنع التكرار عند إعادة المزامنة
  text        text not null,
  item_number integer,
  lead_id     text,
  actor       text default '',             -- بريد من نفّذ الإجراء إن توفر
  created_at  timestamptz not null default now()
);

create index if not exists items_state_idx on public.items(state);
create index if not exists items_lead_idx on public.items(lead_id);
create index if not exists customers_status_idx on public.customers(status);
create index if not exists activity_created_idx on public.activity(created_at desc);

-- updated_at تلقائيًا عند أي تعديل من الخادم
create or replace function public.touch_updated_at() returns trigger
language plpgsql as $$
begin
  if new.updated_at is null or new.updated_at <= old.updated_at then
    new.updated_at := now();
  end if;
  return new;
end $$;

drop trigger if exists customers_touch on public.customers;
create trigger customers_touch before update on public.customers
  for each row execute function public.touch_updated_at();
drop trigger if exists items_touch on public.items;
create trigger items_touch before update on public.items
  for each row execute function public.touch_updated_at();

-- Row Level Security: مستخدم مسجل الدخول فقط (حساب أحمد وحساب العميل)، لا وصول مجهول
alter table public.customers enable row level security;
alter table public.items     enable row level security;
alter table public.activity  enable row level security;

drop policy if exists "authenticated full access" on public.customers;
create policy "authenticated full access" on public.customers
  for all to authenticated using (true) with check (true);

drop policy if exists "authenticated full access" on public.items;
create policy "authenticated full access" on public.items
  for all to authenticated using (true) with check (true);

drop policy if exists "authenticated full access" on public.activity;
create policy "authenticated full access" on public.activity
  for all to authenticated using (true) with check (true);

-- صلاحيات الجداول نفسها: سياسات RLS لا تكفي وحدها؛ دون GRANT يرفض PostgREST
-- كل طلب بـ42501 permission denied حتى للمستخدم المسجل. لا صلاحيات لـanon إطلاقًا.
grant select, insert, update, delete on public.customers, public.items, public.activity to authenticated;
grant select, insert, update, delete on public.customers, public.items, public.activity to service_role;
grant usage, select on all sequences in schema public to authenticated, service_role;
