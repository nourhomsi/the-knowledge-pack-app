# دفع المستودع إلى GitHub

المشروع مهيأ محليًا كمستودع Git كامل جاهز للدفع. GitHub لم يكن متصلًا بحساب أحمد وقت الإعداد، فلم يُنشر شيء.

> ⚠️ أنشئ المستودع **Private** حتمًا: البيانات المضمّنة والـseed يحتويان وسائل تواصل عملاء حقيقيين.

## الخطوات

1. على GitHub أنشئ مستودعًا خاصًا جديدًا باسم مثل `the-knowledge-pack-app` دون README أو .gitignore (موجودان هنا).
2. من مجلد المشروع:

```bash
git remote add origin https://github.com/<username>/the-knowledge-pack-app.git
git branch -M main
git push -u origin main
```

3. تحقق بعد الدفع أن `keystore/` و`*.apk` و`passwords.env` غير موجودة في المستودع (مستبعدة في `.gitignore`).

## ما لا يدخل المستودع أبدًا

- `keystore/` (مفتاح توقيع الـAPK وكلمات مروره) — احتفظ بنسخة احتياطية آمنة منه خارج Git؛ فقدانه يعني عدم القدرة على تحديث التطبيق المثبت عند العميل.
- مفتاح Supabase `service_role` وكلمات مرور الحسابات.
- ملفات `.env`.

مفتاح Supabase anon/publishable آمن داخل `config.js` لأنه محمي بـRow Level Security وتسجيل الدخول.
