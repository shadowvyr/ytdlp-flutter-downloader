import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../controllers/download_controller.dart';
import '../utils/format_utils.dart';
import '../widgets/media_preview_card.dart';

class HomeScreen extends StatefulWidget {
  final VoidCallback onOpenDownloads;
  final VoidCallback onOpenSettings;

  const HomeScreen({
    super.key,
    required this.onOpenDownloads,
    required this.onOpenSettings,
  });

  @override
  State<HomeScreen> createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen> {
  final TextEditingController _urlController = TextEditingController();
  bool _showErrorDetails = false;
  bool _isEnqueuing = false;

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  /// Called when Android delivers a shared link via ACTION_SEND.
  void receiveSharedText(String text) {
    final extracted = FormatUtils.extractFirstHttpUrl(text) ?? text.trim();
    if (extracted.isEmpty) return;
    _urlController.text = extracted;
    setState(() => _showErrorDetails = false);
    context.read<DownloadController>().fetchUrlInfo(extracted);
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final raw = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (raw.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الحافظة فارغة حالياً')),
      );
      return;
    }

    final extracted = FormatUtils.extractFirstHttpUrl(raw) ?? raw;
    _urlController.text = extracted;
    _urlController.selection = TextSelection.fromPosition(
      TextPosition(offset: extracted.length),
    );
    setState(() => _showErrorDetails = false);
  }

  void _fetch() {
    FocusScope.of(context).unfocus();
    setState(() => _showErrorDetails = false);
    context.read<DownloadController>().fetchUrlInfo(_urlController.text);
  }

  Future<void> _startDownload() async {
    if (_isEnqueuing) return;
    setState(() => _isEnqueuing = true);
    try {
      final added =
          await context.read<DownloadController>().enqueueCurrentMedia();
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            added
                ? 'تمت إضافة الملف إلى قائمة التنزيلات'
                : 'هذا الملف موجود بالفعل في قائمة التنزيلات النشطة',
          ),
          action: SnackBarAction(
            label: 'عرض',
            onPressed: widget.onOpenDownloads,
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isEnqueuing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final state = context.select<
        DownloadController,
        ({
          bool ytdlpAvailable,
          String ytdlpVersion,
          bool hasFfmpeg,
          bool isFetching,
          bool isUpdatingEngine,
          String? fetchError,
          String? fetchErrorDetails,
          bool fetchSuggestsUpdate,
          int activeCount,
          int completedCount,
          String downloadDir,
        })>(
      (c) => (
        ytdlpAvailable: c.ytdlpAvailable,
        ytdlpVersion: c.ytdlpVersion,
        hasFfmpeg: c.hasFfmpeg,
        isFetching: c.isFetchingInfo,
        isUpdatingEngine: c.isUpdatingEngine,
        fetchError: c.fetchError,
        fetchErrorDetails: c.fetchErrorDetails,
        fetchSuggestsUpdate: c.fetchSuggestsUpdate,
        activeCount: c.activeCount,
        completedCount: c.completedCount,
        downloadDir: c.downloadDirectory,
      ),
    );

    final controller = context.read<DownloadController>();
    final preview = context.select<DownloadController, dynamic>(
      (c) => (c.currentPreview, c.selectedFormat),
    );
    final currentPreview = preview.$1;
    final selectedFormat = preview.$2;

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        appBar: AppBar(
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withOpacity(0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.cloud_download_rounded,
                  color: theme.colorScheme.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'منزّل الوسائط',
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      'مدعوم بمحرك yt-dlp',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: ActionChip(
                onPressed: widget.onOpenSettings,
                avatar: Icon(
                  state.ytdlpAvailable
                      ? Icons.check_circle_rounded
                      : Icons.warning_amber_rounded,
                  size: 16,
                  color: state.ytdlpAvailable ? Colors.green : Colors.orange,
                ),
                label: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 110),
                  child: Text(
                    state.ytdlpVersion,
                    style: const TextStyle(fontSize: 11),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                side: BorderSide.none,
                visualDensity: VisualDensity.compact,
              ),
            ),
          ],
        ),
        body: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'أدخل رابط الفيديو أو الصوت',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'يدعم YouTube و TikTok و Instagram ومئات المنصات الأخرى',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: TextField(
                        controller: _urlController,
                        keyboardType: TextInputType.url,
                        textInputAction: TextInputAction.search,
                        autocorrect: false,
                        enableSuggestions: false,
                        onSubmitted: (_) => _fetch(),
                        decoration: InputDecoration(
                          hintText: 'https://...',
                          prefixIcon: const Icon(Icons.link_rounded),
                          suffixIcon: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_urlController.text.isNotEmpty)
                                IconButton(
                                  tooltip: 'مسح',
                                  icon: const Icon(Icons.clear_rounded, size: 18),
                                  onPressed: () {
                                    _urlController.clear();
                                    controller.clearPreview();
                                    setState(() => _showErrorDetails = false);
                                  },
                                ),
                              IconButton(
                                tooltip: 'لصق من الحافظة',
                                icon: const Icon(
                                  Icons.content_paste_rounded,
                                  size: 20,
                                ),
                                onPressed: _pasteFromClipboard,
                              ),
                            ],
                          ),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 48,
                            child: FilledButton.icon(
                              onPressed: state.isFetching ? null : _fetch,
                              icon: state.isFetching
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.search_rounded),
                              label: Text(
                                state.isFetching
                                    ? 'جاري تحليل الرابط...'
                                    : 'جلب المعلومات والجودات',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (state.isFetching) ...[
                          const SizedBox(width: 8),
                          SizedBox(
                            height: 48,
                            child: OutlinedButton(
                              onPressed: controller.cancelFetch,
                              child: const Text('إلغاء'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (state.fetchError != null) ...[
              const SizedBox(height: 14),
              _ErrorCard(
                message: state.fetchError!,
                details: state.fetchErrorDetails,
                suggestsUpdate: state.fetchSuggestsUpdate,
                isUpdating: state.isUpdatingEngine,
                showDetails: _showErrorDetails,
                onToggleDetails: () {
                  setState(() => _showErrorDetails = !_showErrorDetails);
                },
                onUpdateEngine: () async {
                  await controller.updateEngine();
                  if (!mounted) return;
                  final msg = controller.engineUpdateMessage;
                  if (msg != null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(msg)),
                    );
                  }
                  if (controller.engineUpdateSucceeded) {
                    _fetch();
                  }
                },
                onRetry: _fetch,
              ),
            ],
            if (currentPreview != null) ...[
              const SizedBox(height: 18),
              MediaPreviewCard(
                info: currentPreview,
                selectedFormat: selectedFormat,
                hasFfmpeg: state.hasFfmpeg,
                isEnqueuing: _isEnqueuing,
                onSelectFormat: controller.selectFormat,
                onStartDownload: _startDownload,
              ),
            ],
            const SizedBox(height: 18),
            _QuickStatsRow(
              activeCount: state.activeCount,
              completedCount: state.completedCount,
              downloadDir: state.downloadDir,
              onTapStats: widget.onOpenDownloads,
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  final String message;
  final String? details;
  final bool suggestsUpdate;
  final bool isUpdating;
  final bool showDetails;
  final VoidCallback onToggleDetails;
  final VoidCallback onUpdateEngine;
  final VoidCallback onRetry;

  const _ErrorCard({
    required this.message,
    required this.details,
    required this.suggestsUpdate,
    required this.isUpdating,
    required this.showDetails,
    required this.onToggleDetails,
    required this.onUpdateEngine,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasDetails = details != null && details!.trim().isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer.withOpacity(0.45),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.colorScheme.error.withOpacity(0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.error_outline_rounded,
                color: theme.colorScheme.error,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(
                    color: theme.colorScheme.onErrorContainer,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (suggestsUpdate)
                FilledButton.tonalIcon(
                  onPressed: isUpdating ? null : onUpdateEngine,
                  icon: isUpdating
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.system_update_alt_rounded, size: 18),
                  label: Text(
                    isUpdating ? 'جارٍ التحديث...' : 'تحديث محرك yt-dlp',
                  ),
                ),
              TextButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('إعادة المحاولة'),
              ),
              if (hasDetails)
                TextButton.icon(
                  onPressed: onToggleDetails,
                  icon: Icon(
                    showDetails
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 18,
                  ),
                  label: Text(
                    showDetails ? 'إخفاء التفاصيل' : 'التفاصيل التقنية',
                  ),
                ),
            ],
          ),
          if (hasDetails && showDetails) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.25),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: SelectableText(
                      details!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        color: theme.colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: details!));
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('تم نسخ تفاصيل الخطأ')),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 15),
                      label: const Text('نسخ'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _QuickStatsRow extends StatelessWidget {
  final int activeCount;
  final int completedCount;
  final String downloadDir;
  final VoidCallback onTapStats;

  const _QuickStatsRow({
    required this.activeCount,
    required this.completedCount,
    required this.downloadDir,
    required this.onTapStats,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: _StatTile(
                    icon: Icons.downloading_rounded,
                    color: theme.colorScheme.primary,
                    label: 'قيد التنزيل',
                    value: '$activeCount',
                    onTap: onTapStats,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _StatTile(
                    icon: Icons.check_circle_outline_rounded,
                    color: Colors.green,
                    label: 'المكتملة',
                    value: '$completedCount',
                    onTap: onTapStats,
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            Row(
              children: [
                Icon(
                  Icons.folder_outlined,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      downloadDir.isEmpty
                          ? 'مجلد التنزيلات الافتراضي'
                          : downloadDir,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final VoidCallback onTap;

  const _StatTile({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withOpacity(0.1),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      value,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                    ),
                    Text(
                      label,
                      style: const TextStyle(fontSize: 11),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
