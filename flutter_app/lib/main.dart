import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core/config/app_config.dart';
import 'core/theme/app_theme.dart';
import 'data/repositories/app_controller.dart';
import 'presentation/app_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: AppColors.headerBg,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppColors.ink,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const HotPotatoApp());
}

class HotPotatoApp extends StatefulWidget {
  const HotPotatoApp({super.key});

  @override
  State<HotPotatoApp> createState() => _HotPotatoAppState();
}

class _HotPotatoAppState extends State<HotPotatoApp> {
  late final AppController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AppController();
    _ctrl.init();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.buildDarkTheme(),
      home: ListenableBuilder(
        listenable: _ctrl,
        builder: (context, _) => AppShell(ctrl: _ctrl),
      ),
    );
  }
}
