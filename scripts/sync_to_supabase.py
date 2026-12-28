#!/usr/bin/env python3
"""مزامنة يومية من ملفات الشركة إلى Supabase (تُشغَّل من جهاز أحمد/Muse فقط).

تقرأ:
  - hidden_files/crm/crm.csv            -> جدول customers (حقول وصفية فقط)
  - files/approved-send-pack.md         -> جدول items للبنود المعتمدة (وصفية فقط)

لا تكتب فوق حالة العميل (status) ولا حالة البند (state/sent_at) حتى لا تضيع
تعديلات العميل من التطبيق. البنود المشروطة/المحظورة الجديدة تُضاف عبر إعادة
توليد data.json ثم seed.sql، أو يدويًا من لوحة Supabase.

البيئة المطلوبة (لا تُحفظ في المستودع أبدًا):
  SUPABASE_URL          رابط المشروع
  SUPABASE_SERVICE_KEY  مفتاح service_role — للخادم/جهاز أحمد فقط، ممنوع داخل التطبيق

الاستخدام:
  SUPABASE_URL=... SUPABASE_SERVICE_KEY=... python3 scripts/sync_to_supabase.py [--dry-run]
"""
import csv
import json
import os
import pathlib
import re
import sys
import urllib.parse
import urllib.request

GOAL = pathlib.Path(__file__).resolve().parents[3]  # goals/the-knowledge-pack
DRY = "--dry-run" in sys.argv

CRM_MAP = {
    "Lead ID": "lead_id", "Company Name": "name", "Business Category": "category",
    "Products": "products", "Governorate": "governorate", "City": "city",
    "Website": "website", "Facebook": "facebook", "Instagram": "instagram",
    "LinkedIn": "linkedin", "Phone": "phone", "Email": "email",
    "Contact Person": "contact_person", "Lead Source": "source", "Evidence": "evidence",
    "Potential Packaging Need": "packaging_need", "Packaging Type": "packaging_type",
    "Priority A/B/C": "priority", "Confidence Level": "confidence",
    "Customer Notes": "notes", "Sales Opportunity": "opportunity",
    "Quality Review Status": "quality", "Source Verified Date": "verified_date",
}


def customers_from_crm():
    path = GOAL / "hidden_files/crm/crm.csv"
    rows = []
    with path.open(encoding="utf-8") as f:
        for r in csv.DictReader(f):
            row = {dst: (r.get(src) or "").strip() for src, dst in CRM_MAP.items()}
            if not row["verified_date"]:
                row["verified_date"] = None
            if row["lead_id"]:
                rows.append(row)
    return rows


def approved_items_from_pack():
    path = GOAL / "files/approved-send-pack.md"
    text = path.read_text(encoding="utf-8")
    items = []
    for m in re.finditer(r"^## بند (\d+): (.+)$", text, re.M):
        num, title = int(m.group(1)), m.group(2).strip()
        section = text[m.end():]
        nxt = re.search(r"^## ", section, re.M)
        if nxt:
            section = section[:nxt.start()]
        link = re.search(r"\((https://wa\.me/(\d+)\?text=([^)]+)|mailto:([^?]+)\?subject=([^&]+)&body=([^)]+))\)", section)
        if link and link.group(2):  # واتساب
            channel, dest = "whatsapp", link.group(2)
            subject, message = "", urllib.parse.unquote(link.group(3))
        elif link:                   # بريد: نفضّل نص المسودة الكامل في القسم على جسم الرابط
            channel, dest = "email", link.group(4)
            subject = urllib.parse.unquote(link.group(5))
            message = urllib.parse.unquote(link.group(6))
            subj_m = re.search(r"^العنوان: (.+)$", section, re.M)
            if subj_m:
                body = section[subj_m.end():].split("\n---")[0].strip()
                if len(body) > len(message):
                    subject, message = subj_m.group(1).strip(), body
        else:
            # بريد اجتماعي: الرابط في الباقة غير مكتمل، فنأخذ الوجهة والعنوان والنص من المسودة نفسها
            dest_m = re.search(r"mailto:([^?\s)]+)", section)
            subj_m = re.search(r"^العنوان: (.+)$", section, re.M)
            if not dest_m or not subj_m:
                print(f"  ! بند {num}: لا رابط إرسال قابل للقراءة — تخطي")
                continue
            channel, dest = "email", dest_m.group(1)
            subject = subj_m.group(1).strip()
            body = section[subj_m.end():].split("\n---")[0].strip()
            message = body
        items.append({
            "item_key": str(num), "item_number": num, "customer_name": title,
            "channel": channel, "destination": dest, "subject": subject, "message": message,
        })
    return items


def upsert(table, rows, conflict):
    if DRY:
        print(f"[dry-run] {table}: {len(rows)} صفًا")
        return
    url = os.environ["SUPABASE_URL"].rstrip("/") + f"/rest/v1/{table}?on_conflict={conflict}"
    key = os.environ["SUPABASE_SERVICE_KEY"]
    req = urllib.request.Request(url, method="POST", data=json.dumps(rows).encode("utf-8"), headers={
        "apikey": key, "Authorization": f"Bearer {key}",
        "Content-Type": "application/json",
        "Prefer": "resolution=merge-duplicates",
    })
    with urllib.request.urlopen(req) as resp:
        print(f"{table}: HTTP {resp.status} — {len(rows)} صفًا")


def main():
    if not DRY and not (os.environ.get("SUPABASE_URL") and os.environ.get("SUPABASE_SERVICE_KEY")):
        sys.exit("عيّن SUPABASE_URL وSUPABASE_SERVICE_KEY في البيئة (أو استخدم --dry-run)")
    customers = customers_from_crm()
    items = approved_items_from_pack()
    print(f"عملاء من CRM: {len(customers)} | بنود معتمدة من الباقة: {len(items)}")
    upsert("customers", customers, "lead_id")
    if items:
        upsert("items", items, "item_key")


if __name__ == "__main__":
    main()
