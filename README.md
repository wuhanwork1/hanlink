# HanLink

> 仿「网易 UU 远程」浅色蓝白极简风格的内网远程控制客户端。
> 界面与交互完全自研（Flutter），底层复用 **Tailscale**（内网加密组网）与 **RustDesk**（远程桌面内核），**无需自建任何服务器**。

---

## 一、界面与功能一览

### 桌面端（Windows / macOS）—— UU 远程 PC 端布局
- **浅色蓝白极简风**（默认浅色，设置内可切换深色或跟随系统），自绘无边框窗口、顶部窗口栏与左侧导航栏。
- **我的设备**：自动发现同一 Tailscale 内网下的其他设备，采用 UU 远程风格的「壁纸预览卡片」：
  - 内置 6 款纯代码矢量绘制的原创抽象壁纸，也支持选本机任意图片做封面；
  - 鼠标悬停浮现蓝色「连接」按钮，卡片展示在线状态、系统标签、内网 IP 与收藏星标；
  - 点击「**内网巡检**」可批量测所有在线设备的直连端口延迟，卡片右下角显示实时延迟角标（如 `12 ms`）；
  - 下方「最近连接」区域显示最近连接时间与「进入桌面」快捷入口。
- **远程协助**：UU 远程招牌的双卡片布局——左侧大号「伙伴内网 IP」输入框 + 「连接」大蓝按钮，右侧「本机被控信息」卡片（本机 `100.x` IP、一键复制连接信息、本机直连端口监听状态检测、固定密码备忘、一键开启本机直连）。
- **收藏设备 / 连接记录 / 工具箱 / 设置**：完整设备管理与链路诊断工具。
- **左下角内网账号卡**：显示 Tailscale 登录邮箱（解析自 `tailscale status --json`）与本机 `100.x` 内网 IP。

### 移动端（Android）—— UU 远程 App 布局
- 蓝白清爽竖屏，底部导航「设备 / 远程协助 / 工具箱 / 我的」。
- 设备列表卡片带壁纸缩略图、在线圆点与右侧醒目的蓝色「**进入桌面**」按钮。
- 点击「进入桌面」自动通过原生 Intent 唤起 RustDesk（内置三层 Intent 兜底策略），保存了固定密码会自动复制到剪贴板。

### 一键连接背后的流程
点击「连接」后自动依次执行：
1. 检测本机 Tailscale 内网状态；
2. 测试对方 `100.x` IP 的 RustDesk 直连端口（默认 `21118`）连通性；
3. 调用本机 RustDesk 发起内网直连：
   - Windows / macOS：`rustdesk --connect <IP> [--password <固定密码>]`（支持 RustDesk 1.4+ 密码参数免密进入；找不到可执行文件时回退 `rustdesk://` 协议唤起）；
   - Android：原生 Intent 唤起 RustDesk 连接页并自动复制固定密码（如有）。

---

## 二、快速说明（使用者必读）

1. **被控端怎么开直连**：在被控电脑上安装并打开 RustDesk → 点「安装/启动服务」 → `设置 → 安全 → 点「解锁」` → 勾选「启用直接 IP 访问」（默认端口 `21118`），建议设置固定密码。Mac 需额外授予「屏幕录制」与「辅助功能」权限后重启 RustDesk。
2. **无服务器直连原理**：只要两端 Tailscale 已连接，直接对 `100.x` IP 的 `21118` 端口发起连接，**完全不经过 RustDesk 公共 ID/中继服务器**。被控机 RustDesk 底部即使显示「未就绪」，只要开了直接 IP 访问照样能连。
3. **壁纸显示说明**：无服务器模式下不上传任何设备壁纸到云端，卡片未连接时显示本地内置/自选壁纸背景，真实桌面画面在点击连接后于 RustDesk 窗口中显示。
4. **iPhone / iPad**：本工程主要面向 Windows / macOS / Android 三端；RustDesk 在 iOS 上只能当主控去控制电脑，不能被电脑控制。

---

## 三、开发者本地构建（有 Flutter SDK 的电脑）

本仓库默认只包含 `lib/`、`web/` 与脚本（平台工程 `android/`、`windows/`、`macos/` 通过脚本按你的 Flutter 版本即时生成，**不会覆盖 `lib/` 和 `pubspec.yaml`**）。

```bash
# 1. 安装 Flutter stable (>= 3.22, Dart >= 3.4) 后，在项目根目录生成并修补平台工程：
# Windows PowerShell：
powershell -NoProfile -ExecutionPolicy Bypass -File .\tool\prepare_platforms.ps1
# macOS / Linux：
bash ./tool/prepare_platforms.sh

# 2. 跑静态检查与测试
flutter pub get
flutter analyze
flutter test

# 3. 本地构建正式包
flutter build windows --release                              # Windows -> build/windows/x64/runner/Release/HanLink.exe
flutter build apk --release --split-per-abi                  # Android -> build/app/outputs/flutter-apk/
flutter build macos --release                                # macOS（需在 Mac 上执行）-> build/macos/Build/Products/Release/HanLink.app
```

平台初始化脚本会自动打入：
- 安卓：`INTERNET` / `ACCESS_NETWORK_STATE` 权限、`usesCleartextTraffic`、Android 11+ 包可见性 `<queries>`、我们的三层兜底唤起 `MainActivity.kt`、自动绘制 HanLink Logo 各分辨率图标；
- Windows：窗口标题与输出 exe 名改为 `HanLink`、生成 `.ico` 图标；
- macOS：应用名 `HanLink`、ATS 允许访问内网 HTTP（`100.100.100.100` LocalAPI）、关闭 App Sandbox 以便调用 `tailscale` 命令行（个人直接分发 `.app` 使用，**请勿上架 Mac App Store**）。

---

## 四、没有编译软件？用 GitHub 云端免费打包（三端一次出齐）

项目已内置 `.github/workflows/build-hanlink.yml`，GitHub 官方免费的 Windows / macOS / Linux 云端电脑会自动编译并打包成：
- `hanlink-windows-x64.zip`（解压后双击 `HanLink.exe`）
- `hanlink-macos-<arch>.zip`（内含 `HanLink.app`）
- `hanlink-android-arm64-v8a.apk` 等（手机直接安装）

具体上传、运行与下载步骤见 [docs/使用与云端打包说明.md](docs/使用与云端打包说明.md)。

---

## 五、目录结构

```text
hanlink/
├── pubspec.yaml
├── analysis_options.yaml
├── lib/
│   ├── main.dart / app.dart
│   ├── core/                 # 平台安全判断（支持 Web 预览）、UU 蓝白主题、无边框窗口封装
│   ├── models/               # 设备、元数据、连接记录模型
│   ├── services/             # Tailscale CLI/LocalAPI、RustDesk 唤起、本地存储
│   ├── mock/                 # 浏览器预览与测试用的模拟数据后端
│   ├── state/                # 全局 AppState 与 InheritedNotifier 容器
│   ├── pages/                # 我的设备、远程协助、连接记录、工具箱、设置、自适应外壳
│   └── widgets/              # Logo、6 款壁纸、卡片、侧栏、顶栏、弹窗
├── test/                     # 解析测试、Widget 测试、全页面多尺寸无溢出自动化测试
├── tool/                     # 平台生成与修补脚本、图标生成、安卓原生 MainActivity 模板
├── tools/                    # 本地静态服务器与 CDP 自动截图预览脚本
└── .github/workflows/        # GitHub 云端三端自动编译发布工作流
```
