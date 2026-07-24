class Task {
  final String id;
  String title;
  String? notes;
  DateTime dateTime; // combined date + time for the reminder
  bool isDone;
  bool reminderEnabled;

  Task({
    required this.id,
    required this.title,
    this.notes,
    required this.dateTime,
    this.isDone = false,
    this.reminderEnabled = true,
  });

  /// Stable, deterministic notification id derived from the task id.
  /// flutter_local_notifications needs a 32-bit int id.
  int get notificationId => id.hashCode & 0x7fffffff;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'notes': notes,
        'dateTime': dateTime.toIso8601String(),
        'isDone': isDone,
        'reminderEnabled': reminderEnabled,
      };

  factory Task.fromJson(Map<String, dynamic> json) => Task(
        id: json['id'] as String,
        title: json['title'] as String,
        notes: json['notes'] as String?,
        dateTime: DateTime.parse(json['dateTime'] as String),
        isDone: json['isDone'] as bool? ?? false,
        reminderEnabled: json['reminderEnabled'] as bool? ?? true,
      );

  Task copyWith({
    String? title,
    String? notes,
    DateTime? dateTime,
    bool? isDone,
    bool? reminderEnabled,
  }) {
    return Task(
      id: id,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      dateTime: dateTime ?? this.dateTime,
      isDone: isDone ?? this.isDone,
      reminderEnabled: reminderEnabled ?? this.reminderEnabled,
    );
  }
}
