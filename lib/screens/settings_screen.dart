import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../controllers/download_controller.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _binaryController;

  @override
  void initState() {
    super.initState();
    _binaryController = TextEditingController(
      text: context.read<DownloadController>().ytdlpPath,
    );
  }

  @override
  void dispose() {
    _binaryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<DownloadController>();
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'الإعدادات',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'المظهر',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.dark,
                        icon: Icon(Icons.dark_mode_outlined),
                        label: Text('داكن'),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        icon: Icon(Icons.light_mode_outlined),
                        label: Text('فاتح'),
                      ),
                      ButtonSegment(
                        value: ThemeMode.system,
                        icon: Icon(Icons.brightness_auto_outlined),
                        label: Text('النظام'),
                      ),
                    ],
                    selected: {controller.themeMode},
                    onSelectionChanged: (set) {
                      controller.setThemeMode(set.first);
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'الحد الأقصى للتنزيلات المتزامنة',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Chip(
                        label: Text('${controller.maxConcurrent}'),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                  Slider(
                    value: controller.maxConcurrent.toDouble(),
                    min: 1,
                    max: 5,
                    divisions: 4,
                    label: '${controller.maxConcurrent}',
                    onChanged: (v) => controller.setMaxConcurrent(v.round()),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'الجودة الافتراضية',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _qualityChip(controller, 'best', 'أفضل جودة'),
                      _qualityChip(controller, 'video_1080', '1080p'),
                      _qualityChip(controller, 'video_720', '720p'),
                      _qualityChip(controller, 'audio_m4a', 'صوت M4A'),
                      _qualityChip(controller, 'audio_mp3', 'صوت MP3'),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'محرك التنزيل',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text('الإصدار الحالي: ${controller.ytdlpVersion}'),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: controller.isUpdatingEngine
                          ? null
                          : () async {
                              await controller.updateEngine();
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    controller.engineUpdateMessage ?? 'انتهى تحديث المحرك.',
                                  ),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            },
                      icon: controller.isUpdatingEngine
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.system_update_alt),
                      label: Text(
                        controller.isUpdatingEngine
                            ? 'جارٍ تحديث المحرك...'
                            : 'تحديث محرك yt-dlp',
                      ),
                    ),
                  ),
                  if (controller.engineUpdateMessage != null) ...[
                    const SizedBox(height: 8),
                    Text(controller.engineUpdateMessage!),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'مسار أداة yt-dlp',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _binaryController,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                      hintText: 'yt-dlp',
                      prefixIcon: Icon(Icons.terminal_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () async {
                            await controller.setBinaryPath(_binaryController.text);
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  controller.ytdlpAvailable
                                      ? 'تم التحقق: yt-dlp ${controller.ytdlpVersion}'
                                      : 'لم يتم العثور على yt-dlp في هذا المسار',
                                ),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                          icon: const Icon(Icons.save_outlined),
                          label: const Text('حفظ والتحقق'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.folder_outlined),
              title: const Text('مجلد حفظ الملفات'),
              subtitle: Text(
                controller.downloadDirectory,
                textDirection: TextDirection.ltr,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _qualityChip(
    DownloadController controller,
    String id,
    String label,
  ) {
    return ChoiceChip(
      label: Text(label),
      selected: controller.defaultQuality == id,
      onSelected: (_) => controller.setDefaultQuality(id),
    );
  }
}
