import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' hide Icons;
import 'package:url_launcher/url_launcher.dart';

import '../../core/account_state.dart';
import '../../core/api/ilanzou_client.dart';
import '../../core/api/uyou_session.dart';
import '../../core/data/account_store.dart';
import '../app_icons.dart';
import 'uyou_style.dart';

/// 只服务优享版（ilanzou.com）的登录页：没有普通版的网页/Cookie 入口。
class UyouLoginPage extends ConsumerStatefulWidget {
  const UyouLoginPage({super.key, this.popOnSuccess = false});

  /// 从「我的 → 添加账号」进来时置 true：登录成功后关掉这一页。
  final bool popOnSuccess;

  @override
  ConsumerState<UyouLoginPage> createState() => _UyouLoginPageState();
}

class _UyouLoginPageState extends ConsumerState<UyouLoginPage> {
  final TextEditingController _account = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final FocusNode _passwordFocus = FocusNode();
  bool _loading = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _account.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final account = _account.text.trim();
    final password = _password.text;
    if (account.isEmpty || password.isEmpty) {
      setState(() => _error = '请填写优享版账号和密码');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final client = IlanzouClient();
      final profile = await client.login(account, password);
      client.accountName = profile.account;
      final uid = 'uyou_${profile.account}';
      final credentials = UyouCredentials(
        token: client.token,
        uuid: client.uuid,
        userId: profile.userId,
        account: profile.account,
        password: password,
      );
      final store = ref.read(accountStateProvider).store;
      await store.upsert(
        Account(
          uid: uid,
          cookie: credentials.encode(),
          nickname: profile.nickname,
          level: profile.isVip ? '会员' : '免费',
          kind: AccountKind.uyou,
        ),
      );
      ref.read(uyouSessionProvider).put(uid, client);
      ref.read(accountStateProvider).notifyAccountChanged();
      if (!mounted) return;
      if (widget.popOnSuccess && Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
        return;
      }
      setState(() => _loading = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is IlanzouException ? e.message : '登录失败：$e';
      });
    }
  }

  Future<void> _openSite() async {
    final uri = Uri.parse('https://www.ilanzou.com');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.surface,
      body: Stack(
        children: [
          // 背景光斑
          Positioned(
            top: -120,
            left: -80,
            child: _blob(const Color(0xFF0A84FF), 320, 0.45),
          ),
          Positioned(
            top: 80,
            right: -120,
            child: _blob(const Color(0xFF9A4DFF), 300, 0.35),
          ),
          Positioned(
            bottom: -140,
            left: 40,
            child: _blob(const Color(0xFF30D158), 300, 0.18),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Logo
                      Center(
                        child: Container(
                          width: 78,
                          height: 78,
                          decoration: BoxDecoration(
                            gradient: UyouStyle.heroGradient,
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: [
                              BoxShadow(
                                color: UyouStyle.blue.withValues(alpha: 0.35),
                                blurRadius: 28,
                                offset: const Offset(0, 12),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: Image.asset(
                              'assets/images/logo/app_icon.png',
                              width: 64,
                              height: 64,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      Text(
                        '蓝奏云优享',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.5,
                            ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '只做优享版 · 会员能力全开',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 30),
                      UyouGlass(
                        radius: 28,
                        padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
                        opacity: 0.8,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _field(
                              controller: _account,
                              label: '优享版账号',
                              hint: '手机号 / 邮箱',
                              icon: Icons.person_outline,
                              keyboardType: TextInputType.emailAddress,
                              onSubmitted: (_) => _passwordFocus.requestFocus(),
                            ),
                            const SizedBox(height: 14),
                            _field(
                              controller: _password,
                              focusNode: _passwordFocus,
                              label: '密码',
                              hint: '登录密码',
                              icon: Icons.lock_outline,
                              obscure: _obscure,
                              onSubmitted: (_) => _submit(),
                              trailing: IconButton(
                                icon: Icon(
                                  _obscure
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  size: 20,
                                ),
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                              ),
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: 12),
                              Text(
                                _error!,
                                style: TextStyle(
                                  color: scheme.error,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                            const SizedBox(height: 20),
                            SizedBox(
                              height: 52,
                              child: FilledButton(
                                onPressed: _loading ? null : _submit,
                                style: FilledButton.styleFrom(
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                ),
                                child: _loading
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Text(
                                        '登录',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      UyouCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            const UyouPill(
                              label: '会员',
                              color: UyouStyle.vipGold,
                              icon: Icons.workspace_premium_outlined,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '优享会员 10T 空间、单文件 10GB 分片直传；免费账号 10GB 空间、100MB 单文件。',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 26),
                      TextButton(
                        onPressed: _openSite,
                        child: const Text('没有账号？前往优享版官网'),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '非官方第三方客户端，仅用于管理自己的账号与文件',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _blob(Color color, double size, double opacity) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              color.withValues(alpha: opacity),
              color.withValues(alpha: 0),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    FocusNode? focusNode,
    bool obscure = false,
    Widget? trailing,
    TextInputType? keyboardType,
    ValueChanged<String>? onSubmitted,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return TextField(
      controller: controller,
      focusNode: focusNode,
      obscureText: obscure,
      keyboardType: keyboardType,
      textInputAction: onSubmitted == null
          ? TextInputAction.next
          : TextInputAction.go,
      onSubmitted: onSubmitted,
      style: const TextStyle(fontSize: 15),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, size: 20),
        suffixIcon: trailing,
        filled: true,
        fillColor: scheme.surface.withValues(alpha: 0.55),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.4),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: scheme.primary, width: 1.2),
        ),
      ),
    );
  }
}
