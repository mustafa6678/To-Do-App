import 'dart:async';
import 'package:flutter/material.dart';
import 'services/notification_service.dart';
import 'screens/home_screen.dart';
import 'screens/task_detail_screen.dart';
import 'theme/app_theme.dart';

final navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationService.instance.init();
  runApp(const GoldTodoApp());
}

class GoldTodoApp extends StatefulWidget {
  const GoldTodoApp({super.key});

  @override
  State<GoldTodoApp> createState() => _GoldTodoAppState();
}

class _GoldTodoAppState extends State<GoldTodoApp> {
  ThemeMode _themeMode = ThemeMode.system;
  StreamSubscription<String>? _tapSub;
  final _homeKey = GlobalKey<HomeScreenState>();

  @override
  void initState() {
    super.initState();
    _tapSub = notificationTapStream.stream.listen(_navigateToTask);
    _handleColdStartLaunch();
    _requestInitialPermissions();
  }

  Future<void> _requestInitialPermissions() async {
    // Ask for notification + exact-alarm permission up front so reminders
    // work the first time a task is created. Denials are handled gracefully
    // (a banner on the home screen prompts the user to fix it later).
    await NotificationService.instance.requestPermissions();
  }

  Future<void> _handleColdStartLaunch() async {
    final payload = await NotificationService.instance.getLaunchPayload();
    if (payload != null) {
      // Defer until the first frame/navigator is ready.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _navigateToTask(payload);
      });
    }
  }

  void _navigateToTask(String taskId) {
    final ctx = navigatorKey.currentState?.overlay?.context;
    if (ctx == null) return;
    navigatorKey.currentState?.push(
      MaterialPageRoute(builder: (_) => TaskDetailScreen(taskId: taskId)),
    );
  }

  @override
  void dispose() {
    _tapSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Gold To-Do',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: _themeMode,
      home: HomeScreen(
        key: _homeKey,
        themeMode: _themeMode,
        onThemeModeChanged: (mode) => setState(() => _themeMode = mode),
      ),
    );
  }
}
