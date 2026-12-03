# LanCloud（蓝云）· iOS 定制版

蓝奏云第三方 Flutter 客户端，本仓库是 **iOS 定制分支**：在完整功能的基础上，把苹果端一批「点了没反应 / 直接静默失败」的地方改成了系统原生能力，并补齐了云端一键出包。

| 项目 | 信息 |
| --- | --- |
| 当前版本 | `26.1.0-rc.3`（构建号 `260100303`） |
| 包标识 | `com.lancloud.lancloud` |
| 最低系统 | iOS 15.0（iPhone / iPad） |
| Flutter | 3.47.9 |
| 产物 | 未签名 `ipa`（自己签名后装机） |

<div align="center">
<img src="assets/images/screenshots/screenshot_1.png" width="47%" alt="home_fold" />&nbsp;
<img src="assets/images/screenshots/screenshot_2.png" width="47%" alt="settings_fold_two_pane" />
<br/>
<img src="assets/images/screenshots/screenshot_3.png" width="22.5%" alt="home" />&nbsp;
<img src="assets/images/screenshots/screenshot_4.png" width="22.5%" alt="drive" />&nbsp;
<img src="assets/images/screenshots/screenshot_5.png" width="22.5%" alt="transfers" />&nbsp;
<img src="assets/images/screenshots/screenshot_6.png" width="22.5%" alt="update" />
</div>

## 这一版做了什么（iOS 定制重点）

**苹果端适配（原来点了没反应 / 静默失效的）**

- 选文件上传：改用系统文件 / 相册选择器（原来走的是安卓专用通道，iOS 上会静默失败）
- 导出（日志、备份等另存为）：改用系统「存储到文件」
- 分享：接入系统分享面板（原来 iOS 上点了没反应）
- 「打开系统设置」：改成真正打开本应用的 iOS 设置页
- 「管理权限」弹窗：iOS 上不再列「安装应用」「忽略电池优化」这两项（苹果没有这两种权限），只留通知 + 「打开系统设置」
- 「默认打开链接」设置：iOS 上不显示（系统没有这个概念）
- 「更新」入口：iOS 上不显示（发布物只有安卓包和 Windows 包，苹果端没有可装的东西）

**界面**

- 「关于」页：去掉「项目主页」入口（GitHub 那条），其余保留
- 「我的」页三个分组（账号 / 设置 / 应用）可以点标题收起，状态会记住；折叠不做高度动画，滚动条和顶栏不会跟着抖
- 「我的」头像可以自定义：点头像 → 从相册选图 / 清除自定义头像
- 「我的」昵称可以随便改：点昵称直接输入；留空或用「恢复默认」回到账号原名
  （只改本机显示，不动蓝奏云账号本身）
- 「网页版 / 个人中心 / 回收站」三个入口统一走网页（iOS 上比内嵌原生页更稳、更省维护）

**没动的东西**

- 编辑文字、上传下载、备份恢复、收藏、网盘浏览这些核心逻辑一行没改
- 全部单元测试照跑（865 个）

## 拿包（不用自己有苹果电脑）

iOS 的包只能在 macOS 上编。本仓库已经配好云端编译（`.github/workflows/ios.yml`），跑一次就出一个未签名 ipa：

1. 打开仓库 → 顶部 **Actions** → 左侧选 **Build iOS IPA**
2. 右侧 **Run workflow** → 选 `main` → 绿色按钮
3. 等 10～20 分钟（首次要装依赖，慢一些）
4. 点进这次运行记录，页面最下面 **Artifacts** 下载：
   - `LanCloud-v26.1.0-rc.3-ios-ipa` → 里面是 `LanCloud-v26.1.0-rc.3-unsigned.ipa` 和同版本的源码快照
5. 解压得到 ipa → 用 AltStore / Sideloadly 等工具自签一次 → 装机

> 编译过程中某一步报红，把报错那一屏贴到 Issue 里，照着改工程配置就行。

## 自己签名要注意（这几步决定装上去能不能用）

1. **包标识**要改成你自己证书里注册的那个（默认 `com.lancloud.lancloud`），不改的话描述文件不认，装不上。
2. **用带描述文件的证书时，「移除 embedded」必须关掉**。
3. 签名工具要把 ipa 里的所有组件一起重签，别勾「跳过已签名 / 只签主程序」。
4. 签名时别勾「保留原权限 / 保留 entitlements」——原包带的 iCloud、健康、应用组权限你的证书没有，留着会闪退。
5. 第一次装完要去 **设置 → 通用 → VPN与设备管理** 信任证书；iOS 16+ 还需要 **设置 → 隐私与安全性 → 开发者模式** 打开并重启。

## 版本号说明

版本名规则与 versionCode 位段见 [docs/VERSIONING.md](docs/VERSIONING.md)：`年份.内容更新序号.热修号[-阶段.序号]`，versionCode 九位按 `YY Drop Hotfix ABI Stage Seq` 拼接。

这一版：

| 位置 | 值 |
| --- | --- |
| `pubspec.yaml` / `lib/core/app_info.dart` | `26.1.0-rc.3`，构建号 `260100303` |
| iOS `CFBundleShortVersionString` / `CFBundleVersion` | 由上面的版本自动注入（`$(FLUTTER_BUILD_NAME)` / `$(FLUTTER_BUILD_NUMBER)`） |
| Android `versionName` / `versionCode` | 同样来自上面，拆包时按 ABI 位加偏移 |

> 苹果的系统版本号只允许数字和点，所以 `rc` 这类后缀会被 Flutter 转成数字段：`26.1.0-rc.3` 在 iOS 的「设置 → 通用 → iPhone 储存空间」里显示为 **26.1.0.3**，构建号是 `260100303`。应用内「关于」页显示的仍是 `26.1.0-rc.3`。

## 功能

- **MD 3 设计**：表现力设计、动态取色、自适应布局、悬浮底栏
- **网盘管理**：上传、下载、分享、新建文件夹、修改信息、移动、删除、搜索、排序
- **分享链接**：支持打开蓝奏云分享链接
- **多账号**：多账号切换
- **便利功能**：收藏 / 快速访问 / 最近使用
- **传输中心**：上传、下载任务管理，支持多任务、断点续传
- **备份与恢复**：本地备份 + WebDAV 自动备份
- **无障碍**：已尝试进行无障碍功能优化，欢迎反馈

## 平台

- [x] **iOS** `15.0+`（本仓库重点）
- [x] **Android** `7+`
- [x] **Windows** `10 1809 17763+`
- [ ] HarmonyOS NEXT `早期技术验证阶段`

## 仓库结构

```
lib/                 业务代码（ui 页面 / core 网络与存储 / l10n 多语言）
ios/                 Xcode 工程（Runner.xcodeproj、Info.plist、Podfile）
android/             Gradle 工程
assets/              图片、字体
test/                单元测试
docs/                架构、协议、版本号规范、发布流程
tool/ tools/         版本号工具、发布脚本、调试脚本
.github/workflows/   CI（iOS 出包 / Android / Windows / 代码检查）
```

## 构建

### iOS（云端，推荐）

见上面「拿包」。工作流等价于：

```bash
flutter pub get --enforce-lockfile
flutter build ios --release --no-codesign \
  --dart-define=BUILD_TIME="$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  --dart-define=GIT_COMMIT="<提交号>"
cd build/ios/iphoneos && mkdir -p Payload && cp -R Runner.app Payload/ \
  && zip -qry LanCloud-unsigned.ipa Payload
```

### iOS（本机 Mac）

```bash
flutter pub get
flutter build ios --release --no-codesign
```

产物在 `build/ios/iphoneos/Runner.app`，按上面同样方式打成 ipa。

### Android

```bash
flutter pub get
flutter build apk --release --split-per-abi
```

本仓库 Android 签名公钥（用于校验产物来源）：

```
70:BD:4A:A8:53:22:FE:26:E6:72:02:FA:C3:17:29:BD:E1:F8:54:FA:1B:D2:FD:52:C8:8F:FC:AA:02:ED:B5:BB
```

### Windows

```powershell
powershell -ExecutionPolicy Bypass -File tools/build_windows.ps1
```

## 更新日志

### v26.1.0-rc.3（260100303）

**修了这几件用户直接能感觉到的**

- **下载不可用**：iOS 上调用了安卓专属的「外部存储目录」接口，一调就抛异常，整条下载链路直接断。现在 iOS 走应用文档目录（`Documents/LanCloud/`），并且逐级兜底，任何一级失败都还能退到可用目录。
- **下载完找不到文件**：Info.plist 打开 `UIFileSharingEnabled` + `LSSupportsOpeningDocumentsInPlace`，下完在系统「文件」App → 我的 iPhone → LanCloud 里就能看到。
- **某些文件下载必失败**：文件名里的 `/ : ? * " < > |` 在 iOS / Android 上不合法，落盘前统一清洗（超长名截断、保留扩展名、隐藏文件改名）。
- **相机没法用**：iOS 侧原本没有相机通道，扫码的「拍一张」直接报没有相机。现在 Runner 里实现了 `lancloud/file_picker` 通道（系统相机 + `NSCameraUsageDescription` + 权限申请），权限被拒时给提示和「去设置」入口。
- **文件夹属性数字不准**：信息页解析改成三层回退（结构化容器 → 去标签 → 纯文本），解析不出来时用「含所有子文件夹」的递归统计兜底；大小解析支持 `1.2MB` / `1,234 B` / `3.5GB` 这些写法（以前带 `B` 的后缀会算成 0）。
- **下载目录改不了**：iOS 系统目录选择器不可用时退回应用内目录选择（选已有目录 / 新建文件夹），选中后做写权限探测，写不进去会明确报错。
- **反馈邮箱**：改为 `sxewku6006@163.com`。

**顺手补的**

- 补 `NSFaceIDUsageDescription`（查看登录凭据要生物识别，缺这条会闪退）
- ATS 允许直链走 http（部分 CDN 直链是 http，不放开会被系统拦成「下载失败」）

### v26.1.0-rc.2（260100302）

- 修正 iOS 版本号注入：`CFBundleShortVersionString` / `CFBundleVersion` 与 `pubspec.yaml` 严格一致，不再出现构建号残留
- 云端出包加上版本名与构建号校验：打出来的 ipa 里的版本号会在日志里逐项打印，对不上直接失败
- 出包时同时产出同版本源码快照，存档可追溯
- 构建信息（构建时间 / 提交号）注入「关于」页
- 仓库根目录源码与当前发布版本对齐（此前根目录停留在旧版）

### v26.1.0-rc.1

- iOS 定制：系统文件 / 相册选择器、系统分享、存储到文件、设置跳转、权限弹窗按平台裁剪
- 「我的」页：分组折叠可记忆、头像自定义、昵称本地修改
- 「关于」页：去掉项目主页入口

## 开源与致谢

本项目以 Apache License 2.0 开源。

接口协议研究参考了以下开源实现：

- [LanZouCloud-API](https://github.com/zaxtyson/LanZouCloud-API)（MIT）
- [lanzouyun-disk](https://github.com/chenhb23/lanzouyun-disk)（MIT）
- [lanzouplus](https://github.com/nekobyran/lanzouplus)（MIT）

细节见 [docs/PROTOCOL.md](docs/PROTOCOL.md)。

## 免责声明

> 本应用是非官方的第三方客户端，与蓝奏云官方无任何关联，也未获得官方授权。应用按「现状」提供，不提供任何担保；因使用本应用造成的账号受限、数据丢失、上传或下载失败等风险，由使用者自行承担。请勿将其用于商业用途或大规模分发。

## 开发环境

| 组件 | 信息 |
| --- | --- |
| Flutter | 3.47.9 |
| Xcode | 16+（云端 runner 自带） |
| JDK | 17 |
| Android SDK | platform 37、build-tools、NDK 28.2、CMake |
| Visual Studio Build Tools | 2026（Windows SDK 10.0.28000） |
