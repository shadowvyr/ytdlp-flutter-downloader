import 'dart:async';
import 'dart:convert';
import 'dart:io';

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

  YtdlpService({this.binaryPath = 'yt-dlp'});

  static final RegExp _percentRegex = RegExp(r'(\d+(?:\.\d+)?)%');
  static final RegExp _speedRegex = RegExp(r'at\s+([0-9.]+[KMG]i?B/s)');
  static final RegExp _etaRegex = RegExp(r'ETA\s+([0-9:]+|Unknown)');
  static final RegExp _destRegex =
      RegExp(r'\[download\]\s+Destination:\s+(.+)');
  static final RegExp _alreadyRegex =
      RegExp(r'\[download\]\s+(.+)\s+has already been downloaded');

  Future<bool> isAvailable() async {
    try {
      final result = await Process.run(binaryPath, ['--version']);
      return result.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  Future<String?> getVersion() async {
    try {
      final result = await Process.run(binaryPath, ['--version']);
      if (result.exitCode == 0) {
        return result.stdout.toString().trim();
      }
    } catch (_) {}
    return null;
  }

  Future<MediaInfo> fetchMediaInfo(String url) async {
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

    final data = jsonDecode(result.stdout.toString()) as Map<String, dynamic>;
    final title = (data['title'] as String?)?.trim() ?? 'فيديو بدون عنوان';
    final uploader =
        (data['uploader'] as String?)?.trim() ?? (data['channel'] as String?) ?? 'غير معروف';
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
    final process = _runningProcesses.remove(taskId);
    process?.kill(ProcessSignal.sigterm);
  }
}
