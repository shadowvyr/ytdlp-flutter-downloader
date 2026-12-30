import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:provider/provider.dart';

import '../controllers/download_controller.dart';
import '../models/download_item.dart';

class DownloadTaskTile extends StatelessWidget {
  final DownloadItem item;

  const DownloadTaskTile({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final controller = context.read<DownloadController>();
    final theme = Theme.of(context);

    final statusInfo = _getStatusInfo(item.status, theme.colorScheme);
    final pct = (item.progress * 100).clamp(0, 100).toStringAsFixed(0);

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
                            errorBuilder: (_, __, ___) =>
                                _fallbackThumb(statusInfo.color),
                          )
                        : _fallbackThumb(statusInfo.color),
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
                          Icon(statusInfo.icon, size: 14, color: statusInfo.color),
                          const SizedBox(width: 4),
                          Text(
                            statusInfo.label,
                            style: TextStyle(
                              fontSize: 12,
                              color: statusInfo.color,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '• ${item.formatLabel}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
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
                  onPressed: () => controller.removeTask(item),
                ),
              ],
            ),
            if (item.status == DownloadStatus.downloading) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: item.progress > 0 ? item.progress : null,
                  minHeight: 7,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('$pct%', style: theme.textTheme.bodySmall),
                  Text(
                    [
                      if (item.speed.isNotEmpty) item.speed,
                      if (item.eta.isNotEmpty) 'ETA ${item.eta}',
                    ].join('  •  '),
                    textDirection: TextDirection.ltr,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
            if (item.status == DownloadStatus.failed &&
                item.errorMessage != null &&
                item.errorMessage!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                item.errorMessage!,
                style: TextStyle(
                  fontSize: 11,
                  color: theme.colorScheme.error,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (item.status == DownloadStatus.downloading ||
                    item.status == DownloadStatus.queued)
                  TextButton.icon(
                    onPressed: () => controller.cancelTask(item),
                    icon: const Icon(Icons.stop_circle_outlined, size: 18),
                    label: const Text('إلغاء'),
                  ),
                if (item.status == DownloadStatus.failed ||
                    item.status == DownloadStatus.canceled)
                  TextButton.icon(
                    onPressed: () => controller.retryTask(item),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('إعادة المحاولة'),
                  ),
                if (item.status == DownloadStatus.completed &&
                    item.filePath != null) ...[
                  TextButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: item.filePath!),
                      );
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('تم نسخ مسار الملف'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: const Text('نسخ المسار'),
                  ),
                  const SizedBox(width: 6),
                  FilledButton.tonalIcon(
                    onPressed: () => OpenFilex.open(item.filePath!),
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: const Text('فتح'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _fallbackThumb(Color color) {
    return Container(
      color: color.withOpacity(0.15),
      child: Center(
        child: Icon(
          item.isAudioOnly ? Icons.music_note_rounded : Icons.videocam_rounded,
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
