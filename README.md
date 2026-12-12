# PetFeeder App（宠物定时喂食器 · 手机端）

App v1.0 · 对应固件 v1.5 协议 · Flutter 3.24.5 / Dart 3.5.4

与网页 `web/index.html` 功能完全一致的新拟物（Neumorphism）手机控制台，
**核心改进：登录一次凭据自动保存，启动自动重连，不用再输密码**。
MQTT over **TCP 1883** 直连（非网页的 8083 WebSocket）。

## 快速开始

- **普通用户/答辩**：直接用现成安卓包 `../PetFeeder-v1.0.0-release.apk`，或按 **[`../app指南.md`](../app指南.md)** 走 GitHub Actions 云端构建双端安装包。
- **仓库根 = 本目录内容**（`pubspec.yaml` 在根）。推到 GitHub 后 Actions 自动构建 APK + 未签名 IPA。

## 目录

```
lib/
  protocol.dart      MQTT 协议层（六主题/telemetry/state/event/lwt 解析 + cmd/cfg 构造，纯 Dart）
  credentials.dart   凭据持久化（shared_preferences，connack 成功后才写五字段）
  app_model.dart     状态与连接管理（ChangeNotifier；autoReconnect；离线看门狗；演示模式）
  neu.dart           新拟物设计系统（自绘 inset 阴影 CustomPainter，无第三方 neumorphic 包）
  home_page.dart     主页六卡（顺序同网页 v1.5）
  settings_page.dart 连接设置页（表单/清除凭据二次确认/演示模式）
  main.dart          入口
test/                26 个测试（协议/三档/粮质量/凭据/端到端 MQTT broker/UI/布局）
.github/workflows/   android.yml + ios.yml（零 secrets，flutter-action 锁定 3.24.5）
android/ ios/        平台工程（flutter create 生成）
```

## 本地开发

```bash
flutter pub get
flutter analyze     # 0 问题
flutter test        # 26 全过
```

⚠️ 中文路径下 Flutter AOT 会崩溃，本地打 APK 请用纯英文路径副本或走 CI（详见 app指南.md §10）。

依赖锁定：`mqtt_client 10.5.1` / `shared_preferences 2.3.5` / `provider 6.1.2`
（更新版本要求 Dart≥3.8，与 Flutter 3.24.5 不兼容，勿随意升级）。

## 安全说明

凭据为课设自建服务，`shared_preferences` 明文本地存储（iOS 未签名安装 Keychain 可能不可用），
仅存手机本机、不外传；生产环境应改加密存储 + TLS。详见 app指南.md §9。