import 'package:material_ui/material_ui.dart' hide Icons;

import '../../core/uyou_transfer_manager.dart';
import '../app_icons.dart';
import 'uyou_style.dart';

/// 上传 / 下载任务中心：进度、暂停、继续、重试、删除。
class UyouTransfersPage extends StatefulWidget {
  const UyouTransfersPage({super.key});

  @override
  State<UyouTransfersPage> createState() => _UyouTransfersPageState();
}

class _UyouTransfersPageState extends State<UyouTransfersPage> {
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        title: const Text('传输'),
        actions: [
          IconButton(
            tooltip: '清除已完成',
            onPressed: UyouTransferManager.instance.clearFinished,
            icon: const Icon(Icons.cleaning_services_outlined),
          ),
        ],
      ),
      body: AnimatedBuilder(
        animation: UyouTransferManager.instance,
        builder: (context, _) {
          final all = UyouTransferManager.instance.tasks;
          final tasks = switch (_filter) {
            'upload' => all
                .where((task) => task.kind == UyouTransferKind.upload)
                .toList(),
            'download' => all
                .where((task) => task.kind == UyouTransferKind.download)
                .toList(),
            'running' => all.where((task) => task.isActive).toList(),
            _ => all,
          };
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _chip(context, 'all', '全部'),
                    _chip(context, 'running', '进行中'),
                    _chip(context, 'upload', '上传'),
                    _chip(context, 'download', '下载'),
                  ],
                ),
              ),
              Expanded(
                child: tasks.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.swap_vert,
                              size: 44,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              '暂无传输任务',
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          0,
                          16,
                          24 + MediaQuery.viewPaddingOf(context).bottom,
                        ),
                        itemCount: tasks.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) =>
                            _taskCard(context, tasks[index]),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _chip(BuildContext context, String value, String label) {
    final scheme = Theme.of(context).colorScheme;
    final selected = _filter == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      onSelected: (_) => setState(() => _filter = value),
      selectedColor: scheme.primary.withValues(alpha: 0.14),
      labelStyle: TextStyle(
        fontSize: 12,
        color: selected ? scheme.primary : scheme.onSurfaceVariant,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
    );
  }

  Widget _taskCard(BuildContext context, UyouTransferTask task) {
    final scheme = Theme.of(context).colorScheme;
    final uploading = task.kind == UyouTransferKind.upload;
    return UyouCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: UyouStyle.iconTile(
                  uploading ? UyouStyle.blue : UyouStyle.green,
                ),
                child: Icon(
                  uploading
                      ? Icons.cloud_upload_outlined
                      : Icons.cloud_download,
                  size: 20,
                  color: uploading ? UyouStyle.blue : UyouStyle.green,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      task.statusText,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: task.state == UyouTransferState.failed
                            ? scheme.error
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              _actions(context, task),
            ],
          ),
          if (task.state == UyouTransferState.running ||
              task.state == UyouTransferState.paused ||
              task.state == UyouTransferState.failed) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: task.state == UyouTransferState.failed
                    ? 0
                    : task.progress,
                minHeight: 4,
                backgroundColor: scheme.surfaceContainerHigh,
              ),
            ),
            if (task.sizeText.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                task.sizeText,
                style: TextStyle(
                  fontSize: 11,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _actions(BuildContext context, UyouTransferTask task) {
    if (task.state == UyouTransferState.running) {
      return IconButton(
        tooltip: '暂停',
        onPressed: () => UyouTransferManager.instance.pause(task.id),
        icon: const Icon(Icons.pause),
      );
    }
    if (task.state == UyouTransferState.paused) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: '继续',
            onPressed: () => UyouTransferManager.instance.resume(task.id),
            icon: const Icon(Icons.play_arrow),
          ),
          IconButton(
            tooltip: '删除',
            onPressed: () => UyouTransferManager.instance.remove(task.id),
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      );
    }
    if (task.state == UyouTransferState.failed ||
        task.state == UyouTransferState.canceled) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: '重试',
            onPressed: () => UyouTransferManager.instance.retry(task.id),
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: '删除',
            onPressed: () => UyouTransferManager.instance.remove(task.id),
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      );
    }
    return IconButton(
      tooltip: '删除记录',
      onPressed: () => UyouTransferManager.instance.remove(task.id),
      icon: const Icon(Icons.close),
    );
  }
}
