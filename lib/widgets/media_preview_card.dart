import 'package:flutter/material.dart';

import '../models/download_item.dart';

class MediaPreviewCard extends StatelessWidget {
  final MediaInfo info;
  final MediaFormatOption? selectedFormat;
  final bool hasFfmpeg;
  final bool isEnqueuing;
  final ValueChanged<MediaFormatOption> onSelectFormat;
  final VoidCallback onStartDownload;

  const MediaPreviewCard({
    super.key,
    required this.info,
    required this.selectedFormat,
    required this.hasFfmpeg,
    this.isEnqueuing = false,
    required this.onSelectFormat,
    required this.onStartDownload,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showMp3Warning =
        selectedFormat != null && selectedFormat!.requiresFfmpeg && !hasFfmpeg;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (info.thumbnailUrl != null && info.thumbnailUrl!.isNotEmpty)
            Stack(
              children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Image.network(
                    info.thumbnailUrl!,
                    fit: BoxFit.cover,
                    cacheWidth: 1080,
                    loadingBuilder: (context, child, progress) {
                      if (progress == null) return child;
                      return Container(
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: const Center(
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      );
                    },
                    errorBuilder: (_, __, ___) => Container(
                      color: theme.colorScheme.surfaceContainerHighest,
                      child: const Center(
                        child: Icon(Icons.broken_image_outlined, size: 42),
                      ),
                    ),
                  ),
                ),
                if (info.platform.isNotEmpty)
                  PositionedDirectional(
                    top: 10,
                    start: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.72),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        info.platform,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                PositionedDirectional(
                  bottom: 10,
                  end: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.75),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      info.formattedDuration,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  info.title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      Icons.person_outline_rounded,
                      size: 16,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        info.uploader,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'اختر الجودة أو الصيغة:',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: info.formats.map((format) {
                    final isSelected = selectedFormat?.id == format.id;
                    final sizeText = format.formattedSize;
                    final chipLabel = sizeText.isEmpty
                        ? format.label
                        : '${format.label} • $sizeText';
                    return ChoiceChip(
                      avatar: Icon(
                        format.isAudioOnly
                            ? Icons.music_note_rounded
                            : Icons.videocam_rounded,
                        size: 16,
                      ),
                      label: Text(chipLabel),
                      selected: isSelected,
                      onSelected: (_) => onSelectFormat(format),
                    );
                  }).toList(),
                ),
                if (showMp3Warning) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.amber.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: Colors.amber.withOpacity(0.35),
                      ),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 16,
                          color: Colors.amber,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'تحويل الصوت إلى MP3 يتطلب مكتبة FFmpeg؛ سيتم حفظ الصوت بصيغته الأصلية بدون تحويل.',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton.icon(
                    onPressed:
                        (selectedFormat == null || isEnqueuing)
                            ? null
                            : onStartDownload,
                    icon: isEnqueuing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.download_rounded),
                    label: Text(
                      'بدء التنزيل (${selectedFormat?.label ?? ''})',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
