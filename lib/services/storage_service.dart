import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/download_item.dart';

class StorageService {
  static const String _historyKey = 'download_history_v1';
  static const String _themeKey = 'theme_mode_v1';
  static const String _binaryPathKey = 'ytdlp_binary_path_v1';
  static const String _maxConcurrentKey = 'max_concurrent_v1';
  static const String _defaultQualityKey = 'default_quality_v1';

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
        final path = '${fallback?.path ?? '/storage/emulated/0/Download'}/YtdlpDownloader';
        final fallbackDir = Directory(path);
        if (!await fallbackDir.exists()) {
          await fallbackDir.create(recursive: true);
        }
        return path;
      }
    }

    final downloadsDir = await getDownloadsDirectory();
    final basePath = downloadsDir?.path ?? (await getApplicationDocumentsDirectory()).path;
    final dedicated = Directory('$basePath/YtdlpDownloader');
    if (!await dedicated.exists()) {
      await dedicated.create(recursive: true);
    }
    return dedicated.path;
  }

  Future<List<DownloadItem>> loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_historyKey);
    if (raw == null || raw.isEmpty) return [];

    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(DownloadItem.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveHistory(List<DownloadItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(items.map((e) => e.toJson()).toList());
    await prefs.setString(_historyKey, encoded);
  }

  Future<String> loadThemeMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_themeKey) ?? 'dark';
  }

  Future<void> saveThemeMode(String mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, mode);
  }

  Future<String> loadBinaryPath() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_binaryPathKey) ?? 'yt-dlp';
  }

  Future<void> saveBinaryPath(String path) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_binaryPathKey, path);
  }

  Future<int> loadMaxConcurrent() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_maxConcurrentKey) ?? 2;
  }

  Future<void> saveMaxConcurrent(int value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_maxConcurrentKey, value);
  }

  Future<String> loadDefaultQuality() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_defaultQualityKey) ?? 'best';
  }

  Future<void> saveDefaultQuality(String qualityId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_defaultQualityKey, qualityId);
  }
}
