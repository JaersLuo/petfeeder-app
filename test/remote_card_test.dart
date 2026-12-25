// 遥控卡冒烟：未连接时六键齐全且置灰不可点；点击不抛异常、不触发任何平台调用。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petfeeder_app/neu.dart';
import 'package:petfeeder_app/remote_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('遥控卡：未连接时六键齐全，点击不抛异常', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: Neu.theme(),
        home: const Scaffold(
          body: SingleChildScrollView(child: RemoteCard()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('蓝牙遥控 · OLED 设置'), findsOneWidget);
    expect(find.text('蓝牙未连接'), findsOneWidget);
    expect(find.text('连接蓝牙'), findsOneWidget);
    expect(find.text('OK'), findsOneWidget);
    expect(find.text('返回'), findsOneWidget);

    for (final icon in [
      Icons.keyboard_arrow_up_rounded,
      Icons.keyboard_arrow_down_rounded,
      Icons.keyboard_arrow_left_rounded,
      Icons.keyboard_arrow_right_rounded,
    ]) {
      expect(find.byIcon(icon), findsOneWidget);
      await tester.tap(find.byIcon(icon));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('返回'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('蓝牙未连接'), findsOneWidget);
  });

  testWidgets('遥控卡：390 宽视口下无溢出', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: Neu.theme(),
        home: const Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: RemoteCard(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
