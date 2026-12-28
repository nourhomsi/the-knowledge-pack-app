#!/usr/bin/env bash
# بناء APK موقع دون Gradle: aapt2 -> javac -> d8 -> zipalign -> apksigner
# المتطلبات: JDK 17 + Android SDK (platforms;android-34 + build-tools;34.0.0)
# متغيرات البيئة: JAVA_HOME, ANDROID_HOME, KEYSTORE_PASS (أو ملف keystore/passwords.env محليًا)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
: "${JAVA_HOME:?عيّن JAVA_HOME (JDK 17)}"
: "${ANDROID_HOME:?عيّن ANDROID_HOME}"
export PATH="$JAVA_HOME/bin:$PATH"
BT="$ANDROID_HOME/build-tools/34.0.0"
ANDROID_JAR="$ANDROID_HOME/platforms/android-34/android.jar"
OUT="$ROOT/build"
mkdir -p "$OUT/classes" "$OUT/dex" "$OUT/gen"

# كلمات مرور مفتاح التوقيع: من البيئة أو من ملف محلي غير مرفوع على Git
if [ -z "${KEYSTORE_PASS:-}" ] && [ -f "$ROOT/keystore/passwords.env" ]; then
  # shellcheck disable=SC1091
  source "$ROOT/keystore/passwords.env"
fi
: "${KEYSTORE_PASS:?عيّن KEYSTORE_PASS أو أنشئ keystore/passwords.env}"
KEY_PASS="${KEY_PASS:-$KEYSTORE_PASS}"
KEY_ALIAS="${KEY_ALIAS:-theknowledgepack}"
KEYSTORE="${KEYSTORE:-$ROOT/keystore/release.keystore}"

# الأيقونات PNG ثنائية لا تُرفع إلى GitHub؛ تولَّد محليًا عند غيابها (تتطلب Pillow)
if ! ls "$ROOT"/app/res/mipmap-*/ic_launcher.png >/dev/null 2>&1 \
  || ! ls "$ROOT"/app/res/mipmap-*/ic_launcher_round.png >/dev/null 2>&1; then
  echo "== generate icons =="
  python3 "$ROOT/scripts/generate_icons.py"
fi

echo "== aapt2 compile/link =="
"$BT/aapt2" compile --dir "$ROOT/app/res" -o "$OUT/res.zip"
"$BT/aapt2" link -o "$OUT/app-unsigned.apk" \
  -I "$ANDROID_JAR" \
  --manifest "$ROOT/app/AndroidManifest.xml" \
  --java "$OUT/gen" \
  -A "$ROOT/app/assets" \
  "$OUT/res.zip"

echo "== javac =="
find "$ROOT/app/src" -name '*.java' > "$OUT/sources.txt"
"$JAVA_HOME/bin/javac" -encoding UTF-8 -source 17 -target 17 \
  -classpath "$ANDROID_JAR" -d "$OUT/classes" @"$OUT/sources.txt"

echo "== d8 =="
"$BT/d8" --lib "$ANDROID_JAR" --min-api 24 --output "$OUT/dex" \
  $(find "$OUT/classes" -name '*.class')

echo "== pack + align + sign =="
cp "$OUT/app-unsigned.apk" "$OUT/app-packed.apk"
(cd "$OUT/dex" && zip -q "$OUT/app-packed.apk" classes.dex)
"$BT/zipalign" -f 4 "$OUT/app-packed.apk" "$OUT/app-aligned.apk"
"$BT/apksigner" sign \
  --ks "$KEYSTORE" --ks-key-alias "$KEY_ALIAS" \
  --ks-pass "pass:$KEYSTORE_PASS" --key-pass "pass:$KEY_PASS" \
  --out "$OUT/The-Knowledge-Pack.apk" "$OUT/app-aligned.apk"

echo "== verify =="
"$BT/apksigner" verify --verbose "$OUT/The-Knowledge-Pack.apk" | head -5
"$BT/aapt" dump badging "$OUT/The-Knowledge-Pack.apk" | head -4
ls -lh "$OUT/The-Knowledge-Pack.apk"
