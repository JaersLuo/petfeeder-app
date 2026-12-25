// 主页布局结构测试（390x844 手机视口）：断言卡片顺序、关键控件存在、无渲染异常。
// 不做 golden 像素比对（跨平台字体渲染不稳定，CI 会误报）；
// 视觉截图证据见 Flutter/visual_qa_home.png（本地 --update-goldens 生成）。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petfeeder_app/main.dart';
import 'package:petfeeder_app/app_model.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('手机视口主页：卡片顺序与关键控件齐全，无溢出异常', (tester) async {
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

    // 无渲染异常（溢出/布局错误会以 exception 形式记录）
    expect(tester.takeException(), isNull);

    // 卡片标签按网页 v1.5 顺序出现
    final labels = [
      '粮质量 · 储粮环境评估',
      '感知层 · 实时数据',
      '应用层 · 远程控制',
      '定时喂食 · 阈值（设备NVS保存）',
      '蓝牙遥控 · OLED 设置',
      '事件 · 日志',
    ];
    final positions = <double>[];
    for (final l in labels) {
      final f = find.text(l);
      expect(f, findsOneWidget, reason: '缺少卡片: $l');
      positions.add(tester.getTopLeft(f).dy);
    }
    // 自上而下递增（滚动视图里未滚动的卡在视口外也能取到逻辑坐标）
    for (var i = 1; i < positions.length; i++) {
      expect(positions[i] > positions[i - 1], isTrue,
          reason: '卡片顺序错乱: ${labels[i]}');
    }

    // 演示模式状态与数据
    expect(find.text('演示模式'), findsOneWidget);
    expect(find.text('优良'), findsOneWidget);
    expect(find.text('立即喂食一次'), findsOneWidget);
    expect(find.text('下发并保存'), findsOneWidget);
    model.dispose();
  });
}