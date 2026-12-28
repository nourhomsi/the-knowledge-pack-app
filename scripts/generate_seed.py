#!/usr/bin/env python3
"""توليد supabase/seed.sql من app/assets/www/data.json (البيانات الحقيقية).

الـseed آمن لإعادة التشغيل: عند التعارض تُحدَّث الحقول الوصفية فقط،
وتُحفظ حالة العميل/البند وموعد الإرسال كما هي على الخادم حتى لا تضيع تعديلات العميل.
"""
import json
import pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
data = json.loads((ROOT / "app/assets/www/data.json").read_text(encoding="utf-8"))


def q(v):
    if v is None or v == "":
        return "null" if v is None else "''"
    return "'" + str(v).replace("'", "''") + "'"


def qdate(v):
    return q(v) if v else "null"


CUST_COLS = ["lead_id", "name", "category", "products", "governorate", "city", "website",
             "facebook", "instagram", "linkedin", "phone", "email", "contact_person",
             "source", "evidence", "packaging_need", "packaging_type", "priority",
             "confidence", "status", "notes", "opportunity", "quality", "verified_date"]
CUST_KEYS = ["leadId", "name", "category", "products", "governorate", "city", "website",
             "facebook", "instagram", "linkedin", "phone", "email", "contactPerson",
             "source", "evidence", "packagingNeed", "packagingType", "priority",
             "confidence", "status", "notes", "opportunity", "quality", "verifiedDate"]
# لا نكتب فوق status عند إعادة التشغيل (قد يكون العميل غيّرها)
CUST_UPDATE = [c for c in CUST_COLS if c not in ("lead_id", "status")]

ITEM_COLS = ["item_key", "item_number", "lead_id", "customer_name", "category", "governorate",
             "priority", "channel", "destination", "subject", "message", "condition", "state"]
ITEM_UPDATE = [c for c in ITEM_COLS if c not in ("item_key", "state")]

lines = [
    "-- The Knowledge Pack — seed بالبيانات الحقيقية (لقطة " + data["snapshotDate"] + ")",
    "-- آمن لإعادة التشغيل دون تكرار ودون مسح حالات/قرارات سجلها العميل.",
    "begin;",
    "",
    f"-- العملاء ({len(data['customers'])})",
]
for c in data["customers"]:
    vals = []
    for col, key in zip(CUST_COLS, CUST_KEYS):
        vals.append(qdate(c.get(key)) if col == "verified_date" else q(c.get(key, "")))
    lines.append(
        f"insert into public.customers ({', '.join(CUST_COLS)}) values ({', '.join(vals)})"
        f" on conflict (lead_id) do update set "
        + ", ".join(f"{c2} = excluded.{c2}" for c2 in CUST_UPDATE) + ";"
    )

lines += ["", f"-- البنود ({len(data['items'])})"]
for it in data["items"]:
    vals = [q(it["key"]),
            str(it["itemNumber"]) if it["itemNumber"] else "null",
            q(it["leadId"]), q(it["customerName"]), q(it.get("category", "")),
            q(it.get("governorate", "")), q(it.get("priority", "C")), q(it["channel"]),
            q(it.get("destination", "")), q(it.get("subject", "")), q(it.get("message", "")),
            q(it.get("condition", "")), q(it["state"])]
    lines.append(
        f"insert into public.items ({', '.join(ITEM_COLS)}) values ({', '.join(vals)})"
        f" on conflict (item_key) do update set "
        + ", ".join(f"{c2} = excluded.{c2}" for c2 in ITEM_UPDATE) + ";"
    )

lines += ["", "commit;", ""]
out = ROOT / "supabase/seed.sql"
out.write_text("\n".join(lines), encoding="utf-8")
print(f"seed.sql: {len(data['customers'])} customers, {len(data['items'])} items -> {out}")
