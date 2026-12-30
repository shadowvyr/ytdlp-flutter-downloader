import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../controllers/download_controller.dart';
import '../widgets/download_task_tile.dart';

class DownloadsScreen extends StatelessWidget {
  const DownloadsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Only rebuild lists when list membership, order, or status changes —
    // individual progress ticks rebuild only their own DownloadTaskTile.
    context.select<DownloadController, int>((c) => c.listRevision);
    final controller = context.read<DownloadController>();

    final allIds = controller.items.map((e) => e.id).toList();
    final activeIds = controller.activeItems.map((e) => e.id).toList();
    final completedIds = controller.completedItems.map((e) => e.id).toList();
    final hasFailed = controller.failedOrCanceledCount > 0;
    final hasCompleted = completedIds.isNotEmpty;

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            'التنزيلات',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          actions: [
            if (hasFailed || hasCompleted)
              PopupMenuButton<String>(
                tooltip: 'خيارات القائمة',
                onSelected: (value) async {
                  if (value == 'retry_failed') {
                    controller.retryAllFailed();
                  } else if (value == 'clear_completed') {
                    await controller.clearCompleted();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('تم مسح التنزيلات المكتملة من السجل'),
                      ),
                    );
                  }
                },
                itemBuilder: (_) => [
                  if (hasFailed)
                    const PopupMenuItem(
                      value: 'retry_failed',
                      child: Row(
                        children: [
                          Icon(Icons.refresh_rounded, size: 20),
                          SizedBox(width: 10),
                          Text('إعادة محاولة الفاشلة'),
                        ],
                      ),
                    ),
                  if (hasCompleted)
                    const PopupMenuItem(
                      value: 'clear_completed',
                      child: Row(
                        children: [
                          Icon(Icons.cleaning_services_outlined, size: 20),
                          SizedBox(width: 10),
                          Text('مسح المكتملة من السجل'),
                        ],
                      ),
                    ),
                ],
              ),
          ],
          bottom: TabBar(
            tabs: [
              Tab(text: 'الكل (${allIds.length})'),
              Tab(text: 'النشطة (${activeIds.length})'),
              Tab(text: 'المكتملة (${completedIds.length})'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _DownloadsList(taskIds: allIds),
            _DownloadsList(taskIds: activeIds),
            _DownloadsList(taskIds: completedIds),
          ],
        ),
      ),
    );
  }
}

class _DownloadsList extends StatelessWidget {
  final List<String> taskIds;

  const _DownloadsList({required this.taskIds});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (taskIds.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.inbox_outlined,
                size: 64,
                color: theme.colorScheme.onSurfaceVariant.withOpacity(0.5),
              ),
              const SizedBox(height: 16),
              Text(
                'لا توجد تنزيلات هنا حالياً',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'أضف رابطاً من الصفحة الرئيسية لبدء التنزيل',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant.withOpacity(0.8),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      itemCount: taskIds.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final id = taskIds[index];
        return DownloadTaskTile(
          key: ValueKey(id),
          taskId: id,
        );
      },
    );
  }
}
