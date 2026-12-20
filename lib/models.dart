String two(int n) => n.toString().padLeft(2, '0');

String dateKey(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}';

DateTime parseDateKey(String s) {
  final p = s.split('-');
  return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
}

const categories = {
  'personal': 'شخصي',
  'health': 'صحي',
  'sport': 'رياضي',
  'nutrition': 'تغذوي',
  'sleep': 'نوم',
  'appointment': 'موعد',
};

const repeatTypes = {
  'once': 'مرة واحدة',
  'daily': 'يومي',
  'weekly': 'أسبوعي',
  'monthly': 'شهري',
};

const weekdayNames = {
  1: 'الاثنين',
  2: 'الثلاثاء',
  3: 'الأربعاء',
  4: 'الخميس',
  5: 'الجمعة',
  6: 'السبت',
  7: 'الأحد',
};

const weekdayOrder = [6, 7, 1, 2, 3, 4, 5];

const missReasons = [
  'ضيق الوقت',
  'التعب',
  'نسيت',
  'ظرف طارئ',
  'ما كان عندي رغبة',
  'سبب آخر',
];

const followupCounts = [0, 1, 2, 3];
const followupIntervals = [5, 10, 15, 30, 60];

class Task {
  final int? id;
  final String name;
  final String? description;
  final String category;
  final int hour;
  final int minute;
  final DateTime startDate;
  final DateTime? endDate;
  final String repeatType;
  final List<int> repeatDays;
  final String? question;
  final bool enabled;
  final int followupCount;
  final int followupInterval;
  final DateTime? createdAt;

  const Task({
    this.id,
    required this.name,
    this.description,
    required this.category,
    required this.hour,
    required this.minute,
    required this.startDate,
    this.endDate,
    required this.repeatType,
    this.repeatDays = const [],
    this.question,
    this.enabled = true,
    this.followupCount = 2,
    this.followupInterval = 15,
    this.createdAt,
  });

  String get timeLabel => '${two(hour)}:${two(minute)}';
  String get categoryLabel => categories[category] ?? category;

  String get followUpQuestion {
    final q = question?.trim() ?? '';
    return q.isNotEmpty ? q : 'هل أنجزت: $name؟';
  }

  /// وقت استحقاق المهمة في يوم معيّن.
  DateTime dueAt(DateTime day) => DateTime(day.year, day.month, day.day, hour, minute);

  /// بعد هذا الوقت بدون رد تُسجَّل "غير مجاب".
  DateTime unansweredAfter(DateTime day) =>
      dueAt(day).add(Duration(minutes: (followupCount + 1) * followupInterval));

  String get repeatSummary {
    switch (repeatType) {
      case 'once':
        return 'مرة واحدة (${dateKey(startDate)})';
      case 'daily':
        return 'يومي';
      case 'weekly':
        final names = weekdayOrder
            .where((d) => repeatDays.contains(d))
            .map((d) => weekdayNames[d])
            .join('، ');
        return 'أسبوعي: $names';
      case 'monthly':
        return 'شهري (يوم ${startDate.day})';
    }
    return repeatType;
  }

  bool occursOn(DateTime day) {
    if (!enabled) return false;
    final d = DateTime(day.year, day.month, day.day);
    if (d.isBefore(startDate)) return false;
    if (endDate != null && d.isAfter(endDate!)) return false;
    switch (repeatType) {
      case 'once':
        return d == startDate;
      case 'daily':
        return true;
      case 'weekly':
        return repeatDays.contains(d.weekday);
      case 'monthly':
        final last = DateTime(d.year, d.month + 1, 0).day;
        final target = startDate.day > last ? last : startDate.day;
        return d.day == target;
    }
    return false;
  }

  Map<String, Object?> toMap() => {
        'name': name,
        'description': description,
        'category': category,
        'hour': hour,
        'minute': minute,
        'start_date': dateKey(startDate),
        'end_date': endDate == null ? null : dateKey(endDate!),
        'repeat_type': repeatType,
        'repeat_days': repeatDays.join(','),
        'question': question,
        'enabled': enabled ? 1 : 0,
        'followup_count': followupCount,
        'followup_interval': followupInterval,
      };

  factory Task.fromMap(Map<String, Object?> m) {
    final daysStr = (m['repeat_days'] as String?) ?? '';
    return Task(
      id: m['id'] as int?,
      name: m['name'] as String,
      description: m['description'] as String?,
      category: m['category'] as String,
      hour: m['hour'] as int,
      minute: m['minute'] as int,
      startDate: parseDateKey(m['start_date'] as String),
      endDate: m['end_date'] == null ? null : parseDateKey(m['end_date'] as String),
      repeatType: m['repeat_type'] as String,
      repeatDays: daysStr.isEmpty ? [] : daysStr.split(',').map(int.parse).toList(),
      question: m['question'] as String?,
      enabled: (m['enabled'] as int) == 1,
      followupCount: (m['followup_count'] as int?) ?? 2,
      followupInterval: (m['followup_interval'] as int?) ?? 15,
      createdAt: m['created_at'] == null ? null : DateTime.tryParse(m['created_at'] as String),
    );
  }
}

class TaskResponse {
  final int taskId;
  final String date;
  final String status; // done | missed | postponed | unanswered
  final String? reason;
  final String? postponedTo;

  const TaskResponse({
    required this.taskId,
    required this.date,
    required this.status,
    this.reason,
    this.postponedTo,
  });
}
