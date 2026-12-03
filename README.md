# 蓝奏云优享版客户端（基于 LanCloud v26.1.0-rc.6 源码）

这是在你给的 **`LanCloud-v26.1.0-rc.6-source.zip`** 原封不动的基础上做的优享版（ilanzou）客户端：
不替换基线、不拿别的版本顶替，源码主体仍是 rc.6，只在它上面加了优享版能力与新的玻璃 UI。

| 项目 | 信息 |
| --- | --- |
| 基线源码 | `LanCloud-v26.1.0-rc.6-source.zip`（26.1.0-rc.6 / 260100306） |
| Flutter | 3.47.9（pubspec 里写死，CI 读同一个值） |
| Dart | 3.13.7 |
| 默认构建 | 优享版（`uyouOnly = true`） |
| 普通版构建 | `--dart-define=LANCLOUD_NORMAL=true` |
| 包名 | 沿用基线的 `com.lancloud.lancloud` |

## 这一版加了什么

### 1. 优享版账号（ilanzou.com）

- 新增 `lib/core/api/ilanzou_client.dart`：官方 App 接口（`api.ilanzou.com`），带请求签名、
  密码公钥加密、分片上传、文件夹 / 文件列表、回收站、分享解析。
- 新增 `lib/core/api/uyou_session.dart`：按 uid 复用客户端；令牌、uuid、userId、账号密码
  都存在系统安全存储里，令牌过期可用账号密码重新登录。
- 账号体系加了版本区分：`AccountKind.normal` / `AccountKind.uyou`，优享账号用独立命名空间
  （`lancloud_uyou_accounts`）存凭据，不会和普通版互相挤下线；首次启用时自动迁移旧键里的优享账号。
- 启动后直接进优享外壳 `UyouRoot`（首页 / 文件 / 我的），不走普通版的网页登录。

### 2. 会员权益与容量

- 「我的」页显示会员状态、`10T + 10G` 合并后的真实容量（如 `10.01T / 10.01T`）。
- 容量按接口的 `usedSize / totalSize / vipSize / rewardSize`（KiB）解析并相加，
  单文件上限按会员档位走（10GB），免费档 100MB。
- 首页、我的、文件、设置都监听同一个传输管理器：每 30 秒 + 前后台切换都会刷新一次账号信息，
  上传/下载完成后立即刷新，不需要手动下拉。

### 3. UI：绘制式清透玻璃

- 新增 `lib/ui/glass.dart`：
  - `GlassSurface`：`BackdropFilter` 只负责折射背景，玻璃的通透度、上亮下暗的底色、
    边缘厚度高光、顶部镜面反光、内侧暗边、细颗粒全部由 `GlassPainter` 画出来，
    深色主题下不会发灰。
  - `GlassTabBar`：底栏是两层玻璃。选中块是一块独立的「透镜」，用弹簧模拟跟着切换滑动，
    滑动时会按速度拉出反光；透镜边缘比底栏更亮，形成折射厚度感。
  - 图标有回弹缩放、文字有滑动过渡、按下有轻微收缩，整体更「活」。
- `UyouGlass` 全部改成走 `GlassSurface`，顶栏、卡片、底栏统一材质。

### 4. 实时活动（状态栏 / 首页常驻）

- 新增 `lib/ui/live_activity.dart`：
  - 首页顶部一条胶囊：有传输任务时展开为「进度环 + 文件名 + 已传/总量 + 实时速度」，
    没有任务时收成一条容量进度条。
  - 第一次进首页会请求一次「允许实时显示？」，和系统申请实时活动 / 通知权限的流程一致；
    之后可以在设置里随时关闭，不会反复弹。
  - 传输时 Android 前台服务通知仍然保留，退出 App 也能在通知栏看到进度。

### 5. 其它

- 100MB 自动压缩上传（图片降分辨率 / 视频转码 / 其它打 zip），压不到限制内会明确报错。
- `flutter analyze` 无 error；`flutter test` 865 项里 860 项通过，5 项失败是 rc.6 基线自带
  （`share_file_sheet_test`、`upload_filter_test` 与 rc.6 的上传策略不一致），在未改动的原始
  rc.6 源码上同样失败，不是本次改动引入。

## 构建

```bash
flutter pub get

# 优享版（默认）
flutter build apk --release

# 普通版
flutter build apk --release --dart-define=LANCLOUD_NORMAL=true

# iOS 未签名
flutter build ios --release --no-codesign
```

仓库自带 `.github/workflows/build-uyou.yml`：推 `main` 自动出 Android APK，
打 tag 或手动触发时额外出未签名 IPA。产物在 Actions 的 artifact 里。

## 目录结构（新增部分）

```
lib/
├── core/
│   ├── api/ilanzou_client.dart      # 优享版接口客户端
│   ├── api/uyou_session.dart        # 凭据 + 客户端缓存
│   ├── uyou_cache_manager.dart      # 优享版缓存
│   ├── uyou_identity.dart           # 昵称 / 头像
│   ├── uyou_member_mode.dart        # 会员档位（10T / 10GB / 100MB）
│   ├── uyou_preferences.dart        # 优享版偏好
│   ├── uyou_size_format.dart        # 10.01T 这类容量文案
│   ├── uyou_transfer.dart           # 限速上传 / 下载
│   └── uyou_transfer_manager.dart   # 任务队列 + 30 秒刷新节拍
└── ui/
    ├── glass.dart                   # 绘制式玻璃 + 滑动玻璃底栏
    ├── live_activity.dart           # 实时活动胶囊 + 授权
    ├── account_drive_page.dart      # 按账号类型分发网盘页
    ├── uyou_drive_page.dart
    └── uyou/                        # 首页 / 登录 / 我的 / 设置 / 传输 / 回收站 / 关于
```

## 安装包

Release 页有构建好的 APK：`v26.1.0-rc.6-uyou`（arm64 + armeabi-v7a 通用包，71 MB）。
每次推 `main`，`.github/workflows/build-uyou.yml` 都会用 Flutter 3.47.9 重新出包，
产物在 Actions 的 artifact 里。

### 6. 桌面小组件（Android）

- `android/.../UyouWidget.kt`：`AppWidgetProvider` + `UyouWidgetStore`，把容量 / 进度落在
  SharedPreferences 里，组件被系统回收再拉起也能立刻显示上一次的数据，不发网络请求。
- `lancloud/uyou_widget` 通道：Dart 侧（`lib/core/uyou_widget_bridge.dart`）在首页拉完账号
  信息、传输状态变化时推送；进度只按整数百分比去重，不会每秒跨线程轰炸。
- 组件布局 `res/layout/uyou_widget.xml`：深色玻璃底 + 圆角 + 容量大字 + 进度条 + 当前任务
  标题 / 状态，点一下直接打开 App。退出登录会清空组件内容。

## 还没做的

- **iOS 小组件 / Live Activity**：需要 Xcode 的 Widget Extension target 和 App Group，
  这一版没动（私有仓库没有 macOS 构建额度，改了也没法验证，不想塞个跑不起来的东西进去）。
- Android 侧的系统实时活动仍是前台服务通知里带进度，首页胶囊和桌面小组件都是 App 内 /
  原生小组件实现。

## 说明

- 基线版权与许可证沿用原项目（见 `LICENSE`），上游说明保留在 `README_UPSTREAM.md`。
- 基线里 `pubspec.yaml` 引用了 `windows/runner/resources/*.ico`，但分享的 rc.6 压缩包没有
  `windows/` 目录，会直接导致 `flutter pub get` / 构建报「asset 不存在」。这里把这两行资源
  声明去掉了（移动端用不到），其余保持原样。
