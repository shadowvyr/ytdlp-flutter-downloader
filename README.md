# تطبيق التنزيل (yt-dlp Flutter Downloader)

تطبيق تنزيل وسائط احترافي مبني بلغة **Dart & Flutter** ويعتمد على محرك **yt-dlp** المدمج عبر `youtubedl-android` (`0.18.1`) على أندرويد وأمر النظام `yt-dlp` على سطح المكتب، مع واجهة عربية (RTL) عصرية بنظام **Material 3** ودعم الوضع الداكن والفاتح.

## المميزات الرئيسية
- **محرك مدمج على أندرويد (`youtubedl-android:0.18.1`)**: تحليل وتنزيل مباشر داخل الجوال مع دعم FFmpeg اختياري (محلي عبر `android/app/libs/`).
- **مشاركة مباشرة من التطبيقات الأخرى**: يدعم `ACTION_SEND` لاستقبال الروابط مباشرة من YouTube و TikTok و Instagram.
- **استخراج تلقائي للروابط وتحقق أمني صارم**: يقبل روابط `http/https` فقط مع حماية من حقن الخيارات وتنظيف نصوص المشاركة.
- **دعم الفيديوهات العمودية والأفقية**: يتعرف تلقائياً على جودات TikTok / Reels / Shorts العمودية ويعرض الأحجام التقريبية.
- **استرداد تلقائي وتحديث المحرك**: يعالج خطأ `--js-runtimes` بمحاولة تحديث تلقائية لمرة واحدة مع زر تحديث مباشر من الإعدادات.
- **تتبع التقدم الفعلي بأداء سلس**: تحديثات تقدّم مُنظَّمة (throttled) وإعادة بناء محدودة لكل بطاقة فقط عبر `context.select`.
- **تخزين محلي آمن وموثوق**: حفظ الإعدادات والسجل في ملف `ytdlp_app_state.json` بكتابة ذرّية (atomic write) ومقفلة ضد التداخل بدون إضافات خارجية إضافية.
- **فهرسة تلقائية للوسائط**: تسجيل الملفات المنزّلة في `MediaStore` لتظهر مباشرة في المعرض وتطبيقات الصوتيات.

## هيكل المشروع
```text
lib/
├── main.dart
├── controllers/
│   └── download_controller.dart
├── models/
│   └── download_item.dart
├── screens/
│   ├── home_screen.dart
│   ├── downloads_screen.dart
│   └── settings_screen.dart
├── services/
│   ├── storage_service.dart
│   └── ytdlp_service.dart
├── utils/
│   └── format_utils.dart
└── widgets/
    ├── download_task_tile.dart
    └── media_preview_card.dart
```

## التشغيل
1. تأكد من تثبيت Flutter SDK وملفات المشروع.
2. نفّذ:
   ```bash
   flutter pub get
   flutter run
   ```
3. لتفعيل **دمج الفيديو/الصوت وتحويل MP3** على أندرويد، ضع ملف `ffmpeg-0.18.1.aar` داخل `android/app/libs/` (ويعمل التطبيق بدونه تلقائياً بالجودات المدمجة).
