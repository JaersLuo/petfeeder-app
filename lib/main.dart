/// PetFeeder App v1.0 —— 宠物定时喂食器手机控制台（对应固件 v1.5 协议）。
/// 与网页 web/index.html 功能一致；核心改进：登录一次凭据自动保存，启动自动重连。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'app_model.dart';
import 'home_page.dart';
import 'neu.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    systemNavigationBarColor: Neu.base,
    systemNavigationBarIconBrightness: Brightness.dark,
  ));
  runApp(
    ChangeNotifierProvider(
      create: (_) => AppModel()..init(),
      child: const PetFeederApp(),
    ),
  );
}

class PetFeederApp extends StatelessWidget {
  const PetFeederApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PetFeeder',
      debugShowCheckedModeBanner: false,
      theme: Neu.theme(),
      home: const HomePage(),
    );
  }
}