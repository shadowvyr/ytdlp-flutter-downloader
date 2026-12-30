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

  Future<File> _getPrefsFile() async {
    final dir = await getApplicationSupportDirectory();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return File('${dir.path}/ytdlp_app_state.json');
  }

  Future<Map<String, dynamic>> _readStore() async {
    try {
      final file = await _getPrefsFile();
      if (!await file.exists()) return {};
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return {};
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      return {};
    } catch (_) {
      return {};
    }
  }

  Future<void> _writeStore(Map<String, dynamic> data) async {
    try {
      final file = await _getPrefsFile();
      await file.writeAsString(jsonEncode(data), flush: true);
    } catch (_) {}
  }

  Future<bool> ensureStoragePermission() async {
    if (!Platform.isAndroid) return true;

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
      final dir = Directory(dedicatedPath);
      try {
        if (!await dir.exists()) {
          await dir.create(recursive: true);
        }
        return dedicatedPath;
      } catch (_) {
        final fallback = await getExternalStorageDirectory();
        final path =
            '${fallback?.path ?? '/storage/emulated/0/Download'}/YtdlpDownloader';
        final fallbackDir = Directory(path);
        if (!await fallbackDir.exists()) {
          await fallbackDir.create(recursive: true);
        }
        return path;
      }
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

    try {
      return raw
          .whereType<Map<String, dynamic>>()
          .map(DownloadItem.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveHistory(List<DownloadItem> items) async {
    final store = await _readStore();
    store[_historyKey] = items.map((e) => e.toJson()).toList();
    await _writeStore(store);
  }

  Future<String> loadThemeMode() async {
    final store = await _readStore();
    return (store[_themeKey] as String?) ?? 'dark';
  }

  Future<void> saveThemeMode(String mode) async {
    final store = await _readStore();
    store[_themeKey] = mode;
    await _writeStore(store);
  }

  Future<String> loadBinaryPath() async {
    final store = await _readStore();
    return (store[_binaryPathKey] as String?) ?? 'yt-dlp';
  }

  Future<void> saveBinaryPath(String path) async {
    final store = await _readStore();
    store[_binaryPathKey] = path;
    await _writeStore(store);
  }

  Future<int> loadMaxConcurrent() async {
    final store = await _readStore();
    return (store[_maxConcurrentKey] as num?)?.toInt() ?? 2;
  }

  Future<void> saveMaxConcurrent(int value) async {
    final store = await _readStore();
    store[_maxConcurrentKey] = value;
    await _writeStore(store);
  }

  Future<String> loadDefaultQuality() async {
    final store = await _readStore();
    return (store[_defaultQualityKey] as String?) ?? 'best';
  }

  Future<void> saveDefaultQuality(String qualityId) async {
    final store = await _readStore();
    store[_defaultQualityKey] = qualityId;
    await _writeStore(store);
  }
}
