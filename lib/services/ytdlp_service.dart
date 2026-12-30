import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../models/download_item.dart';
import '../utils/format_utils.dart';

class EngineStatus {
  final bool available;
  final String? version;
  final bool hasFfmpeg;
  final String? ffmpegError;
  final String? error;

  const EngineStatus({
    required this.available,
    required this.version,
    required this.hasFfmpeg,
    this.ffmpegError,
    this.error,
  });
}

class DownloadProgressEvent {
  final double progress;
  final String speed;
  final String eta;
  final String? destinationPath;

  const DownloadProgressEvent({
    required this.progress,
    required this.speed,
    required this.eta,
    this.destinationPath,
  });
}

class DownloadCanceledException implements Exception {
  const DownloadCanceledException();

  @override
  String toString() => 'تم إلغاء التنزيل';
}

class YtdlpService {
  String binaryPath;
  final Map<String, Process> _runningProcesses = {};

  static const MethodChannel _channel =
      MethodChannel('com.ytdlp.downloader/engine');
  static const EventChannel _progressChannel =
      EventChannel('com.ytdlp.downloader/progress');
  static const EventChannel _shareChannel =
      EventChannel('com.ytdlp.downloader/share');

  StreamSubscription<dynamic>? _androidProgressSub;
  StreamSubscription<dynamic>? _androidShareSub;
  final Map<String, void Function(DownloadProgressEvent)> _progressCallbacks =
      {};
  final StreamController<String> _sharedTextController =
      StreamController<String>.broadcast();

  YtdlpService({this.binaryPath = 'yt-dlp'}) {
    if (Platform.isAndroid) {
      _initAndroidChannels();
    }
  }

  Stream<String> get sharedTextStream => _sharedTextController.stream;

  static final RegExp _percentRegex = RegExp(r'(\d+(?:\.\d+)?)%');
  static final RegExp _speedRegex = RegExp(r'at\s+([0-9.]+\s*[KMGT]?i?B/s)');
  static final RegExp _etaRegex = RegExp(r'ETA\s+([0-9:]+|Unknown)');
  static final RegExp _mergerRegex =
      RegExp(r'\[Merger\] Merging formats into "(.+)"');
  static final RegExp _moveFilesRegex =
      RegExp(r'\[MoveFiles\] Moving file ".+" to "(.+)"');
  static final RegExp _extractAudioRegex =
      RegExp(r'\[ExtractAudio\] Destination:\s*(.+)');
  static final RegExp _videoConvertRegex =
      RegExp(r'\[VideoConvertor\] Destination:\s*(.+)');
  static final RegExp _destRegex =
      RegExp(r'\[download\] Destination:\s*(.+)');
  static final RegExp _alreadyRegex =
      RegExp(r'\[download\]\s+(.+?)\s+has already been downloaded');

  void _initAndroidChannels() {
    _androidProgressSub ??= _progressChannel.receiveBroadcastStream().listen(
      (dynamic event) {
        if (event is! Map) return;
        final taskId = event['taskId'] as String?;
        if (taskId == null) return;
        final callback = _progressCallbacks[taskId];
        if (callback == null) return;

        final rawPct = (event['progress'] as num?)?.toDouble() ?? 0.0;
        final safePct =
            rawPct.isFinite ? (rawPct / 100.0).clamp(0.0, 1.0) : 0.0;
        final line = FormatUtils.stripAnsi(event['line'] as String? ?? '');
        final speed = _speedRegex.firstMatch(line)?.group(1)?.trim() ?? '';
        var eta = _etaRegex.firstMatch(line)?.group(1)?.trim() ?? '';

        if (eta.isEmpty || eta == 'Unknown') {
          final etaSeconds = (event['etaSeconds'] as num?)?.toInt() ?? -1;
          if (etaSeconds >= 0 && etaSeconds < 86400 * 7) {
            eta = FormatUtils.formatDuration(etaSeconds);
          }
        }

        final destination = _parseDestinationPath(line);

        callback(
          DownloadProgressEvent(
            progress: safePct,
            speed: speed,
            eta: eta == 'Unknown' ? '' : eta,
            destinationPath: destination,
          ),
        );
      },
      onError: (_) {},
    );

    _androidShareSub ??= _shareChannel.receiveBroadcastStream().listen(
      (dynamic event) {
        if (event is String && event.trim().isNotEmpty) {
          _sharedTextController.add(event.trim());
        }
      },
      onError: (_) {},
    );
  }

  Future<String?> consumeInitialSharedText() async {
    if (!Platform.isAndroid) return null;
    try {
      final text =
          await _channel.invokeMethod<String>('consumeInitialSharedText');
      if (text != null && text.trim().isNotEmpty) {
        return text.trim();
      }
    } catch (_) {}
    return null;
  }

  String? _parseDestinationPath(String line) {
    return _mergerRegex.firstMatch(line)?.group(1)?.trim() ??
        _moveFilesRegex.firstMatch(line)?.group(1)?.trim() ??
        _extractAudioRegex.firstMatch(line)?.group(1)?.trim() ??
        _videoConvertRegex.firstMatch(line)?.group(1)?.trim() ??
        _destRegex.firstMatch(line)?.group(1)?.trim() ??
        _alreadyRegex.firstMatch(line)?.group(1)?.trim();
  }

  Future<EngineStatus> getEngineStatus() async {
    if (Platform.isAndroid) {
      try {
        final raw =
            await _channel.invokeMapMethod<String, dynamic>('getEngineStatus');
        if (raw != null) {
          final version = (raw['version'] as String?)?.trim();
          final ffmpegError = (raw['ffmpegError'] as String?)?.trim();
          return EngineStatus(
            available: raw['available'] as bool? ?? false,
            version: (version != null && version.isNotEmpty) ? version : null,
            hasFfmpeg: raw['hasFfmpeg'] as bool? ?? false,
            ffmpegError: (ffmpegError != null && ffmpegError.isNotEmpty)
                ? ffmpegError
                : null,
            error: raw['error'] as String?,
          );
        }
      } catch (e) {
        return EngineStatus(
          available: false,
          version: null,
          hasFfmpeg: false,
          error: e.toString(),
        );
      }
      return const EngineStatus(
        available: false,
        version: null,
        hasFfmpeg: false,
      );
    }

    String? version;
    try {
      final result = await Process.run(binaryPath, ['--version'])
          .timeout(const Duration(seconds: 10));
      if (result.exitCode == 0) {
        final v = result.stdout.toString().trim();
        version = v.isNotEmpty ? v : null;
      }
    } catch (_) {}

    bool hasFfmpeg = false;
    try {
      final ff = await Process.run('ffmpeg', ['-version'])
          .timeout(const Duration(seconds: 5));
      hasFfmpeg = ff.exitCode == 0;
    } catch (_) {}

    return EngineStatus(
      available: version != null,
      version: version,
      hasFfmpeg: hasFfmpeg,
    );
  }

  Future<String?> updateEngine() async {
    if (!Platform.isAndroid) return null;
    return _channel
        .invokeMethod<String>('updateYoutubeDL')
        .timeout(const Duration(seconds: 120));
  }

  Future<MediaInfo> fetchMediaInfo(String url) async {
    if (!FormatUtils.isValidHttpUrl(url)) {
      throw Exception('الرابط غير صالح. يجب أن يبدأ بـ http:// أو https://');
    }

    String jsonOutput;

    if (Platform.isAndroid) {
      final raw = await _channel.invokeMethod<String>('getInfo', {
        'url': url,
      }).timeout(const Duration(seconds: 60));
      if (raw == null || raw.trim().isEmpty) {
        throw Exception('تعذر جلب معلومات الرابط من محرك yt-dlp.');
      }
      jsonOutput = raw;
    } else {
      final result = await Process.run(
        binaryPath,
        [
          '-J',
          '--no-playlist',
          '--no-warnings',
          '--no-color',
          '--no-progress',
          '--socket-timeout',
          '20',
          '--',
          url,
        ],
      ).timeout(const Duration(seconds: 50));

      if (result.exitCode != 0) {
        final stderrText = FormatUtils.stripAnsi(result.stderr.toString());
        throw Exception(
          stderrText.isNotEmpty
              ? stderrText
              : 'تعذر جلب معلومات الرابط عبر yt-dlp.',
        );
      }
      jsonOutput = result.stdout.toString();
    }

    final data = _decodeMediaJson(jsonOutput);
    final title = _firstNonEmpty([
          data['title'] as String?,
          data['fulltitle'] as String?,
          data['id'] as String?,
        ]) ??
        'فيديو بدون عنوان';
    final uploader = _firstNonEmpty([
          data['uploader'] as String?,
          data['channel'] as String?,
          data['creator'] as String?,
        ]) ??
        'غير معروف';
    final rawThumb = data['thumbnail'] as String?;
    final thumbnail = (rawThumb != null && FormatUtils.isValidHttpUrl(rawThumb))
        ? rawThumb
        : null;
    final duration = (data['duration'] as num?)?.toInt() ?? 0;
    final platform =
        FormatUtils.formatPlatformName(data['extractor_key'] as String?, url);

    final built = _buildFormatOptions(data['formats'] as List<dynamic>? ?? []);

    return MediaInfo(
      url: url,
      title: title,
      uploader: uploader,
      platform: platform,
      thumbnailUrl: thumbnail,
      durationSeconds: duration,
      isVertical: built.isVertical,
      formats: built.options,
    );
  }

  Map<String, dynamic> _decodeMediaJson(String raw) {
    final cleaned = FormatUtils.stripAnsi(raw);
    try {
      final decoded = jsonDecode(cleaned);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      final start = cleaned.indexOf('{');
      final end = cleaned.lastIndexOf('}');
      if (start >= 0 && end > start) {
        final decoded = jsonDecode(cleaned.substring(start, end + 1));
        if (decoded is Map<String, dynamic>) return decoded;
      }
    }
    throw Exception('تعذّر قراءة بيانات الرابط بصيغة JSON.');
  }

  String? _firstNonEmpty(List<String?> candidates) {
    for (final c in candidates) {
      final trimmed = c?.trim() ?? '';
      if (trimmed.isNotEmpty) return trimmed;
    }
    return null;
  }

  ({List<MediaFormatOption> options, bool isVertical}) _buildFormatOptions(
    List<dynamic> rawFormats,
  ) {
    int? bestAudioSize;
    int? bestVideoSize;
    int? bestCombinedSize;
    bool hasVertical = false;
    bool hasHorizontal = false;

    // Maps standard quality tier (short dimension) -> {actualHeight, bestSize}
    final tierHeights = <int, int>{};
    final tierSizes = <int, int>{};

    for (final item in rawFormats) {
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);
      final vcodec = map['vcodec'] as String?;
      final acodec = map['acodec'] as String?;
      final width = (map['width'] as num?)?.toInt() ?? 0;
      final height = (map['height'] as num?)?.toInt() ?? 0;
      final size = (map['filesize'] as num?)?.toInt() ??
          (map['filesize_approx'] as num?)?.toInt();

      final hasVideo = vcodec != null && vcodec != 'none';
      final hasAudio = acodec != null && acodec != 'none';

      if (!hasVideo && hasAudio) {
        if (size != null && (bestAudioSize == null || size > bestAudioSize)) {
          bestAudioSize = size;
        }
        continue;
      }

      if (!hasVideo || height <= 0) continue;

      if (width > 0 && height > width) {
        hasVertical = true;
      } else if (width >= height && width > 0) {
        hasHorizontal = true;
      }

      if (hasAudio) {
        if (size != null &&
            (bestCombinedSize == null || size > bestCombinedSize)) {
          bestCombinedSize = size;
        }
      } else {
        if (size != null && (bestVideoSize == null || size > bestVideoSize)) {
          bestVideoSize = size;
        }
      }

      final shortSide = width > 0 ? math.min(width, height) : height;
      final tier = _snapQualityTier(shortSide);
      if (tier != null) {
        final prevHeight = tierHeights[tier] ?? 0;
        if (height > prevHeight) {
          tierHeights[tier] = height;
        }
        if (size != null) {
          final estimated = hasAudio ? size : size + (bestAudioSize ?? 0);
          final prevSize = tierSizes[tier] ?? 0;
          if (estimated > prevSize) {
            tierSizes[tier] = estimated;
          }
        }
      }
    }

    final isVertical = hasVertical && !hasHorizontal;
    final estimatedBest = bestVideoSize != null
        ? bestVideoSize + (bestAudioSize ?? 0)
        : bestCombinedSize;

    final options = <MediaFormatOption>[
      MediaFormatOption(
        id: 'best',
        label: 'أفضل جودة (MP4)',
        ytdlpSelector:
            'bestvideo[ext=mp4]+bestaudio[ext=m4a]/best[ext=mp4]/best',
        isAudioOnly: false,
        extension: 'mp4',
        filesizeBytes: estimatedBest,
      ),
    ];

    const targetTiers = [2160, 1440, 1080, 720, 480, 360];
    for (final tier in targetTiers) {
      final actualHeight = tierHeights[tier];
      if (actualHeight == null) continue;
      options.add(
        MediaFormatOption(
          id: 'video_$tier',
          label: isVertical ? '${tier}p عمودي' : '${tier}p MP4',
          ytdlpSelector:
              'bestvideo[height<=$actualHeight][ext=mp4]+bestaudio[ext=m4a]/best[height<=$actualHeight]/best',
          isAudioOnly: false,
          extension: 'mp4',
          filesizeBytes: tierSizes[tier],
        ),
      );
    }

    options.addAll([
      MediaFormatOption(
        id: 'audio_m4a',
        label: 'صوت فقط (M4A)',
        ytdlpSelector: 'bestaudio[ext=m4a]/bestaudio/best',
        isAudioOnly: true,
        extension: 'm4a',
        filesizeBytes: bestAudioSize,
      ),
      MediaFormatOption(
        id: 'audio_mp3',
        label: 'صوت فقط (MP3)',
        ytdlpSelector: 'bestaudio/best',
        isAudioOnly: true,
        extension: 'mp3',
        filesizeBytes: bestAudioSize,
        requiresFfmpeg: true,
      ),
    ]);

    return (options: options, isVertical: isVertical);
  }

  int? _snapQualityTier(int shortSide) {
    const standard = [2160, 1440, 1080, 720, 480, 360];
    for (final tier in standard) {
      if ((shortSide - tier).abs() <= 40) {
        return tier;
      }
    }
    return null;
  }

  Future<String?> startDownload({
    required DownloadItem item,
    required String outputDirectory,
    required void Function(DownloadProgressEvent event) onProgress,
  }) async {
    if (!FormatUtils.isValidHttpUrl(item.url)) {
      throw Exception('الرابط غير صالح. يجب أن يبدأ بـ http:// أو https://');
    }

    final dir = Directory(outputDirectory);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    if (Platform.isAndroid) {
      _initAndroidChannels();
      _progressCallbacks[item.id] = onProgress;
      try {
        final outputPath = await _channel.invokeMethod<String>('download', {
          'taskId': item.id,
          'url': item.url,
          'format': item.ytdlpSelector,
          'outputDir': outputDirectory,
          'isAudioOnly': item.isAudioOnly,
          'extension': item.extension,
        });
        return outputPath;
      } on PlatformException catch (e) {
        if (e.code == 'CANCELED') {
          throw const DownloadCanceledException();
        }
        rethrow;
      } finally {
        _progressCallbacks.remove(item.id);
      }
    }

    final outputTemplate = '$outputDirectory/%(title).80s [%(id)s].%(ext)s';

    final args = <String>[
      '--newline',
      '--no-playlist',
      '--no-mtime',
      '--no-color',
      '--continue',
      '--windows-filenames',
      '--retries',
      '3',
      '--fragment-retries',
      '3',
      '--socket-timeout',
      '20',
      '-f',
      item.ytdlpSelector,
      '-o',
      outputTemplate,
    ];

    if (item.isAudioOnly && (item.extension == 'mp3' || item.extension == 'm4a')) {
      args.addAll(['-x', '--audio-format', item.extension]);
    }

    args.addAll(['--', item.url]);

    final process = await Process.start(binaryPath, args);
    _runningProcesses[item.id] = process;

    String? destinationPath;
    final errorBuffer = StringBuffer();

    final stdoutSub = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((rawLine) {
      final line = FormatUtils.stripAnsi(rawLine);
      final dest = _parseDestinationPath(line);
      if (dest != null && dest.isNotEmpty) {
        destinationPath = dest;
      }

      if (line.contains('[download]')) {
        final pctMatch = _percentRegex.firstMatch(line);
        if (pctMatch != null) {
          final rawPct = double.tryParse(pctMatch.group(1) ?? '0') ?? 0.0;
          final pct = (rawPct / 100.0).clamp(0.0, 1.0);
          final speed = _speedRegex.firstMatch(line)?.group(1)?.trim() ?? '';
          final eta = _etaRegex.firstMatch(line)?.group(1)?.trim() ?? '';
          onProgress(
            DownloadProgressEvent(
              progress: pct,
              speed: speed,
              eta: eta == 'Unknown' ? '' : eta,
              destinationPath: destinationPath,
            ),
          );
        }
      }
    });

    final stderrSub = process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
      errorBuffer.writeln(FormatUtils.stripAnsi(line));
    });

    final exitCode = await process.exitCode;
    await stdoutSub.cancel();
    await stderrSub.cancel();
    final wasRemoved = _runningProcesses.remove(item.id) == null;

    if (wasRemoved) {
      throw const DownloadCanceledException();
    }

    if (exitCode != 0) {
      final err = errorBuffer.toString().trim();
      throw Exception(
        err.isNotEmpty ? err : 'فشل التنزيل (رمز الخروج $exitCode).',
      );
    }

    return destinationPath;
  }

  void cancelDownload(String taskId) {
    if (Platform.isAndroid) {
      _progressCallbacks.remove(taskId);
      _channel.invokeMethod('cancel', {'taskId': taskId}).catchError((_) {});
      return;
    }
    final process = _runningProcesses.remove(taskId);
    process?.kill();
  }

  void dispose() {
    _androidProgressSub?.cancel();
    _androidShareSub?.cancel();
    _progressCallbacks.clear();
    _sharedTextController.close();
    for (final p in _runningProcesses.values) {
      p.kill();
    }
    _runningProcesses.clear();
  }
}
