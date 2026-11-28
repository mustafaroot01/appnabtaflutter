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

نسخة Google Play لازم تُوقَّع بـ **مفتاح رفع** (upload key). المفتاح وكلمة مروره **لا يُرفعان لهذا المستودع أبداً**.

### 1) إنشاء المفتاح (مرة واحدة فقط)

```bash
keytool -genkeypair -v -keystore ~/upload-keystore-nabtah.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload -dname "CN=Shajara wa Athar, O=Shajara wa Athar, C=IQ"
```

يسأل كلمة المرور مرتين (الحروف ما تظهر أثناء الكتابة — طبيعي)، ثم يحفظ الملف `~/upload-keystore-nabtah.jks`.

> **مهم:** أرسل ملف `upload-keystore-nabtah.jks` وكلمة مروره لصاحب التطبيق بطريقة آمنة (ليس عبر GitHub)،
> واحتفظ بنسخة احتياطية. أي تحديث لاحق للتطبيق لازم يُوقَّع بنفس المفتاح.

### 2) ربط المفتاح بالمشروع

انسخ `android/key.properties.example` إلى `android/key.properties` (هذا الملف مستثنى من git) واكتب فيه:

```
storePassword=كلمة_المرور
keyPassword=كلمة_المرور
keyAlias=upload
storeFile=/المسار/الكامل/upload-keystore-nabtah.jks
```

### 3) البناء

```bash
flutter build appbundle --release
```

الملف الناتج: `build/app/outputs/bundle/release/app-release.aab` — هذا اللي يُرفع للمتجر.

للتأكد أنه موقّع بالمفتاح الصحيح (وليس مفتاح التطوير):

```bash
jarsigner -verify -verbose -certs build/app/outputs/bundle/release/app-release.aab | grep "Signed by"
```

يجب أن يظهر `CN=Shajara wa Athar`. بدون `key.properties` يُبنى التطبيق بمفتاح التطوير — يصلح للتجربة فقط ولا يقبله المتجر.

> عند كل تحديث للمتجر زِد رقم البناء في `pubspec.yaml` (مثلاً `1.0.1+2`).

## معلومات التطبيق

- اسم الحزمة: `com.nabtah.app`
- الخطوط مضمّنة في `assets/fonts` (IBM Plex Sans Arabic + Reem Kufi، رخصة OFL)
