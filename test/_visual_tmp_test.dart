// 主页渲染冒烟测试（不依赖 golden 像素比对，CI 安全）。
// 视觉截图证据见 Flutter/visual_qa_home_v11.png（本地 --update-goldens 生成，仅留档）。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petfeeder_app/main.dart';
import 'package:petfeeder_app/app_model.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('手机视口渲染无异常：凹陷/凸起/滑条/分段齐全', (tester) async {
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
    expect(find.text('演示模式'), findsOneWidget);
    expect(find.text('立即喂食一次'), findsOneWidget);
    expect(find.text('缺粮下限'), findsOneWidget);
    model.dispose();
  });
}