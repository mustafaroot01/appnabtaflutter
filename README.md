# شجرة وأثر — تطبيق Flutter

تطبيق منصّة **شجرة وأثر** للتشجير (أندرويد وآيفون): إضافة النباتات على الخريطة، السقي اليومي مع تذكير،
حملات التشجير، أبطال التشجير، والمدونة. يتصل بـ API لوحة التحكم على `https://diyala.org/api`.

## المتطلبات

- Flutter **3.47.5** (قناة stable) أو أحدث
- Android SDK 36 + JDK 17
- لآيفون: macOS مع Xcode

## التشغيل والبناء

```bash
flutter pub get
flutter run                      # تشغيل على جهاز متصل
flutter build apk --release      # ملف APK للتجربة
flutter build appbundle --release   # ملف AAB لمتجر Google Play
flutter build ipa --release      # آيفون (على macOS)
```

لتجربة التطبيق على خادم محلي بدل الخادم الحقيقي:

```bash
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/api
```

## توقيع نسخة المتجر (أندرويد)

نسخة المتجر تُوقَّع بمفتاح الرفع الخاص بالتطبيق. **المفتاح وكلمة مروره غير موجودين في هذا المستودع** —
يُسلَّمان من صاحب التطبيق بشكل آمن (ليس عبر GitHub).

1. ضع ملف المفتاح (`.jks`) في جهازك.
2. انسخ `android/key.properties.example` إلى `android/key.properties` واملأ كلمة المرور ومسار الملف.
3. شغّل `flutter build appbundle --release`.

بدون `key.properties` يُبنى التطبيق بمفتاح التطوير — يصلح للتجربة على الأجهزة فقط، ولا يقبله المتجر.

> عند كل تحديث للمتجر زِد رقم البناء في `pubspec.yaml` (مثلاً `1.0.1+2`).

## معلومات التطبيق

- اسم الحزمة: `com.nabtah.app`
- الخطوط مضمّنة في `assets/fonts` (IBM Plex Sans Arabic + Reem Kufi، رخصة OFL)
