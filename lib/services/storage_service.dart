import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/download_item.dart';

class StorageService {
  static const String _historyKey = 'download_history_v1';
  static const String _themeKey = 'theme_mode_v1';
  static const String _binaryPathKey = 'ytdlp_binary_path_v1';
  static const String _maxConcurrentKey = 'max_concurrent_v1';
  static const String _defaultQualityKey = 'default_quality_v1';
  static const int _maxHistoryItems = 200;

  Map<String, dynamic>? _cache;
  Future<void> _writeQueue = Future<void>.value();

  Future<File> _getPrefsFile() async {
    final dir = await getApplicationSupportDirectory();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return File('${dir.path}/ytdlp_app_state.json');
  }

  Future<Map<String, dynamic>> _readStore() async {
    if (_cache != null) return _cache!;
    try {
      final file = await _getPrefsFile();
      if (!await file.exists()) {
        _cache = <String, dynamic>{};
        return _cache!;
      }
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) {
        _cache = <String, dynamic>{};
        return _cache!;
      }
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        _cache = Map<String, dynamic>.from(decoded);
      } else {
        _cache = <String, dynamic>{};
      }
    } catch (_) {
      _cache = <String, dynamic>{};
    }
    return _cache!;
  }

  Future<void> _writeAtomic(Map<String, dynamic> data) async {
    final file = await _getPrefsFile();
    final encoded = jsonEncode(data);
    final tmpFile = File('${file.path}.tmp');
    try {
      await tmpFile.writeAsString(encoded, flush: true);
      await tmpFile.rename(file.path);
    } catch (_) {
      try {
        if (await tmpFile.exists()) {
          await tmpFile.delete();
        }
      } catch (_) {}
      await file.writeAsString(encoded, flush: true);
    }
  }

  Future<void> _updateStore(void Function(Map<String, dynamic> store) mutator) {
    final next = _writeQueue.then((_) async {
      final store = await _readStore();
      mutator(store);
      await _writeAtomic(store);
    });
    _writeQueue = next.catchError((_) {});
    return next;
  }

  Future<bool> _canWriteToDirectory(String path) async {
    try {
      final dir = Directory(path);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final probe = File(
        '${dir.path}/.probe_${DateTime.now().microsecondsSinceEpoch}',
      );
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> hasStoragePermission() async {
    if (!Platform.isAndroid) return true;
    if (await _canWriteToDirectory('/storage/emulated/0/Download/YtdlpDownloader')) {
      return true;
    }
    final manage = await Permission.manageExternalStorage.isGranted;
    if (manage) return true;
    return await Permission.storage.isGranted;
  }

  Future<bool> ensureStoragePermission() async {
    if (!Platform.isAndroid) return true;

    // Avoid jarring Settings redirect when public Downloads folder is already writable.
    if (await _canWriteToDirectory('/storage/emulated/0/Download/YtdlpDownloader')) {
      return true;
    }

    final manageStatus = await Permission.manageExternalStorage.status;
    if (manageStatus.isGranted) return true;

    final storageStatus = await Permission.storage.request();
    if (storageStatus.isGranted) return true;

    final requestedManage = await Permission.manageExternalStorage.request();
    return requestedManage.isGranted;
  }

  Future<String> getDownloadDirectory() async {
    if (Platform.isAndroid) {
      const dedicatedPath = '/storage/emulated/0/Download/YtdlpDownloader';
      if (await _canWriteToDirectory(dedicatedPath)) {
        return dedicatedPath;
      }

      final fallback = await getExternalStorageDirectory();
      final base = fallback?.path ?? '/storage/emulated/0/Download';
      final path = '$base/YtdlpDownloader';
      final fallbackDir = Directory(path);
      if (!await fallbackDir.exists()) {
        await fallbackDir.create(recursive: true);
      }
      return path;
    }

    final downloadsDir = await getDownloadsDirectory();
    final basePath =
        downloadsDir?.path ?? (await getApplicationDocumentsDirectory()).path;
    final dedicated = Directory('$basePath/YtdlpDownloader');
    if (!await dedicated.exists()) {
      await dedicated.create(recursive: true);
    }
    return dedicated.path;
  }

  Future<List<DownloadItem>> loadHistory() async {
    final store = await _readStore();
    final raw = store[_historyKey];
    if (raw is! List) return [];

    final items = <DownloadItem>[];
    for (final entry in raw) {
      if (entry is Map) {
        try {
          items.add(DownloadItem.fromJson(Map<String, dynamic>.from(entry)));
        } catch (_) {
          // Skip corrupted record without losing the rest of the history.
        }
      }
    }
    return items;
  }

  Future<void> saveHistory(List<DownloadItem> items) async {
    final trimmed = items.length > _maxHistoryItems
        ? items.take(_maxHistoryItems).toList()
        : items;
    final serialized = trimmed.map((e) => e.toJson()).toList();
    await _updateStore((store) {
      store[_historyKey] = serialized;
    });
  }

  Future<String> loadThemeMode() async {
    final store = await _readStore();
    return (store[_themeKey] as String?) ?? 'dark';
  }

  Future<void> saveThemeMode(String mode) async {
    await _updateStore((store) {
      store[_themeKey] = mode;
    });
  }

  Future<String> loadBinaryPath() async {
    final store = await _readStore();
    return (store[_binaryPathKey] as String?) ?? 'yt-dlp';
  }

  Future<void> saveBinaryPath(String path) async {
    await _updateStore((store) {
      store[_binaryPathKey] = path;
    });
  }

  Future<int> loadMaxConcurrent() async {
    final store = await _readStore();
    return ((store[_maxConcurrentKey] as num?)?.toInt() ?? 2).clamp(1, 5);
  }

  Future<void> saveMaxConcurrent(int value) async {
    await _updateStore((store) {
      store[_maxConcurrentKey] = value.clamp(1, 5);
    });
  }

  Future<String> loadDefaultQuality() async {
    final store = await _readStore();
    return (store[_defaultQualityKey] as String?) ?? 'best';
  }

  Future<void> saveDefaultQuality(String qualityId) async {
    await _updateStore((store) {
      store[_defaultQualityKey] = qualityId;
    });
  }
}
