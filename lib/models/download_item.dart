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

  const MediaFormatOption({
    required this.id,
    required this.label,
    required this.ytdlpSelector,
    required this.isAudioOnly,
    required this.extension,
    this.filesizeBytes,
  });

  String get formattedSize {
    if (filesizeBytes == null || filesizeBytes! <= 0) return '';
    final mb = filesizeBytes! / (1024 * 1024);
    if (mb >= 1024) {
      return '${(mb / 1024).toStringAsFixed(2)} GB';
    }
    return '${mb.toStringAsFixed(1)} MB';
  }
}

class MediaInfo {
  final String url;
  final String title;
  final String uploader;
  final String? thumbnailUrl;
  final int durationSeconds;
  final List<MediaFormatOption> formats;

  const MediaInfo({
    required this.url,
    required this.title,
    required this.uploader,
    required this.thumbnailUrl,
    required this.durationSeconds,
    required this.formats,
  });

  String get formattedDuration {
    if (durationSeconds <= 0) return '--:--';
    final hours = durationSeconds ~/ 3600;
    final minutes = (durationSeconds % 3600) ~/ 60;
    final seconds = durationSeconds % 60;
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:'
          '${minutes.toString().padLeft(2, '0')}:'
          '${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }
}

class DownloadItem {
  final String id;
  final String url;
  final String title;
  final String uploader;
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
  String? errorMessage;

  DownloadItem({
    required this.id,
    required this.url,
    required this.title,
    required this.uploader,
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
    this.errorMessage,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'url': url,
      'title': title,
      'uploader': uploader,
      'thumbnailUrl': thumbnailUrl,
      'formatLabel': formatLabel,
      'ytdlpSelector': ytdlpSelector,
      'isAudioOnly': isAudioOnly,
      'extension': extension,
      'createdAt': createdAt.toIso8601String(),
      'status': status.name,
      'progress': progress,
      'speed': speed,
      'eta': eta,
      'filePath': filePath,
      'errorMessage': errorMessage,
    };
  }

  factory DownloadItem.fromJson(Map<String, dynamic> json) {
    final parsedStatus = DownloadStatus.values.firstWhere(
      (s) => s.name == json['status'],
      orElse: () => DownloadStatus.failed,
    );

    return DownloadItem(
      id: json['id'] as String,
      url: json['url'] as String,
      title: json['title'] as String? ?? 'بدون عنوان',
      uploader: json['uploader'] as String? ?? 'غير معروف',
      thumbnailUrl: json['thumbnailUrl'] as String?,
      formatLabel: json['formatLabel'] as String? ?? 'أفضل جودة',
      ytdlpSelector: json['ytdlpSelector'] as String? ?? 'best',
      isAudioOnly: json['isAudioOnly'] as bool? ?? false,
      extension: json['extension'] as String? ?? 'mp4',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      status: parsedStatus == DownloadStatus.downloading
          ? DownloadStatus.canceled
          : parsedStatus,
      progress: (json['progress'] as num?)?.toDouble() ?? 0.0,
      speed: json['speed'] as String? ?? '',
      eta: json['eta'] as String? ?? '',
      filePath: json['filePath'] as String?,
      errorMessage: json['errorMessage'] as String?,
    );
  }
}
