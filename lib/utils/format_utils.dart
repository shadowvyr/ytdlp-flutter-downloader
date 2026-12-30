class FormatUtils {
  FormatUtils._();

  static final RegExp _ansiRegex = RegExp(r'\x1B\[[0-9;]*[A-Za-z]');
  static final RegExp _urlInTextRegex = RegExp(
    r'''https?://[^\s<>"'\]\)}]+''',
    caseSensitive: false,
  );
  static final RegExp _trailingPunctRegex = RegExp(r'[.,;:!?،؛؟]+$');

  /// Strips ANSI color/control codes from yt-dlp console output.
  static String stripAnsi(String input) {
    return input.replaceAll(_ansiRegex, '').trim();
  }

  /// Extracts the first valid HTTP/HTTPS URL from arbitrary pasted/shared text.
  static String? extractFirstHttpUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final match = _urlInTextRegex.firstMatch(trimmed);
    if (match == null) return null;

    final candidate = match.group(0)!.replaceAll(_trailingPunctRegex, '');
    return isValidHttpUrl(candidate) ? candidate : null;
  }

  /// Strictly validates an HTTP/HTTPS URL and rejects option-injection inputs.
  static bool isValidHttpUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.length > 2048) return false;
    if (trimmed.startsWith('-')) return false;
    if (RegExp(r'[\s\x00-\x1F\x7F]').hasMatch(trimmed)) return false;

    final uri = Uri.tryParse(trimmed);
    if (uri == null) return false;
    final scheme = uri.scheme.toLowerCase();
    return (scheme == 'http' || scheme == 'https') && uri.host.isNotEmpty;
  }

  /// Formats a byte count into a human-readable string.
  static String formatBytes(int? bytes) {
    if (bytes == null || bytes <= 0) return '';
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(0)} KB';
    final mb = kb / 1024;
    if (mb < 1024) return '${mb.toStringAsFixed(1)} MB';
    return '${(mb / 1024).toStringAsFixed(2)} GB';
  }

  /// Formats seconds into HH:MM:SS or MM:SS.
  static String formatDuration(int seconds) {
    if (seconds <= 0) return '--:--';
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final secs = seconds % 60;
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:'
          '${minutes.toString().padLeft(2, '0')}:'
          '${secs.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:'
        '${secs.toString().padLeft(2, '0')}';
  }

  /// Normalizes platform/extractor display name from yt-dlp metadata.
  static String formatPlatformName(String? extractorKey, String url) {
    final key = (extractorKey ?? '').trim();
    if (key.isNotEmpty) {
      final lower = key.toLowerCase();
      if (lower.contains('youtube')) return 'YouTube';
      if (lower.contains('tiktok')) return 'TikTok';
      if (lower.contains('instagram')) return 'Instagram';
      if (lower.contains('twitter') || lower == 'x') return 'X';
      if (lower.contains('facebook')) return 'Facebook';
      if (lower.contains('reddit')) return 'Reddit';
      if (lower.contains('soundcloud')) return 'SoundCloud';
      if (lower.contains('vimeo')) return 'Vimeo';
      if (lower.contains('twitch')) return 'Twitch';
      if (lower.contains('pinterest')) return 'Pinterest';
      return key;
    }
    final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
    if (host.contains('youtu')) return 'YouTube';
    if (host.contains('tiktok')) return 'TikTok';
    if (host.contains('instagram')) return 'Instagram';
    if (host.contains('twitter') || host.contains('x.com')) return 'X';
    if (host.contains('facebook') || host.contains('fb.watch')) {
      return 'Facebook';
    }
    return host.replaceFirst('www.', '');
  }

  /// Returns true if the error suggests updating the yt-dlp engine could help.
  static bool isEngineUpdateRecommendedError(String raw) {
    final lower = raw.toLowerCase();
    return lower.contains('no such option: --js-runtimes') ||
        lower.contains('no video formats found') ||
        lower.contains('unable to extract') ||
        lower.contains('sig extraction failed') ||
        lower.contains('player response');
  }

  /// Maps raw yt-dlp / platform error messages to crisp Arabic guidance.
  static ({String message, String details}) formatError(Object error) {
    final cleaned = stripAnsi(
      error.toString().replaceFirst(RegExp(r'^Exception:\s*'), ''),
    );
    final lower = cleaned.toLowerCase();

    if (lower.contains('no such option: --js-runtimes')) {
      return (
        message:
            'نسخة محرك yt-dlp المخزّنة على الجهاز قديمة ولا تتوافق مع التحديث الجديد. '
            'اضغط «تحديث محرك yt-dlp» بالأسفل، وإذا استمر الخطأ امسح بيانات التطبيق من إعدادات الهاتف ثم افتحه مجدداً.',
        details: cleaned,
      );
    }

    if (lower.contains('no video formats found')) {
      return (
        message:
            'لم يُعثر على صيغة فيديو متاحة لهذا الرابط. قد يكون المنشور صوراً فقط، أو خاصاً، أو مقيّداً جغرافياً، أو يحتاج لتحديث محرك yt-dlp.',
        details: cleaned,
      );
    }

    if (lower.contains('private video') ||
        lower.contains('this video is private') ||
        lower.contains('login required') ||
        lower.contains('sign in to confirm') ||
        lower.contains('cookies')) {
      return (
        message:
            'هذا المحتوى خاص أو يتطلب تسجيل دخول، ولا يمكن تنزيله بدون صلاحية وصول أو ملف cookies.',
        details: cleaned,
      );
    }

    if (lower.contains('video unavailable') ||
        lower.contains('has been removed') ||
        lower.contains('http error 404') ||
        lower.contains('not found')) {
      return (
        message: 'الفيديو غير متاح أو تم حذفه أو أن الرابط غير صحيح.',
        details: cleaned,
      );
    }

    if (lower.contains('http error 403') || lower.contains('forbidden')) {
      return (
        message:
            'رفض الموقع الوصول للملف (403). جرّب تحديث محرك yt-dlp أو المحاولة بعد قليل.',
        details: cleaned,
      );
    }

    if (lower.contains('http error 429') || lower.contains('too many requests')) {
      return (
        message:
            'تم إرسال طلبات كثيرة للموقع مؤقتاً (429). انتظر قليلاً ثم أعد المحاولة.',
        details: cleaned,
      );
    }

    if (lower.contains('unable to resolve host') ||
        lower.contains('network is unreachable') ||
        lower.contains('failed to establish a new connection') ||
        lower.contains('connection reset') ||
        lower.contains('timed out') ||
        lower.contains('timeoutexception')) {
      return (
        message: 'تعذّر الاتصال بالإنترنت أو انتهت مهلة الاستجابة. تحقّق من الشبكة وأعد المحاولة.',
        details: cleaned,
      );
    }

    if (lower.contains('unsupported url')) {
      return (
        message: 'هذا الرابط غير مدعوم من قبل yt-dlp أو يحتاج إلى رابط مباشر للفيديو.',
        details: cleaned,
      );
    }

    if (lower.contains('ffmpeg') && lower.contains('not installed')) {
      return (
        message:
            'هذه الصيغة تتطلب مكتبة FFmpeg لدمج الفيديو والصوت أو التحويل. اختر جودة أخرى أو أضف FFmpeg.',
        details: cleaned,
      );
    }

    if (lower.contains('canceled') || lower.contains('تم إلغاء')) {
      return (
        message: 'تم إلغاء العملية.',
        details: cleaned,
      );
    }

    return (
      message: 'حدث خطأ أثناء معالجة الرابط. يمكنك فتح التفاصيل التقنية بالأسفل.',
      details: cleaned,
    );
  }

  /// Translates Android engine updater status codes to Arabic.
  static String formatUpdateStatus(String? status) {
    final normalized = (status ?? '').trim().toUpperCase();
    switch (normalized) {
      case 'DONE':
      case 'UPDATED':
        return 'تم تحديث محرك yt-dlp بنجاح إلى أحدث إصدار.';
      case 'ALREADY_UP_TO_DATE':
      case 'UP_TO_DATE':
        return 'محرك yt-dlp محدّث إلى آخر إصدار بالفعل.';
      default:
        return status == null || status.trim().isEmpty
            ? 'اكتمل فحص التحديث.'
            : 'نتيجة تحديث المحرك: $status';
    }
  }
}
