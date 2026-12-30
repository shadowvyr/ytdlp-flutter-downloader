import 'dart:io';

import 'package:flutter/material.dart';

import '../models/download_item.dart';
import '../services/storage_service.dart';
import '../services/ytdlp_service.dart';

class DownloadController extends ChangeNotifier {
  final StorageService _storage = StorageService();
  final YtdlpService _ytdlp = YtdlpService();

  List<DownloadItem> _items = [];
  MediaInfo? _currentPreview;
  MediaFormatOption? _selectedFormat;
  bool _isFetchingInfo = false;
  String? _fetchError;
  String _downloadDirectory = '';
  String _ytdlpVersion = 'غير معروف';
  bool _ytdlpAvailable = false;
  bool _isUpdatingEngine = false;
  String? _engineUpdateMessage;
  ThemeMode _themeMode = ThemeMode.dark;
  int _maxConcurrent = 2;
  String _defaultQuality = 'best';

  List<DownloadItem> get items => List.unmodifiable(_items);
  MediaInfo? get currentPreview => _currentPreview;
  MediaFormatOption? get selectedFormat => _selectedFormat;
  bool get isFetchingInfo => _isFetchingInfo;
  String? get fetchError => _fetchError;
  String get downloadDirectory => _downloadDirectory;
  String get ytdlpPath => _ytdlp.binaryPath;
  String get ytdlpVersion => _ytdlpVersion;
  bool get ytdlpAvailable => _ytdlpAvailable;
  bool get isUpdatingEngine => _isUpdatingEngine;
  String? get engineUpdateMessage => _engineUpdateMessage;
  ThemeMode get themeMode => _themeMode;
  int get maxConcurrent => _maxConcurrent;
  String get defaultQuality => _defaultQuality;

  int get activeCount => _items
      .where((e) =>
          e.status == DownloadStatus.downloading ||
          e.status == DownloadStatus.queued)
      .length;

  List<DownloadItem> get activeItems => _items
      .where((e) =>
          e.status == DownloadStatus.downloading ||
          e.status == DownloadStatus.queued)
      .toList();

  List<DownloadItem> get completedItems =>
      _items.where((e) => e.status == DownloadStatus.completed).toList();

  Future<void> initialize() async {
    _items = await _storage.loadHistory();
    _downloadDirectory = await _storage.getDownloadDirectory();
    _ytdlp.binaryPath = await _storage.loadBinaryPath();
    _maxConcurrent = await _storage.loadMaxConcurrent();
    _defaultQuality = await _storage.loadDefaultQuality();

    final savedTheme = await _storage.loadThemeMode();
    _themeMode = _parseThemeMode(savedTheme);

    await checkYtdlpStatus();
    notifyListeners();
  }

  Future<void> checkYtdlpStatus() async {
    final version = await _ytdlp.getVersion();
    _ytdlpAvailable = version != null;
    _ytdlpVersion = version ?? 'غير مثبت';
    notifyListeners();
  }

  Future<void> fetchUrlInfo(String rawUrl) async {
    final url = rawUrl.trim();
    if (url.isEmpty) {
      _fetchError = 'الرجاء إدخال رابط صالح أولاً.';
      notifyListeners();
      return;
    }

    _isFetchingInfo = true;
    _fetchError = null;
    _currentPreview = null;
    _selectedFormat = null;
    notifyListeners();

    try {
      final info = await _ytdlp.fetchMediaInfo(url);
      _currentPreview = info;
      _selectedFormat = info.formats.firstWhere(
        (f) => f.id == _defaultQuality,
        orElse: () => info.formats.first,
      );
    } catch (e) {
      _fetchError = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _isFetchingInfo = false;
      notifyListeners();
    }
  }

  void selectFormat(MediaFormatOption format) {
    _selectedFormat = format;
    notifyListeners();
  }

  void clearPreview() {
    _currentPreview = null;
    _selectedFormat = null;
    _fetchError = null;
    notifyListeners();
  }

  Future<void> enqueueCurrentMedia() async {
    final info = _currentPreview;
    final format = _selectedFormat;
    if (info == null || format == null) return;

    await _storage.ensureStoragePermission();

    final task = DownloadItem(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      url: info.url,
      title: info.title,
      uploader: info.uploader,
      thumbnailUrl: info.thumbnailUrl,
      formatLabel: format.label,
      ytdlpSelector: format.ytdlpSelector,
      isAudioOnly: format.isAudioOnly,
      extension: format.extension,
      createdAt: DateTime.now(),
      status: DownloadStatus.queued,
    );

    _items.insert(0, task);
    await _storage.saveHistory(_items);
    notifyListeners();
    _processQueue();
  }

  void _processQueue() {
    final running = _items
        .where((e) => e.status == DownloadStatus.downloading)
        .length;
    if (running >= _maxConcurrent) return;

    final nextQueued = _items.where((e) => e.status == DownloadStatus.queued).toList();
    if (nextQueued.isEmpty) return;

    final slotsAvailable = _maxConcurrent - running;
    for (final task in nextQueued.take(slotsAvailable)) {
      _startTask(task);
    }
  }

  Future<void> _startTask(DownloadItem task) async {
    task.status = DownloadStatus.downloading;
    task.progress = 0.0;
    task.speed = '';
    task.eta = '';
    task.errorMessage = null;
    notifyListeners();

    try {
      final path = await _ytdlp.startDownload(
        item: task,
        outputDirectory: _downloadDirectory,
        onProgress: (event) {
          task.progress = event.progress;
          task.speed = event.speed;
          task.eta = event.eta;
          if (event.destinationPath != null) {
            task.filePath = event.destinationPath;
          }
          notifyListeners();
        },
      );

      if (task.status == DownloadStatus.canceled) {
        return;
      }

      task.status = DownloadStatus.completed;
      task.progress = 1.0;
      task.speed = '';
      task.eta = '';
      if (path != null) {
        task.filePath = path;
      }
    } catch (e) {
      if (task.status != DownloadStatus.canceled) {
        task.status = DownloadStatus.failed;
        task.errorMessage = e.toString().replaceFirst('Exception: ', '');
      }
    } finally {
      await _storage.saveHistory(_items);
      notifyListeners();
      _processQueue();
    }
  }

  void cancelTask(DownloadItem task) {
    if (task.status == DownloadStatus.downloading) {
      task.status = DownloadStatus.canceled;
      _ytdlp.cancelDownload(task.id);
    } else if (task.status == DownloadStatus.queued) {
      task.status = DownloadStatus.canceled;
    }
    _storage.saveHistory(_items);
    notifyListeners();
    _processQueue();
  }

  void retryTask(DownloadItem task) {
    task.status = DownloadStatus.queued;
    task.progress = 0.0;
    task.speed = '';
    task.eta = '';
    task.errorMessage = null;
    _storage.saveHistory(_items);
    notifyListeners();
    _processQueue();
  }

  Future<void> removeTask(DownloadItem task, {bool deleteFile = false}) async {
    if (task.status == DownloadStatus.downloading) {
      _ytdlp.cancelDownload(task.id);
    }
    if (deleteFile && task.filePath != null) {
      final file = File(task.filePath!);
      if (await file.exists()) {
        await file.delete();
      }
    }
    _items.removeWhere((e) => e.id == task.id);
    await _storage.saveHistory(_items);
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    await _storage.saveThemeMode(mode.name);
    notifyListeners();
  }

  Future<void> updateEngine() async {
    if (_isUpdatingEngine) return;
    _isUpdatingEngine = true;
    _engineUpdateMessage = null;
    notifyListeners();
    try {
      final status = await _ytdlp.updateEngine();
      _engineUpdateMessage = status == null
          ? 'تحديث المحرك متاح على أندرويد فقط.'
          : 'اكتمل فحص التحديث: $status';
      await checkYtdlpStatus();
    } catch (e) {
      _engineUpdateMessage = 'تعذر تحديث المحرك: ${e.toString().replaceFirst('Exception: ', '')}';
    } finally {
      _isUpdatingEngine = false;
      notifyListeners();
    }
  }

  Future<void> setBinaryPath(String path) async {
    final trimmed = path.trim().isEmpty ? 'yt-dlp' : path.trim();
    _ytdlp.binaryPath = trimmed;
    await _storage.saveBinaryPath(trimmed);
    await checkYtdlpStatus();
  }

  Future<void> setMaxConcurrent(int value) async {
    _maxConcurrent = value.clamp(1, 5);
    await _storage.saveMaxConcurrent(_maxConcurrent);
    notifyListeners();
    _processQueue();
  }

  Future<void> setDefaultQuality(String qualityId) async {
    _defaultQuality = qualityId;
    await _storage.saveDefaultQuality(qualityId);
    notifyListeners();
  }

  ThemeMode _parseThemeMode(String value) {
    switch (value) {
      case 'light':
        return ThemeMode.light;
      case 'system':
        return ThemeMode.system;
      default:
        return ThemeMode.dark;
    }
  }
}
