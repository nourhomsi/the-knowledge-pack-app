# The Knowledge Pack — تطبيق إدارة أندرويد مستقل

تطبيق أندرويد (APK) لإدارة عملاء وبنود The Knowledge Pack: بنود معتمدة بإرسال واتساب/بريد بضغطة، بنود مشروطة/محظورة للقرار، عملاء ببحث وفلاتر وملف كامل، ونظرة عامة مع سجل نشاط قابل للمشاركة. الواجهة عربية RTL وتعمل دون إنترنت بالبيانات المضمّنة، مع مزامنة حية اختيارية عبر Supabase.

> ⚠️ **المستودع يجب أن يكون خاصًا (Private) على GitHub**: ملفا `data.json`/`data.js` و`supabase/seed.sql` يحتويان بيانات عملاء حقيقية (أسماء ووسائل تواصل). لا تجعله عامًا أبدًا.

## البنية

```
app/                  كود أندرويد (WebView) + الواجهة والبيانات المضمّنة في assets/www
  assets/www/config.js   إعدادات Supabase (URL + anon key فقط) — فارغة افتراضيًا
  assets/www/data.json   لقطة البيانات الحقيقية (مصدر الـseed أيضًا)
supabase/
  migrations/0001_schema.sql   الجداول + Row Level Security
  seed.sql                     البيانات الحالية، آمن لإعادة التشغيل
scripts/
  build-apk.sh            بناء APK موقع دون Gradle
  generate_seed.py        توليد seed.sql من data.json
  sync_to_supabase.py     مزامنة يومية من ملفات الشركة إلى Supabase
docs/
  supabase-setup.md       إنشاء مشروع Supabase والحسابات وربط التطبيق
  github-setup.md         دفع المستودع إلى GitHub
keystore/                 مفتاح توقيع الإصدار (محلي فقط، مستبعد من Git)
```

## وضعا التشغيل

1. **دون مزامنة (الحالي)**: `config.js` فارغ → يعمل التطبيق بالبيانات المضمّنة (لقطة 2026-12-28: 59 عميلًا، 19 بندًا معتمدًا، 16 مشروطًا، 3 محظورة)، وكل التعديلات تُحفظ على جهاز العميل، ويشارك سجل النشاط مع أحمد عبر زر «تصدير / مشاركة سجل النشاط».
2. **مع مزامنة Supabase**: بعد ملء `config.js` برابط المشروع ومفتاح anon/publishable وإعادة بناء الـAPK، يسجل العميل الدخول ببريده وكلمة مروره، فتُرفع تعديلاته وتُنزَّل البنود والعملاء الجدد، مع كاش محلي وعمل دون إنترنت ثم مزامنة لاحقة.

قاعدة التعارض: التعديلات المحلية غير المُزامَنة تُرفع أولًا (الأحدث محليًا يكسب لحقول الحالة والقرار)، ثم تُنزَّل بيانات الخادم. لا يُحذف أي تعديل محلي؛ إن فشل الرفع يبقى معلّمًا ويُعاد لاحقًا. سكربت المزامنة اليومية والـseed لا يكتبان فوق حالة العميل/البند على الخادم.

## الأمان

- داخل التطبيق والمستودع: مفتاح **anon/publishable فقط**. مفتاح `service_role` ممنوع نهائيًا داخل التطبيق أو المستودع؛ يُستخدم فقط من بيئة جهاز أحمد في `sync_to_supabase.py`.
- RLS مفعّلة على كل الجداول: لا قراءة ولا كتابة إلا لمستخدم مسجل الدخول (حساب أحمد وحساب العميل).
- مفتاح توقيع الـAPK وكلمات مروره في `keystore/` محليًا ومستبعدة من Git. التحديثات القادمة يجب أن توقَّع بنفس المفتاح وإلا رفض أندرويد التثبيت فوق النسخة الحالية.

## البناء

المتطلبات: JDK 17 وAndroid SDK (platforms;android-34 وbuild-tools;34.0.0).

```bash
export JAVA_HOME=/path/to/jdk17
export ANDROID_HOME=/path/to/android-sdk
bash scripts/build-apk.sh   # الناتج: build/The-Knowledge-Pack.apk
```

لإصدار تحديث: ارفع `versionCode`/`versionName` في `app/AndroidManifest.xml`، حدّث البيانات إن لزم، وابنِ بنفس مفتاح التوقيع.

أيقونات التطبيق (`app/res/mipmap-*/ic_launcher*.png`) لا تُرفع إلى GitHub كملفات ثنائية؛ تُولَّد محليًا بسكربت `scripts/generate_icons.py` (يتطلب Pillow)، وسكربت البناء يستدعيه تلقائيًا إذا غابت الأيقونات.

---

## English summary

Standalone Android app (signed APK, WebView UI in Arabic RTL) for The Knowledge Pack: approved send items with one-tap WhatsApp/email, conditional/blocked items for decision, 59 customers with search/filters/profiles, overview and shareable activity log. Works fully offline with embedded data; optional live sync via Supabase (Postgres + Auth + RLS) using only the anon/publishable key in the app — never the service_role key. **Keep this GitHub repository private**: the embedded data and seed contain real customer contacts. Build with `scripts/build-apk.sh` (JDK 17 + Android SDK 34, no Gradle). Updates must be signed with the same keystore kept locally in `keystore/` (gitignored).

- الأدوار (منذ 1.5): أحمد admin بصلاحيات كاملة، والعميل (رمضان) client — إرسال + عرض العملاء دون تعديل، مقيدًا في الواجهة وفي RLS/triggers بقاعدة البيانات (`supabase/migrations/0002_roles.sql`).
- إضافة عملاء يدويًا (منذ 1.6): زر «إضافة عميل» في تبويب العملاء، نموذج عربي كامل مع تحقق وتنبيه تكرار (هاتف/بريد/اسم)، حفظ محلي فوري ومزامنة بالمعرّف اليدوي `TKP-YYYYMMDD-M…` دون تصادم مع معرّفات المزامنة اليومية. إضافة أحمد مباشرة معتمدة؛ ومنذ 1.7 يستطيع رمضان الإضافة أيضًا لكن بحالة `Pending Review` ومصدر «إضافة من رمضان» بانتظار مراجعة أحمد (اعتماد = `New Lead`، رفض = `Rejected` يختفي من واجهته)، مقيدًا في RLS/triggers (`supabase/migrations/0003_client_add_review.sql`).
- إنشاء رسالة من ملف العميل (منذ 1.8): زر «إنشاء رسالة» في ملف العميل لحساب admin فقط (معطّل لعميل `Pending Review`/`Rejected` حتى يعتمده أحمد) — اختيار واتساب/بريد حسب بيانات العميل، وجهة قابلة للمراجعة، قالب مصري مخصص قابل للتحرير موقّع «رمضان إبراهيم – The Knowledge Pack» بلا أسعار/وعود، وتنبيه إن وُجد بند معتمد/مُرسل قائم. باعتماد أحمد الصريح يظهر كبند يدوي معتمد في واجهة الإرسال (`item_number=null` فلا يتصادم مع ترقيم التشغيل اليومي) ويتزامن إلى `items` فيظهر عند رمضان. الإنشاء نفسه لا يرسل أي رسالة.
- تطبيع أرقام الواتساب (منذ 1.9): تُقبل الصيغ المصرية كلها (+20/0020/20/01، بمسافات أو شرطات، وحتى +20 مع صفر البداية) وتُحوَّل لصيغة `wa.me` الصحيحة `20xxxxxxxxxx`، مع استخراج الرقم من حقل فيه ملحوظة أو أرقام إضافية، وقبول الأرقام الدولية بصيغة +<كود>. ينطبق على إنشاء الرسالة وإضافة العميل وتنبيه التكرار وروابط الإرسال.
- حفظ تسجيل الدخول (منذ 2.0): دخول مرة واحدة ثم فتح مباشر للواجهات بالجلسة المحفوظة، مع تجديد تلقائي استباقي قبل انتهاء رمز الدخول وتجديد في الخلفية عند الفتح. انقطاع النت أو خطأ خادم عابر لا يمسح الجلسة (يدخل بالبيانات المحفوظة ويزامن عند عودة النت)؛ لا تظهر شاشة الدخول إلا عند خروج يدوي أو رفض نهائي للجلسة من الخادم، وحينها يُعبَّأ البريد المحفوظ. كلمة المرور لا تُحفظ على الجهاز أبدًا.
