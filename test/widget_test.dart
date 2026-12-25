// App 冒烟测试：无已存凭据时启动 → 主页渲染、未连接状态、六卡齐全。
// 不依赖真机/网络（SharedPreferences mock，无凭据则不发起 MQTT 连接）。
import 'package:flutter_test/flutter_test.dart';
import 'package:petfeeder_app/main.dart';
import 'package:provider/provider.dart';
import 'package:petfeeder_app/app_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('无凭据启动：标题/未连接/六卡与关键控件齐全', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppModel()..init(),
        child: const PetFeederApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('宠物定时喂食器'), findsOneWidget);
    expect(find.text('未连接'), findsOneWidget);
    // 六卡标签（与网页 v1.5 顺序一致）
    expect(find.text('粮质量 · 储粮环境评估'), findsOneWidget);
    expect(find.text('感知层 · 实时数据'), findsOneWidget);
    expect(find.text('应用层 · 远程控制'), findsOneWidget);
    expect(find.text('定时喂食 · 阈值（设备NVS保存）'), findsOneWidget);
    expect(find.text('事件 · 日志'), findsOneWidget);
    // 关键控件
    expect(find.text('立即喂食一次'), findsOneWidget);
    expect(find.text('一点点'), findsOneWidget);
    expect(find.text('刚好'), findsOneWidget);
    expect(find.text('管饱'), findsOneWidget);
    expect(find.text('下发并保存'), findsOneWidget);
    // v1.3 蓝牙遥控卡（事件日志前）：未连接态 + 六键
    expect(find.text('蓝牙遥控 · OLED 设置'), findsOneWidget);
    expect(find.text('蓝牙未连接'), findsOneWidget);
    expect(find.text('连接蓝牙'), findsOneWidget);
    expect(find.text('OK'), findsOneWidget);
    expect(find.text('返回'), findsOneWidget);
    // 无独立静音按钮（网页已删，App 也不做）
    expect(find.text('静音'), findsNothing);
  });

  testWidgets('演示模式：模拟数据渲染，粮质量卡出现等级', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final model = AppModel();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppModel>.value(
        value: model,
        child: const PetFeederApp(),
      ),
    );
    await tester.pumpAndSettle();
    model.startDemo();
    await tester.pumpAndSettle();
    expect(find.text('演示模式'), findsOneWidget);
    expect(find.text('优良'), findsOneWidget); // 第 0 档
    expect(find.text('80'), findsOneWidget); // 料仓余粮初始 80%
    model.dispose();
  });
}