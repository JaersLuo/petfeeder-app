// 主页+连接设置页渲染回归测试（不依赖 golden 像素比对，CI 安全）。
// 重点回归：设置页 390pt 窄屏不溢出（v1.2 修 Row 溢出）、凹陷输入框齐全。
// 视觉截图证据见 Flutter/visual_qa_home_v12.png / visual_qa_settings_v12.png。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petfeeder_app/main.dart';
import 'package:petfeeder_app/app_model.dart';
import 'package:petfeeder_app/neu.dart';
import 'package:petfeeder_app/settings_page.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('主页手机视口渲染无异常', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    final model = AppModel();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppModel>.value(
        value: model,
        child: const PetFeederApp(),
      ),
    );
    model.startDemo();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('立即喂食一次'), findsOneWidget);
    expect(find.text('缺粮下限'), findsOneWidget);
    model.dispose();
  });

  testWidgets('连接设置页390pt窄屏不溢出、五输入框齐全', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    final model = AppModel();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppModel>.value(
        value: model,
        child: MaterialApp(
          theme: Neu.theme(),
          debugShowCheckedModeBanner: false,
          home: const SettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // 回归：v1.1 设置页状态卡 Row 在窄屏溢出 65px，v1.2 改 Expanded 修复
    expect(tester.takeException(), isNull);
    expect(find.byType(TextField), findsNWidgets(5));
    expect(find.text('连接（成功后自动保存凭据）'), findsOneWidget);
    model.dispose();
  });
}