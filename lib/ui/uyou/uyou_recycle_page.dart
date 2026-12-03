import 'package:material_ui/material_ui.dart' hide Icons;

import '../../core/api/ilanzou_client.dart';
import '../../core/api/models.dart';
import '../app_icons.dart';
import 'uyou_style.dart';

/// 优享会员回收站：列表、恢复、彻底删除、清空。
class UyouRecyclePage extends StatefulWidget {
  const UyouRecyclePage({super.key, required this.client});

  final IlanzouClient client;

  @override
  State<UyouRecyclePage> createState() => _UyouRecyclePageState();
}

class _UyouRecyclePageState extends State<UyouRecyclePage> {
  List<LzFile> _files = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final files = await widget.client.recycleFiles();
      if (mounted) {
        setState(() {
          _files = files;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  Future<void> _restore(LzFile file) async {
    try {
      await widget.client.restoreFromRecycle(file.id);
      await _load();
      _toast('已恢复「${file.name}」');
    } catch (e) {
      _toast('恢复失败：$e');
    }
  }

  Future<void> _purge(LzFile file) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('彻底删除'),
        content: Text('「${file.name}」删除后无法恢复，确定吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('彻底删除'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.client.purgeFromRecycle(file.id);
      await _load();
      _toast('已彻底删除');
    } catch (e) {
      _toast('删除失败：$e');
    }
  }

  Future<void> _empty() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('清空回收站'),
        content: const Text('回收站内全部文件都会被彻底删除，无法恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.client.emptyRecycle();
      await _load();
      _toast('回收站已清空');
    } catch (e) {
      _toast('清空失败：$e');
    }
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        title: const Text('回收站'),
        actions: [
          if (_files.isNotEmpty)
            TextButton(
              onPressed: _empty,
              child: Text(
                '清空',
                style: TextStyle(color: scheme.error),
              ),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '回收站读取失败\n$_error',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: _load, child: const Text('重试')),
                  ],
                ),
              ),
            )
          : _files.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.delete_outline,
                    size: 48,
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '回收站是空的',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                itemCount: _files.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final file = _files[i];
                  return UyouCard(
                    padding: EdgeInsets.zero,
                    child: ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(22),
                      ),
                      leading: Container(
                        width: 40,
                        height: 40,
                        decoration: UyouStyle.iconTile(UyouStyle.orange),
                        child: const Icon(
                          Icons.insert_drive_file_outlined,
                          color: UyouStyle.orange,
                          size: 21,
                        ),
                      ),
                      title: Text(
                        file.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        file.time.isEmpty
                            ? file.size
                            : '${file.size} · ${file.time}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: '恢复',
                            onPressed: () => _restore(file),
                            icon: const Icon(Icons.settings_backup_restore),
                          ),
                          IconButton(
                            tooltip: '彻底删除',
                            onPressed: () => _purge(file),
                            icon: Icon(
                              Icons.delete_sweep_outlined,
                              color: scheme.error,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}
