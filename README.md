<img src="docs/icon.png" width="92" align="right" alt="应用图标" />

# 蓝奏云优享

一个面向 **蓝奏云优享版（ilanzou.com）** 的第三方客户端。基于 [LanCloud](https://github.com/Tgaisen/LanCloud) `v26.1.0-rc.6` 源码二次开发，补上优享会员的账号体系、会员权益展示与一套自绘的玻璃界面。

<p>
<img alt="Flutter" src="https://img.shields.io/badge/Flutter-3.47.9-02569B?logo=flutter&logoColor=white">
<img alt="Dart" src="https://img.shields.io/badge/Dart-3.13.7-0175C2?logo=dart&logoColor=white">
<img alt="License" src="https://img.shields.io/badge/License-Apache--2.0-blue">
<img alt="Platform" src="https://img.shields.io/badge/Platform-Android%20%7C%20iOS-lightgrey">
</p>

---

## 简介

蓝奏云优享版和普通版的接口是两套东西：普通版靠网页 Cookie 登录，优享版走 `api.ilanzou.com` 的 App 接口，带了请求签名和密码公钥加密；会员的 10T 空间也是分散在 `totalSize / vipSize / rewardSize` 三个字段里返回的。

上游 LanCloud 只做了普通版。这个仓库在**不改动它原有结构**的前提下，把优享版作为一条平行的账号线接进去，同时重做了一套玻璃质感的界面。

默认构建出来就是优享版客户端；需要普通版时加一个编译开关即可，两套账号各自独立存储、互不干扰。

| | |
| --- | --- |
| 基线源码 | LanCloud `v26.1.0-rc.6`（构建号 `260100306`） |
| 包名 | `com.lancloud.lancloud` |
| 最低系统 | Android 7.0（API 24） / iOS 15.0 |
| 默认形态 | 优享版（`uyouOnly = true`） |
| 许可证 | Apache-2.0（沿用上游） |

## 功能

### 优享版账号

- 账号密码登录 `api.ilanzou.com`，令牌、uuid、userId、密码一起存进系统安全存储（Keychain / Keystore），令牌过期可以用保存的密码重新登
- 账号分「普通 / 优享」两类，优享账号写在独立命名空间 `lancloud_uyou_accounts`，和普通版账号物理隔离，不会互相挤下线
- 首次升级时会把旧键里已有的优享账号自动迁到新命名空间，普通账号留在旧键里
- 多账号切换，头像、昵称可改（跟随账号存储）

### 会员权益

- 「我的」页显示会员状态、容量用量、权益标签（空间 / 单文件 / 速度 / 回收站 / 在线预览 / 批量下载）
- 容量按接口返回的 KiB 解析后相加：`totalSize + vipSize + rewardSize`；10T 会员 + 10G 赠送显示为 `10.01T`，不是「10 TB 10 GB」这种拼接
- 单文件上限按档位走：会员 10GB（分片直传）、免费 100MB（超出自动压缩）
- 首页、文件、我的、设置共用同一个传输管理器：每 30 秒、前后台切换、传输完成都会刷新账号信息

### 界面

- **自绘玻璃**：`GlassSurface` 里 `BackdropFilter` 只负责折射背景，通透底色、上亮下暗、边缘厚度高光、顶部镜面反光、内侧暗边、细颗粒全部由 `GlassPainter` 画出来，深色主题下不发灰
- **滑动玻璃底栏**：底栏与选中块是两层玻璃，选中块是一块独立透镜，用弹簧模拟跟手滑动，按速度拉出反光，边缘比底栏更亮
- 液态玻璃：真模糊 + 提饱和，玻璃的厚度光、镜面高光、内侧暗边全靠绘制，没有噪点和多层描边
- 面板统一成大圆角玻璃，主面板叠一层斜向镜面；底栏是悬浮胶囊 + 会滑动的玻璃透镜
- 首页卡片错峰进场、图标回弹、按下微缩；页面切换用 iOS 视差 + 预测性返回
- 新图标：深蓝底 + 玻璃云 + 一滴水，Android 自适应（背景/前景/单色三层）与 iOS 全尺寸

### 系统集成

- **实时活动（首页胶囊）**：顶部常驻一条，有任务时展开为「进度环 + 文件名 + 已传/总量 + 实时速度」，空闲时收成容量进度条；首次进入请求「允许实时显示」，设置页可关闭
- **桌面小组件**：Android AppWidget / iOS WidgetKit，显示容量与当前任务，点一下直接打开 App
- **锁屏与灵动岛**：iOS 16.2+ 的 Live Activity，上传/下载进度实时更新，结束后自动收起
- **前台服务通知**：Android 传输中保活，通知栏带进度

## 下载安装

到 [Releases](https://github.com/LoveI-Livo/LanCloud-Uyou/releases) 下载：

- **Android**：`LanCloud-Uyou-v26.1.0-rc.6-r4-android.apk`，通用包（arm64-v8a + armeabi-v7a），直接安装
- **iOS**：两个未签名包，按需要选
  - `LanCloud-Uyou-v26.1.0-rc.6-ios-unsigned.ipa`：普通包（arm64，最低 iOS 15.0）
  - `LanCloud-Uyou-v26.1.0-rc.6-ios-widget-unsigned.ipa`：带 `LanCloudWidget.appex`，装好后可以往桌面加小组件
  - **ESign / 爱思助手 / 轻松签**：导入 IPA，用自己的证书签完安装（免费 Apple ID 证书 7 天）
  - **AltStore / Sideloadly**：电脑端用 Apple ID 重签后装到手机
  - **TrollStore**（iOS 14.0–16.6.1 / 17.0）：未签名 IPA 可以直接装，永久不掉签
  - 开机首次启动若提示「未受信任的开发者」，到 设置 → 通用 → VPN与设备管理 里信任一下

> 包名沿用上游 `com.lancloud.lancloud`。如果装过原版 LanCloud，签名不同会冲突，先卸载再装。

> iOS 的桌面小组件和实时活动依赖 App Group（`group.com.lancloud.lancloud`）。用**免费 Apple ID** 签名时系统会剥掉这个权限，小组件会停在占位文案；付费开发者账号签名才能正常共享数据。Release 里那个 IPA 没装扩展（装的步骤见下文），App 本体、登录、网盘、上传下载都正常。

## 构建

环境：Flutter `3.47.9` / Dart `3.13.7`（`pubspec.yaml` 里写死了版本，CI 读同一个值）。

```bash
flutter pub get

# 优享版（默认）
flutter build apk --release

# 普通版
flutter build apk --release --dart-define=LANCLOUD_NORMAL=true

# iOS 未签名
flutter build ios --release --no-codesign

# iOS 带桌面小组件时，先装扩展再编译
ruby tool/ios/add_widget_target.rb
flutter build ios --release --no-codesign
```

仓库自带两个工作流：

| 工作流 | 触发 | 产物 |
| --- | --- | --- |
| `.github/workflows/build-uyou.yml` | push 到 `main` / 打 tag / 手动 | Android APK |
| `.github/workflows/build-ios.yml` | 手动 / 改 `ios/**` | iOS 未签名 IPA + Swift 静态校验 |
| `.github/workflows/build-ios-widget.yml` | 手动 | 带小组件扩展的 iOS IPA |

> macOS 托管机常年缺货，两个 iOS 工作流都会同时投 `macos-15-intel` / `macos-15` / `macos-14`，谁先抢到谁出包，其余镜像的任务会被 GitHub 取消，属正常现象。

产物在对应 Actions 运行的 artifact 里。

## 项目结构

只列与优享版、界面改造相关的部分，其余沿用上游。

```
lib/
├── core/
│   ├── api/
│   │   ├── ilanzou_client.dart      # 优享版接口：签名、加密、分片上传、列表、回收站
│   │   └── uyou_session.dart        # 凭据编解码 + 按 uid 复用客户端
│   ├── data/account_store.dart      # 账号存储：AccountKind + 命名空间隔离 + 旧键迁移
│   ├── uyou_member_mode.dart        # 会员档位（10T / 10GB / 100MB）
│   ├── uyou_size_format.dart        # 10.01T 这类容量文案
│   ├── uyou_transfer.dart           # 限速上传 / 下载
│   ├── uyou_transfer_manager.dart   # 任务队列 + 30 秒刷新节拍
│   ├── uyou_preferences.dart        # 优享版偏好
│   ├── uyou_identity.dart           # 昵称 / 头像
│   └── uyou_widget_bridge.dart      # 小组件 / 实时活动的跨平台桥
└── ui/
    ├── glass.dart                   # 绘制式玻璃 + 弹簧滑动底栏
    ├── live_activity.dart           # 首页实时活动胶囊 + 授权
    ├── motion.dart                  # 进场动画、按压反馈
    ├── account_drive_page.dart      # 按账号类型分发网盘页
    ├── uyou_drive_page.dart
    └── uyou/                        # 首页 / 登录 / 我的 / 设置 / 传输 / 回收站 / 关于
android/app/src/main/kotlin/.../UyouWidget.kt   # AppWidget + 数据落盘
ios/LanCloudWidget/                             # WidgetKit：桌面小组件 + 锁屏/灵动岛
ios/Shared/UyouActivityAttributes.swift         # App 与扩展共用的活动结构
ios/Runner/UyouBridge.swift                     # App Group 写入 + ActivityKit 控制
```

## 实现说明

**为什么容量要自己算**
优享版接口不返回一个「总空间」字段，会员的 10T 落在 `vipSize`、赠送的 10G 落在 `rewardSize`，单位都是 KiB。直接取 `totalSize` 会只显示 10G。这里三个字段相加后再统一格式化，所以会员账号会显示 `10.01T`。

**为什么优享账号要单独命名空间**
iOS 上两个 App 共用同一套 Keychain 时（自签、同签名重签很常见），如果都写 `lancloud_accounts`，后登录的一方会改掉另一方的 active uid，表现就是「莫名其妙被踢下线」。优享版用 `lancloud_uyou_accounts`，普通版继续用旧键，并做了一次性迁移。

**玻璃为什么不用 BackdropFilter 堆**
只叠模糊 + 半透明底色，深色主题下会整体发灰、边缘是一条生硬的描边。这里把「材质」交给 `CustomPainter`：底色渐变、厚度边、镜面反光、内侧暗边分层画，模糊只保留折射作用，所以通透度和层次都能单独调。

**实时活动怎么省电**
进度只在整数百分比变化时才跨平台调用（签名去重），桌面小组件的数据落在 App Group / SharedPreferences，组件被系统回收再拉起直接读缓存，不发网络请求。

## 常见问题

**「我的」页显示 10.01T，是不是多算了？**
不是。会员 10T + 赠送 10G = 10.0098T，格式化后就是 `10.01T`。

**登录提示令牌过期**
优享版令牌会过期，App 会用安全存储里的账号密码自动重登；如果改过密码，退出重登一次即可。

**iOS 小组件一直是「打开 App 同步容量」**
九成是签名时 App Group 权限被剥掉了（免费 Apple ID 常见）。用付费账号签名，或在 Xcode 里把两个 target 的 App Group 都指向你自己的 group 后重签。

**和原版 LanCloud 能共存吗**
默认不能，包名相同。需要共存就自己改 `applicationId` 后重新构建。

## iOS 小组件与灵动岛：一条命令装上

iOS 的桌面小组件（WidgetKit）和实时活动（Live Activity / 灵动岛）的源码都在仓库里，但**默认不参与编译**：
`ios/Runner.xcodeproj` 保持原样，没装扩展时 `flutter build ios` 和原版一模一样，不会因为这段代码挂掉。

想启用，在 Mac 上执行一次：

```bash
gem install --no-document xcodeproj   # 只用一次
ruby tool/ios/add_widget_target.rb
```

脚本会新建 `LanCloudWidget` 扩展 target（iOS 17.0）、把 `.appex` 嵌进 Runner、给 Runner 打开
`UYOU_WIDGET` 编译条件、挂上 App Group 权限。重复执行不会重复建 target，脚本本身是幂等的。
之后用 Xcode 打开 `ios/Runner.xcworkspace`，把两个 target 的 Signing & Capabilities 里的
App Group 换成你自己的（默认写的是 `group.com.lancloud.lancloud`），签名安装即可。

不想装了：在 Xcode 里删掉 `LanCloudWidget` target，再把 Runner 的
`SWIFT_ACTIVE_COMPILATION_CONDITIONS` 里的 `UYOU_WIDGET` 删掉。

> 这段代码在 Linux 上只能做语法级校验（CI 里的 `syntax` job 每次都跑：Swift 语法、plist、
> 安装脚本可执行性）。真正编译需要 macOS runner，而当前账号的 macOS runner 会被 GitHub
> 直接取消（任务 1 秒内 cancelled、`runner_name` 为空），所以 `build-ios.yml` 里的 `ipa`
> job 目前出不了包。等账号的 macOS 权限可用后重跑即可，代码不用改。

## 已知情况

- `flutter test` 共 865 项，860 项通过；其余 5 项（`share_file_sheet_test`、`upload_filter_test`）在上游 rc.6 原始源码上同样失败，属于上游用例与上传策略不同步，不是本仓库引入
- iOS 的桌面小组件与实时活动需要付费开发者账号签名才能完整生效（见上文 App Group 说明）
- 未做 macOS / Windows / Linux 桌面端适配

## 致谢

- 上游项目：[Tgaisen/LanCloud](https://github.com/Tgaisen/LanCloud)，Apache-2.0
- 图标字体：Material Symbols、Remix Icon 子集（许可证文本见 `lib/core/third_party_licenses.dart`）

## 许可证

[Apache License 2.0](LICENSE)。本项目与蓝奏云官方无关，属第三方客户端，使用风险自负。
