import 'package:flutter/material.dart';
import 'db.dart';
import 'models.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Task> _tasks = [];
  Map<int, TaskResponse> _responses = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    dataVersion.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    dataVersion.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    await AppDb.instance.markUnanswered();
    final today = DateTime.now();
    final all = await AppDb.instance.allTasks();
    final todays = all.where((t) => t.occursOn(today)).toList()
      ..sort((a, b) => (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute));
    final res = await AppDb.instance.responsesForDate(dateKey(today));
    if (!mounted) return;
    setState(() {
      _tasks = todays;
      _responses = res;
      _loading = false;
    });
  }

  Future<void> _done(Task t) async {
    await AppDb.instance.saveResponse(t.id!, dateKey(DateTime.now()), 'done');
    dataVersion.value++;
  }

  Future<void> _missed(Task t) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('وش السبب؟'),
        children: [
          for (final r in missReasons)
            SimpleDialogOption(onPressed: () => Navigator.pop(c, r), child: Text(r)),
        ],
      ),
    );
    if (reason == null) return;
    await AppDb.instance.saveResponse(t.id!, dateKey(DateTime.now()), 'missed', reason: reason);
    dataVersion.value++;
  }

  Future<void> _postpone(Task t) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
      helpText: 'الوقت الجديد',
    );
    if (picked == null) return;
    await AppDb.instance.saveResponse(
      t.id!,
      dateKey(DateTime.now()),
      'postponed',
      postponedTo: '${two(picked.hour)}:${two(picked.minute)}',
    );
    dataVersion.value++;
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_tasks.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'ما عندك مهام اليوم.\nأضف مهمة من تبويب المهام.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final done = _tasks.where((t) => _responses[t.id]?.status == 'done').length;
    final total = _tasks.length;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('أنجزت $done من $total', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        LinearProgressIndicator(value: total == 0 ? 0 : done / total),
        const SizedBox(height: 16),
        for (final t in _tasks) _card(t),
      ],
    );
  }

  Widget _card(Task t) {
    final r = _responses[t.id];
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    String status;
    Color color;
    if (r == null) {
      if (now.isBefore(t.dueAt(today))) {
        status = 'قادمة';
        color = Colors.blueGrey;
      } else if (now.isAfter(t.unansweredAfter(today))) {
        status = 'غير مجاب';
        color = Colors.orange;
      } else {
        status = 'بانتظار ردك';
        color = Colors.orange;
      }
    } else if (r.status == 'done') {
      status = 'تم';
      color = Colors.green;
    } else if (r.status == 'missed') {
      status = 'لم تُنجز: ${r.reason ?? ''}';
      color = Theme.of(context).colorScheme.error;
    } else if (r.status == 'unanswered') {
      status = 'غير مجاب';
      color = Colors.orange;
    } else {
      status = 'مؤجلة إلى ${r.postponedTo ?? ''}';
      color = Colors.amber.shade800;
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(t.name, style: Theme.of(context).textTheme.titleMedium),
                ),
                Text(t.timeLabel),
              ],
            ),
            const SizedBox(height: 4),
            Text(t.followUpQuestion, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            Text(status, style: TextStyle(color: color, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: OutlinedButton(onPressed: () => _done(t), child: const Text('نعم'))),
                const SizedBox(width: 8),
                Expanded(child: OutlinedButton(onPressed: () => _missed(t), child: const Text('لا'))),
                const SizedBox(width: 8),
                Expanded(child: OutlinedButton(onPressed: () => _postpone(t), child: const Text('تأجيل'))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
