
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' hide Icons;
import 'package:path/path.dart' as p;

import '../core/account_state.dart';
import '../core/api/ilanzou_client.dart';
import '../core/api/models.dart';
import '../core/api/uyou_session.dart';
import '../core/data/account_store.dart';
import '../core/media_picker.dart';
import '../core/upload_formats.dart';
import '../core/uyou_member_mode.dart';
import '../core/uyou_preferences.dart';
import '../core/uyou_transfer_manager.dart';
import 'app_icons.dart';
import 'uyou/uyou_style.dart';
import 'uyou/uyou_transfers_page.dart';

/// 优享版网盘页：搜索、排序、列表/网格、多选、移动、批量下载、会员上限上传。
class UyouDrivePage extends ConsumerStatefulWidget {
  const UyouDrivePage({super.key, this.tabIndex, this.initialAction});

  final int? tabIndex;

  /// 从首页快捷入口进来时要自动执行的动作：
  /// `file` / `image` / `video` / `folder` / `folder:<id>:<name>`。
  final String? initialAction;

  @override
  ConsumerState<UyouDrivePage> createState() => _UyouDrivePageState();
}

enum _SortMode { name, size, time }

class _UyouDrivePageState extends ConsumerState<UyouDrivePage> {
  final List<PathNode> _path = [PathNode(id: '0', name: '根目录')];
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _selected = {};

  List<LzFolder> _folders = [];
  List<LzFile> _files = [];
  IlanzouProfile? _profile;
  bool _loading = true;
  String? _error;
  bool _searching = false;
  bool _grid = false;
  bool _selecting = false;
  _SortMode _sort = _SortMode.name;
  String _typeFilter = 'all';
  bool _ranInitialAction = false;

  String get _folderId => _path.last.id;

  Account? get _account => ref.read(accountStateProvider).store.active;

  IlanzouClient? get _client {
    final account = _account;
    if (account == null || !account.isUyou) return null;
    try {
      return ref.read(uyouSessionProvider).clientFor(account);
    } catch (_) {
      return null;
    }
  }

  int _storageVersion = UyouTransferManager.instance.storageVersion;
  int _profileVersion = UyouTransferManager.instance.profileVersion;

  @override
  void initState() {
    super.initState();
    UyouTransferManager.instance.addListener(_onTransfers);
    final prefs = UyouPreferences.current;
    _grid = prefs.defaultGrid;
    _sort = switch (prefs.defaultSort) {
      'size' => _SortMode.size,
      'time' => _SortMode.time,
      _ => _SortMode.name,
    };
    UyouPreferences.notifier.addListener(_onPrefsChanged);
    _load().then((_) => _runInitialAction());
  }

  void _onPrefsChanged() {
    if (mounted) setState(() {});
  }

  void _onTransfers() {
    final manager = UyouTransferManager.instance;
    final storageChanged = manager.storageVersion != _storageVersion;
    final profileChanged = manager.profileVersion != _profileVersion;
    _storageVersion = manager.storageVersion;
    _profileVersion = manager.profileVersion;
    if (storageChanged) {
      _load(silent: true);
    } else if (profileChanged) {
      _refreshProfile();
    }
  }

  Future<void> _refreshProfile() async {
    final client = _client;
    if (client == null) return;
    try {
      final profile = await client.profile(
        _account?.uid.replaceFirst('uyou_', '') ?? '',
      );
      if (mounted) setState(() => _profile = profile);
    } catch (_) {}
  }

  @override
  void dispose() {
    UyouTransferManager.instance.removeListener(_onTransfers);
    UyouPreferences.notifier.removeListener(_onPrefsChanged);
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    final client = _client;
    if (client == null) {
      setState(() {
        _loading = false;
        _error = '请先登录优享版账号';
      });
      return;
    }
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final result = await client.list(_folderId);
      IlanzouProfile? profile;
      try {
        profile = await client.profile(
          _account?.uid.replaceFirst('uyou_', '') ?? '',
        );
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _folders = result.folders;
        _files = result.files;
        _profile = profile;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is IlanzouException ? e.message : '$e';
      });
    }
  }

  Future<void> _runInitialAction() async {
    if (_ranInitialAction) return;
    _ranInitialAction = true;
    final action = widget.initialAction;
    if (action == null || action.isEmpty) return;
    if (action.startsWith('folder:')) {
      final parts = action.split(':');
      if (parts.length >= 3) {
        setState(() {
          _path.add(PathNode(id: parts[1], name: parts.sublist(2).join(':')));
        });
        await _load();
      }
      return;
    }
    switch (action) {
      case 'file':
        await _pickFiles();
      case 'image':
        await _pickMedia(MediaKind.image);
      case 'video':
        await _pickMedia(MediaKind.video);
      case 'audio':
        await _pickByGroup('上传音频', UyouUploadFormats.extensionsFor('音频'));
      case 'doc':
        await _pickByGroup('上传文档', UyouUploadFormats.extensionsFor('文档'));
      case 'archive':
        await _pickByGroup('上传压缩包', UyouUploadFormats.extensionsFor('压缩包'));
      case 'code':
        await _pickByGroup('上传代码/字体', [
          ...UyouUploadFormats.extensionsFor('代码'),
          ...UyouUploadFormats.extensionsFor('字体'),
        ]);
      case 'folder':
        await _newFolder();
    }
  }

  // MARK: - 排序 / 过滤

  List<LzFolder> get _visibleFolders {
    if (_typeFilter != 'all') return const [];
    final q = _searchController.text.trim().toLowerCase();
    final list = q.isEmpty
        ? [..._folders]
        : _folders.where((f) => f.name.toLowerCase().contains(q)).toList();
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  List<LzFile> get _visibleFiles {
    final q = _searchController.text.trim().toLowerCase();
    var list = q.isEmpty
        ? [..._files]
        : _files.where((f) => f.name.toLowerCase().contains(q)).toList();
    if (_typeFilter != 'all') {
      list = list.where((f) => _filterOf(f.name) == _typeFilter).toList();
    }
    switch (_sort) {
      case _SortMode.name:
        list.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
      case _SortMode.size:
        list.sort((a, b) => _sizeOf(b.size).compareTo(_sizeOf(a.size)));
      case _SortMode.time:
        list.sort((a, b) => b.time.compareTo(a.time));
    }
    return list;
  }

  String _filterOf(String name) {
    final group = UyouUploadFormats.groupOf(name);
    return switch (group) {
      '图片' => 'image',
      '视频' => 'video',
      '音频' => 'audio',
      '文档' => 'doc',
      '压缩包' => 'archive',
      _ => 'other',
    };
  }

  int _sizeOf(String text) {
    final match = RegExp(r'([0-9.]+)').firstMatch(text);
    final value = match == null ? 0.0 : double.tryParse(match.group(1)!) ?? 0;
    final t = text.toUpperCase();
    if (t.contains('G')) return (value * 1024 * 1024 * 1024).round();
    if (t.contains('M')) return (value * 1024 * 1024).round();
    if (t.contains('K')) return (value * 1024).round();
    return value.round();
  }

  // MARK: - 导航

  void _enterFolder(LzFolder folder) {
    setState(() {
      _path.add(PathNode(id: folder.id, name: folder.name));
      _selected.clear();
      _selecting = false;
    });
    _load();
  }

  void _goBack() {
    if (_path.length <= 1) return;
    setState(() {
      _path.removeLast();
      _selected.clear();
      _selecting = false;
    });
    _load();
  }

  void _toggleSelect(String key) {
    setState(() {
      if (_selected.contains(key)) {
        _selected.remove(key);
      } else {
        _selected.add(key);
      }
      _selecting = _selected.isNotEmpty;
    });
  }

  // MARK: - UI

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final embedded = widget.tabIndex != null;
    final safeBottom = MediaQuery.viewPaddingOf(context).bottom;
    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _selecting ? _selectionBar(context) : _topBar(context),
            if (_searching && !_selecting) _searchBar(context),
            if (!_loading && _error == null) _infoStrip(context),
            if (!_loading && _error == null) _filterBar(context),
            Expanded(child: _body(context)),
          ],
        ),
      ),
      floatingActionButton: _selecting
          ? null
          : Padding(
              padding: EdgeInsets.only(
                bottom: embedded ? 112 + safeBottom : 20,
                right: embedded ? 8 : 0,
              ),
              child: FloatingActionButton(
                tooltip: '上传 / 新建',
                onPressed: () => _showUploadMenu(context),
                child: const Icon(Icons.add),
              ),
            ),
    );
  }

  Widget _topBar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 2),
      child: Row(
        children: [
          if (_path.length > 1)
            IconButton(icon: const Icon(Icons.arrow_back), onPressed: _goBack)
          else
            const SizedBox(width: 8),
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _searching = !_searching),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _path.length > 1 ? _path.last.name : '我的文件',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                  ),
                  if (_path.length > 1)
                    Text(
                      _path.map((e) => e.name).join(' / '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: '传输',
            onPressed: _openTransfers,
            icon: const Icon(Icons.swap_vert),
          ),
          IconButton(
            tooltip: '搜索',
            onPressed: () => setState(() => _searching = !_searching),
            icon: const Icon(Icons.search),
          ),
          PopupMenuButton<String>(
            tooltip: '更多',
            icon: const Icon(Icons.more_horiz),
            onSelected: (value) {
              switch (value) {
                case 'name':
                  setState(() => _sort = _SortMode.name);
                case 'size':
                  setState(() => _sort = _SortMode.size);
                case 'time':
                  setState(() => _sort = _SortMode.time);
                case 'layout':
                  setState(() => _grid = !_grid);
                case 'refresh':
                  _load();
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'name', child: Text('按名称排序')),
              const PopupMenuItem(value: 'size', child: Text('按大小排序')),
              const PopupMenuItem(value: 'time', child: Text('按时间排序')),
              PopupMenuItem(
                value: 'layout',
                child: Text(_grid ? '切换为列表' : '切换为网格'),
              ),
              const PopupMenuItem(value: 'refresh', child: Text('刷新')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _searchBar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
      child: TextField(
        controller: _searchController,
        autofocus: true,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          hintText: '搜索当前文件夹',
          prefixIcon: const Icon(Icons.search, size: 20),
          suffixIcon: IconButton(
            icon: const Icon(Icons.close, size: 18),
            onPressed: () {
              _searchController.clear();
              setState(() => _searching = false);
            },
          ),
          filled: true,
          fillColor: scheme.surfaceContainerHigh,
          isDense: true,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  Widget _infoStrip(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final vip = _profile?.isVip ?? true;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Row(
        children: [
          UyouPill(
            label: vip ? '会员 · ${UyouMemberMode.limitText}' : '免费 · 100MB',
            color: vip ? UyouStyle.vipGold : scheme.onSurfaceVariant,
            icon: Icons.workspace_premium_outlined,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${_visibleFolders.length} 个文件夹 · ${_visibleFiles.length} 个文件'
              '${_profile != null && _profile!.totalBytes > 0 ? ' · ${_profile!.usedText} / ${_profile!.totalText}' : ''}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          if (_folders.isNotEmpty || _files.isNotEmpty)
            TextButton(
              onPressed: () => setState(() => _selecting = true),
              child: const Text('多选'),
            ),
        ],
      ),
    );
  }

  Widget _filterBar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const items = [
      ('all', '全部'),
      ('image', '图片'),
      ('video', '视频'),
      ('audio', '音频'),
      ('doc', '文档'),
      ('archive', '压缩包'),
      ('other', '其他'),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final item in items)
            InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () => setState(() {
                _typeFilter = item.$1;
                _selected.clear();
              }),
              child: AnimatedContainer(
                duration: Duration(
                  milliseconds: UyouPreferences.current.animations ? 180 : 0,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: _typeFilter == item.$1
                      ? scheme.primary.withValues(alpha: 0.14)
                      : scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: _typeFilter == item.$1
                        ? scheme.primary.withValues(alpha: 0.28)
                        : Colors.transparent,
                  ),
                ),
                child: Text(
                  item.$2,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: _typeFilter == item.$1
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: _typeFilter == item.$1
                        ? scheme.primary
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openTransfers() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const UyouTransfersPage()),
    );
  }

  Widget _selectionBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => setState(() {
              _selected.clear();
              _selecting = false;
            }),
          ),
          Text(
            '已选 ${_selected.length} 项',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          IconButton(
            tooltip: '全选',
            onPressed: _selectAllVisible,
            icon: const Icon(Icons.select_all),
          ),
          const Spacer(),
          IconButton(
            tooltip: '下载',
            onPressed: _selected.isEmpty ? null : _downloadSelected,
            icon: const Icon(Icons.download_outlined),
          ),
          IconButton(
            tooltip: '移动',
            onPressed: _selected.isEmpty ? null : _moveSelected,
            icon: const Icon(Icons.drive_file_move_outline),
          ),
          IconButton(
            tooltip: '删除',
            onPressed: _selected.isEmpty ? null : _deleteSelected,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return ListView(
        children: [
          const SizedBox(height: 80),
          Icon(Icons.cloud_off, size: 44, color: scheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(_error!, textAlign: TextAlign.center),
            ),
          ),
          Center(
            child: FilledButton.tonal(
              onPressed: _load,
              child: const Text('重试'),
            ),
          ),
        ],
      );
    }
    final folders = _visibleFolders;
    final files = _visibleFiles;
    if (folders.isEmpty && files.isEmpty) {
      return ListView(
        children: [
          const SizedBox(height: 100),
          Icon(
            Icons.folder_open_outlined,
            size: 48,
            color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(
              _searchController.text.isEmpty ? '这里还没有文件' : '没有匹配的文件',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: _grid ? _gridBody(folders, files) : _listBody(folders, files),
    );
  }

  Widget _listBody(List<LzFolder> folders, List<LzFile> files) {
    final embedded = widget.tabIndex != null;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        12,
        2,
        12,
        embedded ? 110 + MediaQuery.viewPaddingOf(context).bottom : 28,
      ),
      children: [
        for (final folder in folders) _folderTile(folder),
        for (final file in files) _fileTile(file),
      ],
    );
  }

  Widget _gridBody(List<LzFolder> folders, List<LzFile> files) {
    final items = <Widget>[
      for (final folder in folders) _gridFolder(folder),
      for (final file in files) _gridFile(file),
    ];
    final embedded = widget.tabIndex != null;
    return GridView.builder(
      padding: EdgeInsets.fromLTRB(
        12,
        4,
        12,
        embedded ? 110 + MediaQuery.viewPaddingOf(context).bottom : 28,
      ),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.45,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) => items[i],
    );
  }

  Widget _folderTile(LzFolder folder) {
    final scheme = Theme.of(context).colorScheme;
    final prefs = UyouPreferences.current;
    final key = 'd:${folder.id}';
    final selected = _selected.contains(key);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: UyouCard(
        padding: EdgeInsets.zero,
        child: ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          dense: prefs.compactList,
          visualDensity: prefs.compactList
              ? const VisualDensity(vertical: -3)
              : VisualDensity.standard,
          selected: selected,
          selectedTileColor: scheme.primary.withValues(alpha: 0.08),
          leading: Container(
            width: prefs.compactList ? 34 : 40,
            height: prefs.compactList ? 34 : 40,
            decoration: UyouStyle.iconTile(UyouStyle.indigo),
            child: Icon(
              selected ? Icons.check_circle : Icons.folder,
              color: UyouStyle.indigo,
              size: 21,
            ),
          ),
          title: ExpandableText(
            folder.name,
            threshold: 20,
            collapsedLines: 1,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          subtitle: ExpandableText(
            folder.desc.isEmpty ? '文件夹' : folder.desc,
            threshold: 28,
            collapsedLines: 1,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          trailing: _selecting
              ? null
              : _menu(
                  onDownload: null,
                  onRename: () => _renameFolder(folder),
                  onDelete: () => _deleteFolder(folder),
                  onMove: () => _moveOne(folder.id, isFolder: true),
                ),
          onTap: () {
            if (_selecting) {
              _toggleSelect(key);
            } else {
              _enterFolder(folder);
            }
          },
          onLongPress: () => _toggleSelect(key),
        ),
      ),
    );
  }

  Widget _fileTile(LzFile file) {
    final scheme = Theme.of(context).colorScheme;
    final prefs = UyouPreferences.current;
    final key = 'f:${file.id}';
    final selected = _selected.contains(key);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: UyouCard(
        padding: EdgeInsets.zero,
        child: ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          dense: prefs.compactList,
          visualDensity: prefs.compactList
              ? const VisualDensity(vertical: -3)
              : VisualDensity.standard,
          selected: selected,
          selectedTileColor: scheme.primary.withValues(alpha: 0.08),
          leading: Container(
            width: prefs.compactList ? 34 : 40,
            height: prefs.compactList ? 34 : 40,
            decoration: UyouStyle.iconTile(UyouStyle.blue),
            child: Icon(
              selected ? Icons.check_circle : Icons.insert_drive_file_outlined,
              color: UyouStyle.blue,
              size: 21,
            ),
          ),
          title: Row(
            children: [
              Flexible(
                child: ExpandableText(
                  _displayName(file.name),
                  threshold: 18,
                  collapsedLines: 1,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
              const SizedBox(width: 6),
              const UyouPill(label: '优享', color: UyouStyle.indigo),
            ],
          ),
          subtitle: Text(
            '${file.size} · ${file.time}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          trailing: _selecting
              ? null
              : _menu(
                  onDownload: () => _downloadFiles([file]),
                  onPreview:
                      _isPreviewable(file.name)
                          ? () => _previewFile(file)
                          : null,
                  onDetails: () => _showFileDetails(file),
                  onRename: () => _renameFile(file),
                  onDelete: () => _deleteFile(file),
                  onMove: () => _moveOne(file.id, isFolder: false),
                  onCopyLink: () => _copyLink(file),
                ),
          onTap: () {
            if (_selecting) {
              _toggleSelect(key);
            } else {
              _downloadFiles([file]);
            }
          },
          onLongPress: () => _toggleSelect(key),
        ),
      ),
    );
  }

  Widget _gridFolder(LzFolder folder) {
    final key = 'd:${folder.id}';
    final selected = _selected.contains(key);
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: () => _selecting ? _toggleSelect(key) : _enterFolder(folder),
      onLongPress: () => _toggleSelect(key),
      child: UyouCard(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: UyouStyle.iconTile(UyouStyle.indigo),
                  child: Icon(
                    selected ? Icons.check_circle : Icons.folder,
                    color: UyouStyle.indigo,
                    size: 20,
                  ),
                ),
                const Spacer(),
                if (selected)
                  const Icon(
                    Icons.check_circle,
                    color: UyouStyle.indigo,
                    size: 18,
                  ),
              ],
            ),
            const Spacer(),
            Text(
              folder.name,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 2),
            Text(
              '文件夹',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _gridFile(LzFile file) {
    final key = 'f:${file.id}';
    final selected = _selected.contains(key);
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: () => _selecting ? _toggleSelect(key) : _downloadFiles([file]),
      onLongPress: () => _toggleSelect(key),
      child: UyouCard(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: UyouStyle.iconTile(UyouStyle.blue),
                  child: Icon(
                    selected
                        ? Icons.check_circle
                        : Icons.insert_drive_file_outlined,
                    color: UyouStyle.blue,
                    size: 20,
                  ),
                ),
                const Spacer(),
                const UyouPill(label: '优享', color: UyouStyle.indigo),
              ],
            ),
            const Spacer(),
            Text(
              _displayName(file.name),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 2),
            Text(
              file.size,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _menu({
    VoidCallback? onDownload,
    VoidCallback? onPreview,
    VoidCallback? onDetails,
    VoidCallback? onRename,
    VoidCallback? onDelete,
    VoidCallback? onMove,
    VoidCallback? onCopyLink,
  }) {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert),
      onSelected: (value) {
        switch (value) {
          case 'download':
            onDownload?.call();
          case 'preview':
            onPreview?.call();
          case 'details':
            onDetails?.call();
          case 'rename':
            onRename?.call();
          case 'delete':
            onDelete?.call();
          case 'move':
            onMove?.call();
          case 'link':
            onCopyLink?.call();
        }
      },
      itemBuilder: (context) => [
        if (onDownload != null)
          const PopupMenuItem(value: 'download', child: Text('下载')),
        if (onPreview != null)
          const PopupMenuItem(value: 'preview', child: Text('在线预览')),
        if (onCopyLink != null)
          const PopupMenuItem(value: 'link', child: Text('复制直链')),
        if (onDetails != null)
          const PopupMenuItem(value: 'details', child: Text('文件详情')),
        const PopupMenuItem(value: 'rename', child: Text('重命名')),
        const PopupMenuItem(value: 'move', child: Text('移动到…')),
        const PopupMenuItem(value: 'delete', child: Text('删除')),
      ],
    );
  }

  // MARK: - 上传

  Future<void> _showUploadMenu(BuildContext context) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.upload_file_outlined),
              title: const Text('上传文件'),
              onTap: () => Navigator.of(context).pop('file'),
            ),
            ListTile(
              leading: const Icon(Icons.image_outlined),
              title: const Text('上传照片'),
              onTap: () => Navigator.of(context).pop('image'),
            ),
            ListTile(
              leading: const Icon(Icons.movie_outlined),
              title: const Text('上传视频'),
              onTap: () => Navigator.of(context).pop('video'),
            ),
            ListTile(
              leading: const Icon(Icons.music_note_outlined),
              title: const Text('上传音频'),
              onTap: () => Navigator.of(context).pop('audio'),
            ),
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: const Text('上传文档'),
              onTap: () => Navigator.of(context).pop('doc'),
            ),
            ListTile(
              leading: const Icon(Icons.folder_zip_outlined),
              title: const Text('上传压缩包'),
              onTap: () => Navigator.of(context).pop('archive'),
            ),
            ListTile(
              leading: const Icon(Icons.code_outlined),
              title: const Text('上传代码/字体'),
              onTap: () => Navigator.of(context).pop('code'),
            ),
            ListTile(
              leading: const Icon(Icons.create_new_folder_outlined),
              title: const Text('新建文件夹'),
              onTap: () => Navigator.of(context).pop('folder'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'file':
        await _pickFiles();
      case 'image':
        await _pickMedia(MediaKind.image);
      case 'video':
        await _pickMedia(MediaKind.video);
      case 'audio':
        await _pickByGroup('上传音频', UyouUploadFormats.extensionsFor('音频'));
      case 'doc':
        await _pickByGroup('上传文档', UyouUploadFormats.extensionsFor('文档'));
      case 'archive':
        await _pickByGroup('上传压缩包', UyouUploadFormats.extensionsFor('压缩包'));
      case 'code':
        await _pickByGroup('上传代码/字体', [
          ...UyouUploadFormats.extensionsFor('代码'),
          ...UyouUploadFormats.extensionsFor('字体'),
        ]);
      case 'folder':
        await _newFolder();
    }
  }

  Future<void> _pickFiles() async {
    final picked = await FilePicker.pickFiles();
    final paths = [
      for (final file in picked)
        if (file.path != null && file.path!.isNotEmpty) file.path!,
    ];
    await _uploadPaths(paths, dialogTitle: '上传到优享版');
  }

  Future<void> _pickByGroup(String label, List<String> extensions) async {
    try {
      final picked = await FilePicker.pickFiles(
        dialogTitle: label,
        type: FileType.custom,
        allowedExtensions: extensions,
      );
      final paths = [
        for (final file in picked)
          if (file.path != null && file.path!.isNotEmpty) file.path!,
      ];
      await _uploadPaths(paths, dialogTitle: label);
    } catch (e) {
      if (!mounted) return;
      _toast('$label失败：$e');
    }
  }

  Future<void> _pickMedia(MediaKind kind) async {
    try {
      final media = await MediaPicker.pick(kind);
      await _uploadPaths([
        for (final item in media) item.path,
      ], dialogTitle: '上传到优享版');
    } catch (e) {
      if (!mounted) return;
      _toast('相册打开失败：$e');
    }
  }

  Future<void> _uploadPaths(
    List<String> paths, {
    required String dialogTitle,
  }) async {
    final client = _client;
    if (client == null || paths.isEmpty) return;
    UyouTransferManager.instance.addUploads(
      client: client,
      paths: paths,
      folderId: _folderId,
    );
    _toast('已加入上传队列，可在「传输」查看进度');
    await _openTransfers();
  }

  // MARK: - 下载

  Future<void> _downloadSelected() async {
    final files = [
      for (final file in _files)
        if (_selected.contains('f:${file.id}')) file,
    ];
    if (files.isNotEmpty) await _downloadFiles(files);
  }

  Future<void> _downloadFiles(List<LzFile> files) async {
    final client = _client;
    if (client == null || files.isEmpty) return;
    UyouTransferManager.instance.addDownloads(client: client, files: files);
    _toast('已加入下载队列，可在「传输」查看进度');
    await _openTransfers();
  }

  bool _isPreviewable(String name) => UyouUploadFormats.isPreviewable(name);

  String _displayName(String name) {
    if (UyouPreferences.current.showExtensions) return name;
    final dot = name.lastIndexOf('.');
    return dot <= 0 ? name : name.substring(0, dot);
  }

  void _selectAllVisible() {
    final keys = [
      for (final folder in _visibleFolders) 'd:${folder.id}',
      for (final file in _visibleFiles) 'f:${file.id}',
    ];
    setState(() {
      if (_selected.length == keys.length && keys.isNotEmpty) {
        _selected.clear();
      } else {
        _selected
          ..clear()
          ..addAll(keys);
      }
    });
  }

  Future<void> _previewFile(LzFile file) async {
    final client = _client;
    if (client == null) return;
    try {
      final url = await client.downloadUrl(file.id);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _UyouPreviewPage(title: file.name, url: url),
        ),
      );
    } catch (e) {
      _toast('预览失败：$e');
    }
  }

  Future<void> _showFileDetails(LzFile file) async {
    final scheme = Theme.of(context).colorScheme;
    final rows = <(String, String)>[
      ('文件名', file.name),
      ('大小', file.size),
      ('修改时间', file.time),
      ('格式', p.extension(file.name).replaceFirst('.', '').toUpperCase()),
      ('分类', UyouUploadFormats.groupOf(file.name)),
      ('可预览', _isPreviewable(file.name) ? '是' : '否'),
      ('下载次数', '${file.downs}'),
      ('提取码', file.hasPwd ? '有' : '无'),
      ('文件 ID', file.id),
      ('所在目录', _path.map((e) => e.name).join(' / ')),
    ];
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '文件详情',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.55,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final row in rows)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 74,
                                child: Text(
                                  row.$1,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: SelectableText(
                                  row.$2,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop();
                    _downloadFiles([file]);
                  },
                  icon: const Icon(Icons.download_outlined),
                  label: const Text('下载'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _copyLink(LzFile file) async {
    final client = _client;
    if (client == null) return;
    try {
      final url = await client.downloadUrl(file.id);
      await Clipboard.setData(ClipboardData(text: url));
      _toast('下载直链已复制');
    } catch (e) {
      _toast('获取直链失败：$e');
    }
  }

  // MARK: - 编辑

  Future<void> _newFolder() async {
    final name = await _askName(title: '新建文件夹', hint: '文件夹名称');
    if (name == null) return;
    try {
      await _client?.mkdir(_folderId, name);
      await _load();
    } catch (e) {
      _toast('新建失败：$e');
    }
  }

  Future<void> _renameFolder(LzFolder folder) async {
    final name = await _askName(
      title: '重命名',
      hint: folder.name,
      initial: folder.name,
    );
    if (name == null || name == folder.name) return;
    try {
      await _client?.rename(folder.id, isFolder: true, name: name);
      await _load();
    } catch (e) {
      _toast('重命名失败：$e');
    }
  }

  Future<void> _renameFile(LzFile file) async {
    final name = await _askName(
      title: '重命名',
      hint: file.name,
      initial: file.name,
    );
    if (name == null || name == file.name) return;
    try {
      await _client?.rename(file.id, isFolder: false, name: name);
      await _load();
    } catch (e) {
      _toast('重命名失败：$e');
    }
  }

  Future<void> _deleteFolder(LzFolder folder) async {
    if (!await _confirm('删除文件夹「${folder.name}」？')) return;
    try {
      await _client?.remove(folder.id, isFolder: true);
      await _load();
    } catch (e) {
      _toast('删除失败：$e');
    }
  }

  Future<void> _deleteFile(LzFile file) async {
    if (!await _confirm('删除文件「${file.name}」？')) return;
    try {
      await _client?.remove(file.id, isFolder: false);
      await _load();
    } catch (e) {
      _toast('删除失败：$e');
    }
  }

  Future<void> _deleteSelected() async {
    final ids = _selected.toList();
    if (ids.isEmpty) return;
    if (!await _confirm('删除选中的 ${ids.length} 项？')) return;
    final client = _client;
    if (client == null) return;
    try {
      for (final key in ids) {
        final isFolder = key.startsWith('d:');
        await client.remove(key.substring(2), isFolder: isFolder);
      }
      setState(() {
        _selected.clear();
        _selecting = false;
      });
      await _load();
    } catch (e) {
      _toast('删除失败：$e');
    }
  }

  Future<void> _moveSelected() async {
    final ids = _selected.toList();
    if (ids.isEmpty) return;
    final target = await _pickTargetFolder();
    if (target == null) return;
    final client = _client;
    if (client == null) return;
    try {
      for (final key in ids) {
        await client.move(
          key.substring(2),
          isFolder: key.startsWith('d:'),
          targetFolderId: target.id,
        );
      }
      setState(() {
        _selected.clear();
        _selecting = false;
      });
      _toast('已移动到「${target.name}」');
      await _load();
    } catch (e) {
      _toast('移动失败：$e');
    }
  }

  Future<void> _moveOne(String id, {required bool isFolder}) async {
    final target = await _pickTargetFolder();
    if (target == null) return;
    try {
      await _client?.move(id, isFolder: isFolder, targetFolderId: target.id);
      _toast('已移动到「${target.name}」');
      await _load();
    } catch (e) {
      _toast('移动失败：$e');
    }
  }

  /// 目标文件夹选择器：自己维护一条路径，可以逐层进入。
  Future<PathNode?> _pickTargetFolder() {
    final client = _client;
    if (client == null) return Future.value(null);
    final stack = [PathNode(id: '0', name: '根目录')];
    List<LzFolder> folders = [];
    return showDialog<PathNode>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialog) {
          Future<void> load() async {
            try {
              final list = await client.list(stack.last.id);
              setDialog(() => folders = list.folders);
            } catch (_) {}
          }

          if (folders.isEmpty) load();
          return AlertDialog(
            title: const Text('移动到'),
            content: SizedBox(
              width: 360,
              height: 400,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    stack.map((e) => e.name).join(' / '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView(
                      children: [
                        if (stack.length > 1)
                          ListTile(
                            leading: const Icon(Icons.arrow_back),
                            title: const Text('返回上一级'),
                            onTap: () {
                              setDialog(() => stack.removeLast());
                              load();
                            },
                          ),
                        for (final folder in folders)
                          ListTile(
                            leading: const Icon(Icons.folder),
                            title: Text(
                              folder.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () {
                              setDialog(
                                () => stack.add(
                                  PathNode(id: folder.id, name: folder.name),
                                ),
                              );
                              load();
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(stack.last),
                child: const Text('移动到这里'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<String?> _askName({
    required String title,
    required String hint,
    String initial = '',
  }) async {
    final controller = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final text = controller.text.trim();
              Navigator.of(context).pop(text.isEmpty ? null : text);
            },
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  Future<bool> _confirm(String message) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }
}


class _UyouPreviewPage extends StatelessWidget {
  const _UyouPreviewPage({required this.title, required this.url});

  final String title;
  final String url;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: InAppWebView(
        initialUrlRequest: URLRequest(url: WebUri(url)),
        initialSettings: InAppWebViewSettings(
          allowsInlineMediaPlayback: true,
          mediaPlaybackRequiresUserGesture: false,
          useShouldOverrideUrlLoading: false,
        ),
      ),
    );
  }
}
