import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../models/download_item.dart';
import '../services/storage_service.dart';
import '../services/ytdlp_service.dart';
import '../utils/format_utils.dart';

class DownloadController extends ChangeNotifier {
  final StorageService _storage = StorageService();
  final YtdlpService _ytdlp = YtdlpService();

  final Map<String, int> _lastProgressNotifyMs = {};
  int _fetchRequestId = 0;
  int _listRevision = 0;
  bool _disposed = false;

  List<DownloadItem> _items = [];
  MediaInfo? _currentPreview;
  MediaFormatOption? _selectedFormat;
  bool _isFetchingInfo = false;
  String? _fetchError;
  String? _fetchErrorDetails;
  bool _fetchSuggestsUpdate = false;
  String _downloadDirectory = '';
  bool _hasStoragePermission = true;
  String? _ytdlpVersion;
  bool _ytdlpAvailable = false;
  bool _hasFfmpeg = false;
  String? _ffmpegError;
  bool _isUpdatingEngine = false;
  String? _engineUpdateMessage;
  bool _engineUpdateSucceeded = false;
  ThemeMode _themeMode = ThemeMode.dark;
  int _maxConcurrent = 2;
  String _defaultQuality = 'best';

  Stream<String> get sharedTextStream => _ytdlp.sharedTextStream;

  List<DownloadItem> get items => List.unmodifiable(_items);
  int get listRevision => _listRevision;
  MediaInfo? get currentPreview => _currentPreview;
  MediaFormatOption? get selectedFormat => _selectedFormat;
  bool get isFetchingInfo => _isFetchingInfo;
  String? get fetchError => _fetchError;
  String? get fetchErrorDetails => _fetchErrorDetails;
  bool get fetchSuggestsUpdate => _fetchSuggestsUpdate;
  String get downloadDirectory => _downloadDirectory;
  bool get hasStoragePermission => _hasStoragePermission;
  String get ytdlpPath => _ytdlp.binaryPath;
  String get ytdlpVersion =>
      _ytdlpVersion ?? (_ytdlpAvailable ? 'جاهز' : 'غير متاح');
  String? get rawYtdlpVersion => _ytdlpVersion;
  bool get ytdlpAvailable => _ytdlpAvailable;
  bool get hasFfmpeg => _hasFfmpeg;
  String? get ffmpegError => _ffmpegError;
  bool get isUpdatingEngine => _isUpdatingEngine;
  String? get engineUpdateMessage => _engineUpdateMessage;
  bool get engineUpdateSucceeded => _engineUpdateSucceeded;
  ThemeMode get themeMode => _themeMode;
  int get maxConcurrent => _maxConcurrent;
  String get defaultQuality => _defaultQuality;

  int get activeCount => _items
      .where(
        (e) =>
            e.status == DownloadStatus.downloading ||
            e.status == DownloadStatus.queued,
      )
      .length;

  int get failedOrCanceledCount => _items
      .where(
        (e) =>
            e.status == DownloadStatus.failed ||
            e.status == DownloadStatus.canceled,
      )
      .length;

  List<DownloadItem> get activeItems => _items
      .where(
        (e) =>
            e.status == DownloadStatus.downloading ||
            e.status == DownloadStatus.queued,
      )
      .toList();

  List<DownloadItem> get completedItems =>
      _items.where((e) => e.status == DownloadStatus.completed).toList();

  int get completedCount =>
      _items.where((e) => e.status == DownloadStatus.completed).length;

  DownloadItem? findItemById(String id) {
    for (final item in _items) {
      if (item.id == id) return item;
    }
    return null;
  }

  Future<String?> consumeInitialSharedText() {
    return _ytdlp.consumeInitialSharedText();
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _bumpListRevision() {
    _listRevision++;
  }

  Future<void> initialize() async {
    _items = await _storage.loadHistory();
    _downloadDirectory = await _storage.getDownloadDirectory();
    _hasStoragePermission = await _storage.hasStoragePermission();
    _ytdlp.binaryPath = await _storage.loadBinaryPath();
    _maxConcurrent = await _storage.loadMaxConcurrent();
    _defaultQuality = await _storage.loadDefaultQuality();

    final savedTheme = await _storage.loadThemeMode();
    _themeMode = _parseThemeMode(savedTheme);
    _bumpListRevision();

    await checkYtdlpStatus();
  }

  Future<void> checkYtdlpStatus() async {
    final status = await _ytdlp.getEngineStatus();
    _ytdlpAvailable = status.available;
    _ytdlpVersion = status.version;
    _hasFfmpeg = status.hasFfmpeg;
    _ffmpegError =
        (status.ffmpegError != null && status.ffmpegError!.isNotEmpty)
            ? status.ffmpegError
            : null;
    _safeNotify();
  }

  Future<void> refreshStorageStatus() async {
    _hasStoragePermission = await _storage.hasStoragePermission();
    _downloadDirectory = await _storage.getDownloadDirectory();
    _safeNotify();
  }

  Future<bool> requestStoragePermission() async {
    final granted = await _storage.ensureStoragePermission();
    await refreshStorageStatus();
    return granted;
  }

  void cancelFetch() {
    if (!_isFetchingInfo) return;
    _fetchRequestId++;
    _isFetchingInfo = false;
    _safeNotify();
  }

  Future<void> fetchUrlInfo(String rawInput) async {
    final extracted = FormatUtils.extractFirstHttpUrl(rawInput);
    if (extracted == null) {
      _fetchError =
          'الرجاء إدخال رابط صالح يبدأ بـ http:// أو https:// (أو لصق رسالة مشاركة تحتوي على رابط).';
      _fetchErrorDetails = null;
      _fetchSuggestsUpdate = false;
      _safeNotify();
      return;
    }

    final requestId = ++_fetchRequestId;
    _isFetchingInfo = true;
    _fetchError = null;
    _fetchErrorDetails = null;
    _fetchSuggestsUpdate = false;
    _currentPreview = null;
    _selectedFormat = null;
    _safeNotify();

    try {
      final info = await _ytdlp.fetchMediaInfo(extracted);
      if (requestId != _fetchRequestId) return;

      _currentPreview = info;
      _selectedFormat = info.formats.firstWhere(
        (f) => f.id == _defaultQuality,
        orElse: () => info.formats.first,
      );
      _ytdlpAvailable = true;
    } catch (e) {
      if (requestId != _fetchRequestId) return;
      final formatted = FormatUtils.formatError(e);
      _fetchError = formatted.message;
      _fetchErrorDetails = formatted.details;
      _fetchSuggestsUpdate =
          FormatUtils.isEngineUpdateRecommendedError(formatted.details);
    } finally {
      if (requestId == _fetchRequestId) {
        _isFetchingInfo = false;
        _safeNotify();
      }
    }
  }

  void selectFormat(MediaFormatOption format) {
    if (_selectedFormat?.id == format.id) return;
    _selectedFormat = format;
    _safeNotify();
  }

  void clearPreview() {
    _fetchRequestId++;
    _isFetchingInfo = false;
    _currentPreview = null;
    _selectedFormat = null;
    _fetchError = null;
    _fetchErrorDetails = null;
    _fetchSuggestsUpdate = false;
    _safeNotify();
  }

  /// Returns true if added, false if already queued/downloading or preview missing.
  Future<bool> enqueueCurrentMedia() async {
    final info = _currentPreview;
    final format = _selectedFormat;
    if (info == null || format == null) return false;

    final alreadyActive = _items.any(
      (item) =>
          (item.status == DownloadStatus.queued ||
              item.status == DownloadStatus.downloading) &&
          item.url == info.url &&
          item.ytdlpSelector == format.ytdlpSelector,
    );
    if (alreadyActive) return false;

    await _storage.ensureStoragePermission();
    _downloadDirectory = await _storage.getDownloadDirectory();
    _hasStoragePermission = await _storage.hasStoragePermission();

    final task = DownloadItem(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      url: info.url,
      title: info.title,
      uploader: info.uploader,
      platform: info.platform,
      thumbnailUrl: info.thumbnailUrl,
      formatLabel: format.label,
      ytdlpSelector: format.ytdlpSelector,
      isAudioOnly: format.isAudioOnly,
      extension: format.extension,
      createdAt: DateTime.now(),
      status: DownloadStatus.queued,
    );

    _items.insert(0, task);
    _bumpListRevision();
    await _storage.saveHistory(_items);
    _safeNotify();
    _processQueue();
    return true;
  }

  void _processQueue() {
    final running =
        _items.where((e) => e.status == DownloadStatus.downloading).length;
    if (running >= _maxConcurrent) return;

    final nextQueued =
        _items.where((e) => e.status == DownloadStatus.queued).toList();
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
    _lastProgressNotifyMs.remove(task.id);
    _bumpListRevision();
    _safeNotify();

    try {
      final path = await _ytdlp.startDownload(
        item: task,
        outputDirectory: _downloadDirectory,
        onProgress: (event) {
          if (task.status != DownloadStatus.downloading) return;

          var shouldNotify = false;
          if (event.destinationPath != null &&
              event.destinationPath != task.filePath) {
            task.filePath = event.destinationPath;
            shouldNotify = true;
          }

          final now = DateTime.now().millisecondsSinceEpoch;
          final last = _lastProgressNotifyMs[task.id] ?? 0;
          final isEdge = event.progress == 0.0 || event.progress >= 1.0;

          task.progress = event.progress;
          task.speed = event.speed;
          task.eta = event.eta;

          if (shouldNotify || isEdge || (now - last) >= 120) {
            _lastProgressNotifyMs[task.id] = now;
            _safeNotify();
          }
        },
      );

      if (task.status == DownloadStatus.canceled) {
        return;
      }

      task.status = DownloadStatus.completed;
      task.progress = 1.0;
      task.speed = '';
      task.eta = '';
      if (path != null && path.isNotEmpty) {
        task.filePath = path;
      }
      if (task.filePath != null) {
        try {
          final file = File(task.filePath!);
          if (await file.exists()) {
            task.fileSizeBytes = await file.length();
          }
        } catch (_) {}
      }
    } on DownloadCanceledException {
      if (task.status != DownloadStatus.canceled) {
        task.status = DownloadStatus.canceled;
      }
    } catch (e) {
      if (task.status != DownloadStatus.canceled) {
        task.status = DownloadStatus.failed;
        final formatted = FormatUtils.formatError(e);
        task.errorMessage = '${formatted.message}\n${formatted.details}';
      }
    } finally {
      _lastProgressNotifyMs.remove(task.id);
      _bumpListRevision();
      await _storage.saveHistory(_items);
      _safeNotify();
      _processQueue();
    }
  }

  void cancelTask(DownloadItem task) {
    if (task.status == DownloadStatus.downloading) {
      task.status = DownloadStatus.canceled;
      task.speed = '';
      task.eta = '';
      _ytdlp.cancelDownload(task.id);
    } else if (task.status == DownloadStatus.queued) {
      task.status = DownloadStatus.canceled;
    } else {
      return;
    }
    _bumpListRevision();
    _storage.saveHistory(_items);
    _safeNotify();
    _processQueue();
  }

  void retryTask(DownloadItem task) {
    if (task.status == DownloadStatus.downloading ||
        task.status == DownloadStatus.queued) {
      return;
    }
    task.status = DownloadStatus.queued;
    task.progress = 0.0;
    task.speed = '';
    task.eta = '';
    task.errorMessage = null;
    _bumpListRevision();
    _storage.saveHistory(_items);
    _safeNotify();
    _processQueue();
  }

  void retryAllFailed() {
    var changed = false;
    for (final task in _items) {
      if (task.status == DownloadStatus.failed ||
          task.status == DownloadStatus.canceled) {
        task.status = DownloadStatus.queued;
        task.progress = 0.0;
        task.speed = '';
        task.eta = '';
        task.errorMessage = null;
        changed = true;
      }
    }
    if (!changed) return;
    _bumpListRevision();
    _storage.saveHistory(_items);
    _safeNotify();
    _processQueue();
  }

  Future<bool> removeTask(DownloadItem task, {bool deleteFile = false}) async {
    var fileDeleted = true;
    if (task.status == DownloadStatus.downloading) {
      task.status = DownloadStatus.canceled;
      _ytdlp.cancelDownload(task.id);
    }
    if (deleteFile && task.filePath != null && task.filePath!.isNotEmpty) {
      try {
        final file = File(task.filePath!);
        if (await file.exists()) {
          await file.delete();
        }
      } catch (_) {
        fileDeleted = false;
      }
    }
    _items.removeWhere((e) => e.id == task.id);
    _lastProgressNotifyMs.remove(task.id);
    _bumpListRevision();
    await _storage.saveHistory(_items);
    _safeNotify();
    _processQueue();
    return fileDeleted;
  }

  Future<void> clearCompleted() async {
    final before = _items.length;
    _items.removeWhere((e) => e.status == DownloadStatus.completed);
    if (_items.length == before) return;
    _bumpListRevision();
    await _storage.saveHistory(_items);
    _safeNotify();
  }

  Future<void> clearHistory() async {
    final active = _items
        .where(
          (e) =>
              e.status == DownloadStatus.downloading ||
              e.status == DownloadStatus.queued,
        )
        .toList();
    if (active.length == _items.length) return;
    _items = active;
    _bumpListRevision();
    await _storage.saveHistory(_items);
    _safeNotify();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    await _storage.saveThemeMode(mode.name);
    _safeNotify();
  }

  Future<void> updateEngine() async {
    if (_isUpdatingEngine) return;
    _isUpdatingEngine = true;
    _engineUpdateMessage = null;
    _engineUpdateSucceeded = false;
    _safeNotify();
    try {
      final status = await _ytdlp.updateEngine();
      _engineUpdateMessage = status == null
          ? 'تحديث المحرك متاح على أندرويد فقط.'
          : FormatUtils.formatUpdateStatus(status);
      _engineUpdateSucceeded = status != null;
      await checkYtdlpStatus();
    } catch (e) {
      final formatted = FormatUtils.formatError(e);
      _engineUpdateMessage = 'تعذّر تحديث المحرك: ${formatted.message}';
      _engineUpdateSucceeded = false;
    } finally {
      _isUpdatingEngine = false;
      _safeNotify();
    }
  }

  Future<void> setBinaryPath(String path) async {
    final trimmed = path.trim().isEmpty ? 'yt-dlp' : path.trim();
    _ytdlp.binaryPath = trimmed;
    await _storage.saveBinaryPath(trimmed);
    await checkYtdlpStatus();
  }

  Future<void> setMaxConcurrent(int value) async {
    final clamped = value.clamp(1, 5);
    if (_maxConcurrent == clamped) return;
    _maxConcurrent = clamped;
    await _storage.saveMaxConcurrent(_maxConcurrent);
    _safeNotify();
    _processQueue();
  }

  Future<void> setDefaultQuality(String qualityId) async {
    if (_defaultQuality == qualityId) return;
    _defaultQuality = qualityId;
    await _storage.saveDefaultQuality(qualityId);
    _safeNotify();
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

  @override
  void dispose() {
    _disposed = true;
    _ytdlp.dispose();
    super.dispose();
  }
}
