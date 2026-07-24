import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/task.dart';
import '../services/notification_service.dart';
import '../services/storage_service.dart';
import 'add_edit_task_screen.dart';

class TaskDetailScreen extends StatefulWidget {
  final String taskId;
  const TaskDetailScreen({super.key, required this.taskId});

  @override
  State<TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends State<TaskDetailScreen> {
  final _storage = StorageService();
  Task? _task;
  bool _loading = true;
  bool _notFound = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final task = await _storage.getTask(widget.taskId);
    setState(() {
      _task = task;
      _notFound = task == null;
      _loading = false;
    });
  }

  Future<void> _toggleDone() async {
    if (_task == null) return;
    final updated = _task!.copyWith(isDone: !_task!.isDone);
    await _storage.upsertTask(updated);
    if (updated.isDone) {
      await NotificationService.instance.cancelTaskReminder(updated);
    } else {
      await NotificationService.instance.scheduleTaskReminder(updated);
    }
    setState(() => _task = updated);
  }

  Future<void> _delete() async {
    if (_task == null) return;
    await NotificationService.instance.cancelTaskReminder(_task!);
    await _storage.deleteTask(_task!.id);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_notFound || _task == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Task')),
        body: const Center(child: Text('This task no longer exists.')),
      );
    }
    final task = _task!;
    final dateFmt = DateFormat('EEEE, MMM d, yyyy • h:mm a');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Task Details'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            onPressed: () async {
              final changed = await Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (_) => AddEditTaskScreen(existingTask: task),
                ),
              );
              if (changed == true) _load();
            },
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: _delete,
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              task.title,
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.alarm, size: 18),
                const SizedBox(width: 8),
                Text(dateFmt.format(task.dateTime)),
              ],
            ),
            if (task.notes != null && task.notes!.trim().isNotEmpty) ...[
              const SizedBox(height: 20),
              Text(task.notes!),
            ],
            const SizedBox(height: 24),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Mark as done'),
              value: task.isDone,
              onChanged: (_) => _toggleDone(),
            ),
          ],
        ),
      ),
    );
  }
}
