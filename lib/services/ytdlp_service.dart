import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../models/download_item.dart';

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

class YtdlpService {
  String binaryPath;
  final Map<String, Process> _runningProcesses = {};

  static const MethodChannel _channel =
      MethodChannel('com.ytdlp.downloader/engine');
  static const EventChannel _progressChannel =
      EventChannel('com.ytdlp.downloader/progress');

  StreamSubscription<dynamic>? _androidProgressSub;
  final Map<String, void Function(DownloadProgressEvent)> _progressCallbacks =
      {};

  YtdlpService({this.binaryPath = 'yt-dlp'}) {
    if (Platform.isAndroid) {
      _initAndroidProgressListener();
    }
  }

  static final RegExp _percentRegex = RegExp(r'(\d+(?:\.\d+)?)%');
  static final RegExp _speedRegex = RegExp(r'at\s+([0-9.]+[KMG]i?B/s)');
  static final RegExp _etaRegex = RegExp(r'ETA\s+([0-9:]+|Unknown)');
  static final RegExp _destRegex =
      RegExp(r'\[download\]\s+Destination:\s+(.+)');
  static final RegExp _alreadyRegex =
      RegExp(r'\[download\]\s+(.+)\s+has already been downloaded');

  void _initAndroidProgressListener() {
    _androidProgressSub ??=
        _progressChannel.receiveBroadcastStream().listen((dynamic event) {
      if (event is Map) {
        final taskId = event['taskId'] as String?;
        if (taskId == null) return;
        final callback = _progressCallbacks[taskId];
        if (callback == null) return;

        final rawPct = (event['progress'] as num?)?.toDouble() ?? 0.0;
        final line = event['line'] as String? ?? '';
        final speed = _speedRegex.firstMatch(line)?.group(1) ?? '';
        final eta = _etaRegex.firstMatch(line)?.group(1) ?? '';
        final destMatch = _destRegex.firstMatch(line);
        final alreadyMatch = _alreadyRegex.firstMatch(line);

        callback(
          DownloadProgressEvent(
            progress: (rawPct / 100.0).clamp(0.0, 1.0),
            speed: speed,
            eta: eta,
            destinationPath:
                destMatch?.group(1)?.trim() ?? alreadyMatch?.group(1)?.trim(),
          ),
        );
      }
    });
  }

  Future<bool> isAvailable() async {
    final version = await getVersion();
    return version != null;
  }

  Future<String?> getVersion() async {
    if (Platform.isAndroid) {
      try {
        final version = await _channel.invokeMethod<String>('getVersion');
        if (version != null && version.trim().isNotEmpty) {
          return version.trim();
        }
      } catch (_) {}
      return null;
    }

    try {
      final result = await Process.run(binaryPath, ['--version']);
      if (result.exitCode == 0) {
        return result.stdout.toString().trim();
      }
    } catch (_) {}
    return null;
  }

  Future<String?> updateEngine() async {
    if (!Platform.isAndroid) return null;
    return _channel.invokeMethod<String>('updateYoutubeDL');
  }

  Future<MediaInfo> fetchMediaInfo(String url) async {
    String jsonOutput;

    if (Platform.isAndroid) {
      final raw = await _channel.invokeMethod<String>('getInfo', {
        'url': url,
      });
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
          url,
        ],
      );

      if (result.exitCode != 0) {
        final stderrText = result.stderr.toString().trim();
        throw Exception(
          stderrText.isNotEmpty
              ? stderrText
              : 'تعذر جلب معلومات الرابط عبر yt-dlp.',
        );
      }
      jsonOutput = result.stdout.toString();
    }

    final data = jsonDecode(jsonOutput) as Map<String, dynamic>;
    final title = (data['title'] as String?)?.trim() ?? 'فيديو بدون عنوان';
    final uploader = (data['uploader'] as String?)?.trim() ??
        (data['channel'] as String?) ??
        'غير معروف';
    final thumbnail = data['thumbnail'] as String?;
    final duration = (data['duration'] as num?)?.toInt() ?? 0;

    final formats = _buildFormatOptions(data['formats'] as List<dynamic>? ?? []);

    return MediaInfo(
      url: url,
      title: title,
      uploader: uploader,
      thumbnailUrl: thumbnail,
      durationSeconds: duration,
      formats: formats,
    );
  }

  List<MediaFormatOption> _buildFormatOptions(List<dynamic> rawFormats) {
    final availableHeights = <int>{};
    for (final item in rawFormats) {
      if (item is Map<String, dynamic>) {
        final vcodec = item['vcodec'] as String?;
        final height = (item['height'] as num?)?.toInt();
        if (vcodec != null && vcodec != 'none' && height != null && height > 0) {
          availableHeights.add(height);
        }
      }
    }

    final options = <MediaFormatOption>[
      const MediaFormatOption(
        id: 'best',
        label: 'أفضل جودة (MP4)',
        ytdlpSelector: 'bestvideo[ext=mp4]+bestaudio[ext=m4a]/best[ext=mp4]/best',
        isAudioOnly: false,
        extension: 'mp4',
      ),
    ];

    final targetHeights = [2160, 1440, 1080, 720, 480, 360];
    for (final h in targetHeights) {
      if (availableHeights.contains(h)) {
        options.add(
          MediaFormatOption(
            id: 'video_$h',
            label: '${h}p MP4',
            ytdlpSelector:
                'bestvideo[height<=$h][ext=mp4]+bestaudio[ext=m4a]/best[height<=$h]/best',
            isAudioOnly: false,
            extension: 'mp4',
          ),
        );
      }
    }

    options.addAll(const [
      MediaFormatOption(
        id: 'audio_m4a',
        label: 'صوت فقط (M4A)',
        ytdlpSelector: 'bestaudio[ext=m4a]/bestaudio',
        isAudioOnly: true,
        extension: 'm4a',
      ),
      MediaFormatOption(
        id: 'audio_mp3',
        label: 'صوت فقط (MP3)',
        ytdlpSelector: 'bestaudio/best',
        isAudioOnly: true,
        extension: 'mp3',
      ),
    ]);

    return options;
  }

  Future<String?> startDownload({
    required DownloadItem item,
    required String outputDirectory,
    required void Function(DownloadProgressEvent event) onProgress,
  }) async {
    final dir = Directory(outputDirectory);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    if (Platform.isAndroid) {
      _initAndroidProgressListener();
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
      } finally {
        _progressCallbacks.remove(item.id);
      }
    }

    final outputTemplate = '$outputDirectory/%(title).80s [%(id)s].%(ext)s';

    final args = <String>[
      '--newline',
      '--no-playlist',
      '--no-mtime',
      '-f',
      item.ytdlpSelector,
      '-o',
      outputTemplate,
    ];

    if (item.isAudioOnly && item.extension == 'mp3') {
      args.addAll(['-x', '--audio-format', 'mp3']);
    } else if (item.isAudioOnly && item.extension == 'm4a') {
      args.addAll(['-x', '--audio-format', 'm4a']);
    }

    args.add(item.url);

    final process = await Process.start(binaryPath, args);
    _runningProcesses[item.id] = process;

    String? destinationPath;
    final errorBuffer = StringBuffer();

    final stdoutSub = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
      final destMatch = _destRegex.firstMatch(line);
      if (destMatch != null) {
        destinationPath = destMatch.group(1)?.trim();
      }
      final alreadyMatch = _alreadyRegex.firstMatch(line);
      if (alreadyMatch != null) {
        destinationPath = alreadyMatch.group(1)?.trim();
      }

      if (line.contains('[download]')) {
        final pctMatch = _percentRegex.firstMatch(line);
        if (pctMatch != null) {
          final pct = (double.tryParse(pctMatch.group(1) ?? '0') ?? 0) / 100.0;
          final speed = _speedRegex.firstMatch(line)?.group(1) ?? '';
          final eta = _etaRegex.firstMatch(line)?.group(1) ?? '';
          onProgress(
            DownloadProgressEvent(
              progress: pct.clamp(0.0, 1.0),
              speed: speed,
              eta: eta,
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
      errorBuffer.writeln(line);
    });

    final exitCode = await process.exitCode;
    await stdoutSub.cancel();
    await stderrSub.cancel();
    _runningProcesses.remove(item.id);

    if (exitCode != 0) {
      final err = errorBuffer.toString().trim();
      throw Exception(err.isNotEmpty ? err : 'فشل التنزيل (رمز الخروج $exitCode).');
    }

    return destinationPath;
  }

  void cancelDownload(String taskId) {
    if (Platform.isAndroid) {
      _progressCallbacks.remove(taskId);
      _channel.invokeMethod('cancel', {'taskId': taskId});
      return;
    }
    final process = _runningProcesses.remove(taskId);
    process?.kill(ProcessSignal.sigterm);
  }

  void dispose() {
    _androidProgressSub?.cancel();
    _progressCallbacks.clear();
  }
}
