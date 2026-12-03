import 'package:material_ui/material_ui.dart' hide Icons;
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_info.dart';
import 'uyou_style.dart';

/// 关于页：软件信息、免责声明、仓库、开源许可与逐版本更新记录。
class UyouAboutPage extends StatelessWidget {
  const UyouAboutPage({super.key});

  static const repoUrl = 'https://github.com/LoveI-Livo/LanCloud-Dual';
  static const releasesUrl = '$repoUrl/releases';

  Future<void> _open(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        title: const Text('关于'),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          24 + MediaQuery.viewPaddingOf(context).bottom,
        ),
        children: [
          const SizedBox(height: 8),
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Image.asset(
                'assets/images/logo/app_icon.png',
                width: 84,
                height: 84,
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(
              '蓝奏云优享',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Center(
            child: Text(
              '版本 $appVersion ($appBuild)',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 18),
          UyouCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '这是什么',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '蓝奏云优享版（ilanzou.com）的非官方第三方客户端，'
                  '用于管理自己的优享版账号与网盘文件。',
                  style: TextStyle(
                    height: 1.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          UyouCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '免责声明',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '本应用与蓝奏云官方无任何关联，也不是官方产品。'
                  '账号、文件、会员权益与使用风险由使用者自行承担。'
                  '请遵守蓝奏云服务条款和所在地法律，仅用于管理本人账号与文件。'
                  '应用不会把账号密码发送到除蓝奏云接口以外的服务器。',
                  style: TextStyle(
                    height: 1.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          UyouCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                UyouRow(
                  title: '项目仓库',
                  subtitle: repoUrl,
                  onTap: () => _open(repoUrl),
                ),
                const Divider(height: 1, indent: 14, endIndent: 14),
                UyouRow(
                  title: '安装包与版本发布',
                  subtitle: releasesUrl,
                  onTap: () => _open(releasesUrl),
                ),
                const Divider(height: 1, indent: 14, endIndent: 14),
                UyouRow(
                  title: '开源许可',
                  subtitle: '第三方组件与素材许可证',
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: '蓝奏云优享',
                    applicationVersion: '$appVersion ($appBuild)',
                    applicationLegalese: '非官方第三方客户端',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
            child: Text(
              '更新记录',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          UyouCard(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Column(
              children: [
                for (final note in _notes) _ReleaseTile(note: note),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Center(
            child: Text(
              '蓝奏云优享 · $appVersion ($appBuild)',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant.withValues(alpha: 0.55),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static const List<_ReleaseNote> _notes = [
    _ReleaseNote(
      version: '26.5.2',
      date: '2026-11-23',
      items: [
        '空间显示改为单值：10T+10G 显示 10.01T，1T+10G 显示 1.01T，不再拆成两个单位',
        '会员真实空间每 30 秒自动刷新一次，回到前台立即刷新，不写死容量',
        '普通版与优享版账号存储彻底隔离，修复登录一个另一个被挤下线',
        '删除设置页重复的会员空间行、项目仓库行、我的页重复设置入口',
        '设置页移除会覆盖真实容量的空间/单文件文案编辑，会员权益开关全部保留',
      ],
    ),
    _ReleaseNote(
      version: '26.5.1',
      date: '2026-11-23',
      items: [
        '设置页按功能分区折叠，账号与会员默认展开，其余点开再看',
        '空间容量接入接口并在传输完成后刷新',
        '文件页筛选标签改为自动换行，不再需要左右滑动',
        '新增传输页：上传 / 下载进度、暂停、继续、重试、删除',
        '清理缓存覆盖临时文件、图片缓存与 WebView 缓存，保留账号信息',
        '首页、我的、文件页、设置页在传输完成后自动刷新容量',
      ],
    ),
    _ReleaseNote(
      version: '26.5.0',
      date: '2026-11-23',
      items: [
        '修复下载「缺失参数」：补上 appToken 与 enable=0，下载直链恢复',
        '下载 / 上传支持自由限速，分片大小可选 4–32MB',
        '新增音频、文档、压缩包、代码等格式选择，不支持的格式自动打包 zip 上传',
        '文件页新增格式筛选、全选、文件详情与更完整的类型图标',
        '首页问候语、会员卡、统计、快捷项、最近文件可单独开关，新增 3 种封面渐变',
        '我的页权益完整展示，会员名称 / 空间 / 单文件 / 速度文案与 6 项权益均可自定义',
        '设置页重做：主题、颜色、封面、圆角、字号、底栏、首页、文件页、我的页面全部可改',
        '新增存储与缓存：显示缓存大小、重新统计、一键清理临时文件',
        '新增关于页、免责声明、仓库地址、开源许可与逐版本折叠更新记录',
      ],
    ),
    _ReleaseNote(
      version: '26.4.0',
      date: '2026-11-22',
      items: [
        '全新黑色三角图标，应用名改为蓝奏云优享',
        '包名改为 com.lancloud.uyou.app，可与旧版共存',
        '独立设置页、头像与昵称可点击修改',
        '重做悬浮底栏，修复底栏遮挡',
        '会员单文件 10GB，分片直传',
      ],
    ),
    _ReleaseNote(
      version: '26.3.2',
      date: '2026-11-22',
      items: ['新增会员回收站与在线预览'],
    ),
    _ReleaseNote(
      version: '26.3.1',
      date: '2026-11-21',
      items: ['修正优享会员识别与 10T 空间换算'],
    ),
    _ReleaseNote(
      version: '26.3.0',
      date: '2026-11-20',
      items: ['专做优享版，加入优享会员 10T 空间与基础网盘操作'],
    ),
    _ReleaseNote(
      version: '26.2.0',
      date: '2026-11-18',
      items: ['双版本基础：普通版与优享版账号'],
    ),
  ];
}

class _ReleaseNote {
  const _ReleaseNote({
    required this.version,
    required this.date,
    required this.items,
  });

  final String version;
  final String date;
  final List<String> items;
}

class _ReleaseTile extends StatelessWidget {
  const _ReleaseTile({required this.note});

  final _ReleaseNote note;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExpansionTile(
      shape: const Border(),
      collapsedShape: const Border(),
      tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      childrenPadding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
      title: Text(
        note.version,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        note.date,
        style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
      ),
      children: [
        for (final item in note.items)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('· ', style: TextStyle(color: scheme.primary)),
                Expanded(
                  child: Text(
                    item,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.45,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
