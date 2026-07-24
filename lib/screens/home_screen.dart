import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/task.dart';
import '../services/notification_service.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import 'add_edit_task_screen.dart';
import 'task_detail_screen.dart';

class HomeScreen extends StatefulWidget {
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;

  const HomeScreen({
    super.key,
    required this.themeMode,
    required this.onThemeModeChanged,
  });

  @override
  State<HomeScreen> createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen> {
  final _storage = StorageService();
  List<Task> _tasks = [];
  bool _loading = true;
  bool _exactAlarmWarning = false;

  @override
  void initState() {
    super.initState();
    _load();
    _checkExactAlarmPermission();
  }

  Future<void> _checkExactAlarmPermission() async {
    final ok = await NotificationService.instance.canScheduleExactAlarms();
    if (mounted) setState(() => _exactAlarmWarning = !ok);
  }

  /// Called from main.dart after a notification tap navigation returns, or
  /// whenever the list needs a manual refresh.
  Future<void> load() => _load();

  Future<void> _load() async {
    setState(() => _loading = true);
    final tasks = await _storage.loadTasks();
    if (mounted) {
      setState(() {
        _tasks = tasks;
        _loading = false;
      });
    }
  }

  Future<void> _openTask(Task task) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => TaskDetailScreen(taskId: task.id)),
    );
    _load();
  }

  Future<void> _addTask() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const AddEditTaskScreen()),
    );
    if (created == true) _load();
  }

  void _cycleThemeMode() {
    final next = switch (widget.themeMode) {
      ThemeMode.system => ThemeMode.light,
      ThemeMode.light => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.system,
    };
    widget.onThemeModeChanged(next);
  }

  IconData get _themeIcon => switch (widget.themeMode) {
        ThemeMode.system => Icons.brightness_auto,
        ThemeMode.light => Icons.light_mode,
        ThemeMode.dark => Icons.dark_mode,
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gold To-Do'),
        actions: [
          IconButton(
            tooltip: 'Toggle theme (${widget.themeMode.name})',
            icon: Icon(_themeIcon),
            onPressed: _cycleThemeMode,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _addTask,
        child: const Icon(Icons.add),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  if (_exactAlarmWarning) _ExactAlarmBanner(onFixed: _checkExactAlarmPermission),
                  Expanded(child: _buildList()),
                ],
              ),
      ),
    );
  }

  Widget _buildList() {
    if (_tasks.isEmpty) {
      return ListView(
        children: const [
          SizedBox(height: 120),
          Center(
            child: Text(
              'No tasks yet.\nTap + to add one with an offline reminder.',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      );
    }
    final dateFmt = DateFormat('MMM d, h:mm a');
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      itemCount: _tasks.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final task = _tasks[i];
        return Card(
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            leading: Icon(
              task.reminderEnabled ? Icons.alarm_on : Icons.alarm_off,
              color: task.isDone ? Colors.grey : AppColors.gold,
            ),
            title: Text(
              task.title,
              style: TextStyle(
                decoration: task.isDone ? TextDecoration.lineThrough : null,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(dateFmt.format(task.dateTime)),
            trailing: task.isDone
                ? const Icon(Icons.check_circle, color: Colors.green)
                : null,
            onTap: () => _openTask(task),
          ),
        );
      },
    );
  }
}

class _ExactAlarmBanner extends StatelessWidget {
  final VoidCallback onFixed;
  const _ExactAlarmBanner({required this.onFixed});

  @override
  Widget build(BuildContext context) {
    return MaterialBanner(
      backgroundColor: AppColors.gold.withValues(alpha: 0.15),
      content: const Text(
        'Exact alarm permission is off. Reminders may be delayed. '
        'Enable it in system settings for on-time offline alerts.',
      ),
      leading: const Icon(Icons.warning_amber_rounded, color: AppColors.goldDark),
      actions: [
        TextButton(
          onPressed: () async {
            await NotificationService.instance.requestPermissions();
            onFixed();
          },
          child: const Text('Fix'),
        ),
      ],
    );
  }
}
