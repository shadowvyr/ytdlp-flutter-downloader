import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:provider/provider.dart';

import '../controllers/download_controller.dart';
import '../models/download_item.dart';

class DownloadTaskTile extends StatelessWidget {
  final String taskId;

  const DownloadTaskTile({super.key, required this.taskId});

  Future<void> _openFile(BuildContext context, String path) async {
    final file = File(path);
    if (!await file.exists()) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('الملف غير موجود أو تم نقله من مكانه'),
        ),
      );
      return;
    }

    final result = await OpenFilex.open(path);
    if (!context.mounted) return;
    if (result.type != ResultType.done) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.message.isNotEmpty
                ? 'تعذّر فتح الملف: ${result.message}'
                : 'لا يوجد تطبيق متاح لفتح هذا النوع من الملفات',
          ),
        ),
      );
    }
  }

  Future<void> _confirmRemove(
    BuildContext context,
    DownloadController controller,
    DownloadItem item,
  ) async {
    final canDeleteFile =
        item.status == DownloadStatus.completed &&
        item.filePath != null &&
        item.filePath!.isNotEmpty;

    bool deleteFile = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            item.status == DownloadStatus.downloading
                ? 'إلغاء وحذف التنزيل؟'
                : 'حذف من القائمة؟',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              if (canDeleteFile) ...[
                const SizedBox(height: 12),
                CheckboxListTile(
                  value: deleteFile,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text('حذف الملف من ذاكرة الجهاز أيضاً'),
                  onChanged: (v) =>
                      setDialogState(() => deleteFile = v ?? false),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('تراجع'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حذف'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      final deletedOk = await controller.removeTask(
        item,
        deleteFile: canDeleteFile && deleteFile,
      );
      if (canDeleteFile && deleteFile && !deletedOk && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تمت إزالة العنصر لكن تعذّر حذف الملف من الجهاز'),
          ),
        );
      }
    }
  }

  void _showErrorDialog(BuildContext context, String rawError) {
    final parts = rawError.split('\n');
    final summary = parts.first;
    final details = parts.length > 1 ? parts.sublist(1).join('\n').trim() : '';

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تفاصيل الخطأ'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(summary),
              if (details.isNotEmpty) ...[
                const SizedBox(height: 12),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: SelectableText(
                    details,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: rawError));
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('تم نسخ تفاصيل الخطأ')),
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('نسخ'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = context.select<
        DownloadController,
        ({
          DownloadStatus status,
          double progress,
          String speed,
          String eta,
          String? filePath,
          String? errorMessage,
          int? fileSizeBytes,
        })?>(
      (c) {
        final found = c.findItemById(taskId);
        if (found == null) return null;
        return (
          status: found.status,
          progress: found.progress,
          speed: found.speed,
          eta: found.eta,
          filePath: found.filePath,
          errorMessage: found.errorMessage,
          fileSizeBytes: found.fileSizeBytes,
        );
      },
    );

    if (snapshot == null) return const SizedBox.shrink();

    final controller = context.read<DownloadController>();
    final item = controller.findItemById(taskId);
    if (item == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final statusInfo = _getStatusInfo(snapshot.status, theme.colorScheme);
    final pct = (snapshot.progress * 100).clamp(0, 100).toStringAsFixed(0);
    final summaryError = snapshot.errorMessage?.split('\n').first ?? '';
    final fileSizeLabel = item.formattedFileSize;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 68,
                    height: 52,
                    child: item.thumbnailUrl != null &&
                            item.thumbnailUrl!.isNotEmpty
                        ? Image.network(
                            item.thumbnailUrl!,
                            fit: BoxFit.cover,
                            cacheWidth: 200,
                            errorBuilder: (_, __, ___) =>
                                _fallbackThumb(item.isAudioOnly, statusInfo.color),
                          )
                        : _fallbackThumb(item.isAudioOnly, statusInfo.color),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            statusInfo.icon,
                            size: 14,
                            color: statusInfo.color,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            statusInfo.label,
                            style: TextStyle(
                              fontSize: 12,
                              color: statusInfo.color,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              [
                                '• ${item.formatLabel}',
                                if (fileSizeLabel.isNotEmpty) fileSizeLabel,
                              ].join(' • '),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'حذف',
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  onPressed: () => _confirmRemove(context, controller, item),
                ),
              ],
            ),
            if (snapshot.status == DownloadStatus.downloading) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: snapshot.progress > 0 ? snapshot.progress : null,
                  minHeight: 7,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('$pct%', style: theme.textTheme.bodySmall),
                  Flexible(
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        [
                          if (snapshot.speed.isNotEmpty) snapshot.speed,
                          if (snapshot.eta.isNotEmpty) 'ETA ${snapshot.eta}',
                        ].join('  •  '),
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
            if ((snapshot.status == DownloadStatus.failed ||
                    snapshot.status == DownloadStatus.canceled) &&
                summaryError.isNotEmpty) ...[
              const SizedBox(height: 8),
              InkWell(
                onTap: snapshot.status == DownloadStatus.failed
                    ? () => _showErrorDialog(context, snapshot.errorMessage!)
                    : null,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    summaryError,
                    style: TextStyle(
                      fontSize: 12,
                      color: snapshot.status == DownloadStatus.failed
                          ? theme.colorScheme.error
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.end,
                children: [
                  if (snapshot.status == DownloadStatus.downloading ||
                      snapshot.status == DownloadStatus.queued)
                    TextButton.icon(
                      onPressed: () => controller.cancelTask(item),
                      icon: const Icon(Icons.stop_circle_outlined, size: 18),
                      label: const Text('إلغاء'),
                    ),
                  if (snapshot.status == DownloadStatus.failed &&
                      snapshot.errorMessage != null)
                    TextButton.icon(
                      onPressed: () =>
                          _showErrorDialog(context, snapshot.errorMessage!),
                      icon: const Icon(Icons.info_outline_rounded, size: 18),
                      label: const Text('التفاصيل'),
                    ),
                  if (snapshot.status == DownloadStatus.failed ||
                      snapshot.status == DownloadStatus.canceled)
                    TextButton.icon(
                      onPressed: () => controller.retryTask(item),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('إعادة المحاولة'),
                    ),
                  if (snapshot.status == DownloadStatus.completed &&
                      snapshot.filePath != null &&
                      snapshot.filePath!.isNotEmpty) ...[
                    TextButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(text: snapshot.filePath!),
                        );
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('تم نسخ مسار الملف')),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: const Text('نسخ المسار'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () => _openFile(context, snapshot.filePath!),
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: const Text('فتح'),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _fallbackThumb(bool isAudioOnly, Color color) {
    return Container(
      color: color.withOpacity(0.15),
      child: Center(
        child: Icon(
          isAudioOnly ? Icons.music_note_rounded : Icons.videocam_rounded,
          color: color,
        ),
      ),
    );
  }

  ({String label, IconData icon, Color color}) _getStatusInfo(
    DownloadStatus status,
    ColorScheme scheme,
  ) {
    switch (status) {
      case DownloadStatus.queued:
        return (
          label: 'في الانتظار',
          icon: Icons.schedule_rounded,
          color: Colors.amber,
        );
      case DownloadStatus.downloading:
        return (
          label: 'جاري التنزيل',
          icon: Icons.downloading_rounded,
          color: scheme.primary,
        );
      case DownloadStatus.completed:
        return (
          label: 'مكتمل',
          icon: Icons.check_circle_rounded,
          color: Colors.green,
        );
      case DownloadStatus.failed:
        return (
          label: 'فشل',
          icon: Icons.error_outline_rounded,
          color: scheme.error,
        );
      case DownloadStatus.canceled:
        return (
          label: 'ملغي',
          icon: Icons.cancel_outlined,
          color: Colors.grey,
        );
    }
  }
}
