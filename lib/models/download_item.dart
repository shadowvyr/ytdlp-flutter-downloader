import '../utils/format_utils.dart';

enum DownloadStatus {
  queued,
  downloading,
  completed,
  failed,
  canceled,
}

class MediaFormatOption {
  final String id;
  final String label;
  final String ytdlpSelector;
  final bool isAudioOnly;
  final String extension;
  final int? filesizeBytes;
  final bool requiresFfmpeg;

  const MediaFormatOption({
    required this.id,
    required this.label,
    required this.ytdlpSelector,
    required this.isAudioOnly,
    required this.extension,
    this.filesizeBytes,
    this.requiresFfmpeg = false,
  });

  String get formattedSize => FormatUtils.formatBytes(filesizeBytes);
}

class MediaInfo {
  final String url;
  final String title;
  final String uploader;
  final String platform;
  final String? thumbnailUrl;
  final int durationSeconds;
  final bool isVertical;
  final List<MediaFormatOption> formats;

  const MediaInfo({
    required this.url,
    required this.title,
    required this.uploader,
    required this.platform,
    required this.thumbnailUrl,
    required this.durationSeconds,
    this.isVertical = false,
    required this.formats,
  });

  String get formattedDuration => FormatUtils.formatDuration(durationSeconds);
}

class DownloadItem {
  final String id;
  final String url;
  final String title;
  final String uploader;
  final String platform;
  final String? thumbnailUrl;
  final String formatLabel;
  final String ytdlpSelector;
  final bool isAudioOnly;
  final String extension;
  final DateTime createdAt;

  DownloadStatus status;
  double progress;
  String speed;
  String eta;
  String? filePath;
  int? fileSizeBytes;
  String? errorMessage;

  DownloadItem({
    required this.id,
    required this.url,
    required this.title,
    required this.uploader,
    this.platform = '',
    required this.thumbnailUrl,
    required this.formatLabel,
    required this.ytdlpSelector,
    required this.isAudioOnly,
    required this.extension,
    required this.createdAt,
    this.status = DownloadStatus.queued,
    this.progress = 0.0,
    this.speed = '',
    this.eta = '',
    this.filePath,
    this.fileSizeBytes,
    this.errorMessage,
  });

  String get formattedFileSize => FormatUtils.formatBytes(fileSizeBytes);

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'url': url,
      'title': title,
      'uploader': uploader,
      'platform': platform,
      'thumbnailUrl': thumbnailUrl,
      'formatLabel': formatLabel,
      'ytdlpSelector': ytdlpSelector,
      'isAudioOnly': isAudioOnly,
      'extension': extension,
      'createdAt': createdAt.toIso8601String(),
      'status': status.name,
      'progress': progress.isFinite ? progress.clamp(0.0, 1.0) : 0.0,
      'speed': speed,
      'eta': eta,
      'filePath': filePath,
      'fileSizeBytes': fileSizeBytes,
      'errorMessage': errorMessage,
    };
  }

  factory DownloadItem.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] as String?)?.trim() ?? '';
    final url = (json['url'] as String?)?.trim() ?? '';
    if (id.isEmpty || url.isEmpty) {
      throw const FormatException('Invalid download item record');
    }

    final parsedStatus = DownloadStatus.values.firstWhere(
      (s) => s.name == json['status'],
      orElse: () => DownloadStatus.failed,
    );

    final wasInterrupted = parsedStatus == DownloadStatus.downloading ||
        parsedStatus == DownloadStatus.queued;

    final rawThumb = json['thumbnailUrl'] as String?;
    final safeThumb =
        (rawThumb != null && FormatUtils.isValidHttpUrl(rawThumb))
            ? rawThumb
            : null;

    final rawProgress = (json['progress'] as num?)?.toDouble() ?? 0.0;
    final safeProgress =
        rawProgress.isFinite ? rawProgress.clamp(0.0, 1.0) : 0.0;

    return DownloadItem(
      id: id,
      url: url,
      title: (json['title'] as String?)?.trim().isNotEmpty == true
          ? (json['title'] as String).trim()
          : 'بدون عنوان',
      uploader: (json['uploader'] as String?)?.trim().isNotEmpty == true
          ? (json['uploader'] as String).trim()
          : 'غير معروف',
      platform: (json['platform'] as String?)?.trim() ?? '',
      thumbnailUrl: safeThumb,
      formatLabel: (json['formatLabel'] as String?)?.trim().isNotEmpty == true
          ? (json['formatLabel'] as String).trim()
          : 'أفضل جودة',
      ytdlpSelector: (json['ytdlpSelector'] as String?)?.trim().isNotEmpty == true
          ? (json['ytdlpSelector'] as String).trim()
          : 'best',
      isAudioOnly: json['isAudioOnly'] as bool? ?? false,
      extension: (json['extension'] as String?)?.trim().isNotEmpty == true
          ? (json['extension'] as String).trim()
          : 'mp4',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      status: wasInterrupted ? DownloadStatus.canceled : parsedStatus,
      progress: safeProgress,
      speed: wasInterrupted ? '' : (json['speed'] as String? ?? ''),
      eta: wasInterrupted ? '' : (json['eta'] as String? ?? ''),
      filePath: json['filePath'] as String?,
      fileSizeBytes: (json['fileSizeBytes'] as num?)?.toInt(),
      errorMessage: wasInterrupted
          ? 'توقّف التنزيل عند إغلاق التطبيق. اضغط «إعادة المحاولة» للمتابعة.'
          : json['errorMessage'] as String?,
    );
  }
}
