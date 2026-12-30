import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

  Future<void> _confirmClearHistory(DownloadController controller) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('مسح السجل'),
        content: const Text(
          'سيتم مسح التنزيلات المكتملة والفاشلة والملغاة من القائمة فقط، ولن تُحذف الملفات المحفوظة على جهازك.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('مسح'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.clearHistory();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم مسح السجل')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.select<
        DownloadController,
        ({
          ThemeMode themeMode,
          int maxConcurrent,
          String defaultQuality,
          String ytdlpVersion,
          bool ytdlpAvailable,
          bool hasFfmpeg,
          String? ffmpegError,
          bool isUpdatingEngine,
          String? engineUpdateMessage,
          String downloadDirectory,
          bool hasStoragePermission,
        })>(
      (c) => (
        themeMode: c.themeMode,
        maxConcurrent: c.maxConcurrent,
        defaultQuality: c.defaultQuality,
        ytdlpVersion: c.ytdlpVersion,
        ytdlpAvailable: c.ytdlpAvailable,
        hasFfmpeg: c.hasFfmpeg,
        ffmpegError: c.ffmpegError,
        isUpdatingEngine: c.isUpdatingEngine,
        engineUpdateMessage: c.engineUpdateMessage,
        downloadDirectory: c.downloadDirectory,
        hasStoragePermission: c.hasStoragePermission,
      ),
    );
    final controller = context.read<DownloadController>();
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'الإعدادات',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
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
                    selected: {state.themeMode},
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
                    children: [
                      Expanded(
                        child: Text(
                          'الحد الأقصى للتنزيلات المتزامنة',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Chip(
                        label: Text('${state.maxConcurrent}'),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                  Slider(
                    value: state.maxConcurrent.toDouble(),
                    min: 1,
                    max: 5,
                    divisions: 4,
                    label: '${state.maxConcurrent}',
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
                      _qualityChip(controller, state.defaultQuality, 'best', 'أفضل جودة'),
                      _qualityChip(controller, state.defaultQuality, 'video_1080', '1080p'),
                      _qualityChip(controller, state.defaultQuality, 'video_720', '720p'),
                      _qualityChip(controller, state.defaultQuality, 'video_480', '480p'),
                      _qualityChip(controller, state.defaultQuality, 'audio_m4a', 'صوت M4A'),
                      _qualityChip(controller, state.defaultQuality, 'audio_mp3', 'صوت MP3'),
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
                  const SizedBox(height: 10),
                  _InfoRow(
                    icon: Icons.memory_rounded,
                    color: state.ytdlpAvailable ? Colors.green : Colors.orange,
                    label: 'إصدار yt-dlp',
                    value: state.ytdlpVersion,
                  ),
                  const SizedBox(height: 8),
                  _InfoRow(
                    icon: Icons.merge_type_rounded,
                    color: state.hasFfmpeg ? Colors.green : Colors.amber,
                    label: 'حالة FFmpeg',
                    value: state.hasFfmpeg
                        ? 'مفعّل (دمج + MP3)'
                        : 'غير متاح (جودة مدمجة فقط)',
                  ),
                  if (Platform.isAndroid &&
                      !state.hasFfmpeg &&
                      state.ffmpegError != null &&
                      state.ffmpegError!.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.amber.withOpacity(0.10),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.amber.withOpacity(0.32),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.bug_report_outlined,
                                size: 16,
                                color: Colors.amber,
                              ),
                              const SizedBox(width: 6),
                              const Expanded(
                                child: Text(
                                  'سبب عدم تفعيل FFmpeg:',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.amber,
                                  ),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () async {
                                  await Clipboard.setData(
                                    ClipboardData(text: state.ffmpegError!),
                                  );
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('تم نسخ تفاصيل خطأ FFmpeg'),
                                    ),
                                  );
                                },
                                icon: const Icon(Icons.copy_rounded, size: 15),
                                label: const Text('نسخ'),
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: SelectableText(
                              state.ffmpegError!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontFamily: 'monospace',
                                fontSize: 11,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (Platform.isAndroid) ...[
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: state.isUpdatingEngine
                            ? null
                            : () async {
                                await controller.updateEngine();
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      controller.engineUpdateMessage ??
                                          'انتهى تحديث المحرك.',
                                    ),
                                  ),
                                );
                              },
                        icon: state.isUpdatingEngine
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.system_update_alt_rounded),
                        label: Text(
                          state.isUpdatingEngine
                              ? 'جارٍ تحديث المحرك...'
                              : 'تحديث محرك yt-dlp',
                        ),
                      ),
                    ),
                    if (state.engineUpdateMessage != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        state.engineUpdateMessage!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
          if (!Platform.isAndroid) ...[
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
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: TextField(
                        controller: _binaryController,
                        decoration: const InputDecoration(
                          hintText: 'yt-dlp',
                          prefixIcon: Icon(Icons.terminal_rounded),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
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
                            ),
                          );
                        },
                        icon: const Icon(Icons.save_outlined),
                        label: const Text('حفظ والتحقق'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.folder_outlined),
                  title: const Text('مجلد حفظ الملفات'),
                  subtitle: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      state.downloadDirectory,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  trailing: IconButton(
                    tooltip: 'نسخ المسار',
                    icon: const Icon(Icons.copy_rounded, size: 20),
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: state.downloadDirectory),
                      );
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تم نسخ مسار المجلد')),
                      );
                    },
                  ),
                ),
                if (Platform.isAndroid && !state.hasStoragePermission) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(
                      Icons.security_rounded,
                      color: Colors.orange,
                    ),
                    title: const Text('منح صلاحية الوصول للتخزين'),
                    subtitle: const Text(
                      'مطلوبة لحفظ الملفات مباشرة في مجلد Downloads العام.',
                    ),
                    trailing: FilledButton.tonal(
                      onPressed: () async {
                        final granted =
                            await controller.requestStoragePermission();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              granted
                                  ? 'تم منح صلاحية التخزين بنجاح'
                                  : 'لم تُمنح الصلاحية؛ سيُستخدم مجلد التطبيق الخاص.',
                            ),
                          ),
                        );
                      },
                      child: const Text('منح'),
                    ),
                  ),
                ],
                const Divider(height: 1),
                ListTile(
                  leading: Icon(
                    Icons.delete_sweep_outlined,
                    color: theme.colorScheme.error,
                  ),
                  title: const Text('مسح سجل التنزيلات'),
                  subtitle: const Text('يزيل العناصر غير النشطة من القائمة فقط'),
                  onTap: () => _confirmClearHistory(controller),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _qualityChip(
    DownloadController controller,
    String selectedId,
    String id,
    String label,
  ) {
    return ChoiceChip(
      label: Text(label),
      selected: selectedId == id,
      onSelected: (_) => controller.setDefaultQuality(id),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String value;

  const _InfoRow({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 18, color: color),
        ),
        const SizedBox(width: 8),
        Text(
          '$label:',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            style: TextStyle(color: color, fontWeight: FontWeight.w500),
            maxLines: 2,
            softWrap: true,
            textAlign: TextAlign.end,
          ),
        ),
      ],
    );
  }
}
