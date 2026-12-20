import 'package:flutter/material.dart';
import 'db.dart';
import 'models.dart';

class TaskForm extends StatefulWidget {
  final Task? task;
  const TaskForm({super.key, this.task});
  @override
  State<TaskForm> createState() => _TaskFormState();
}

class _TaskFormState extends State<TaskForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _desc;
  late final TextEditingController _question;
  String _category = 'personal';
  TimeOfDay _time = const TimeOfDay(hour: 8, minute: 0);
  String _repeat = 'daily';
  final Set<int> _days = {};
  late DateTime _start;
  DateTime? _end;
  int _fCount = 2;
  int _fInterval = 15;

  @override
  void initState() {
    super.initState();
    final t = widget.task;
    _name = TextEditingController(text: t?.name ?? '');
    _desc = TextEditingController(text: t?.description ?? '');
    _question = TextEditingController(text: t?.question ?? '');
    final now = DateTime.now();
    _start = DateTime(now.year, now.month, now.day);
    if (t != null) {
      _category = t.category;
      _time = TimeOfDay(hour: t.hour, minute: t.minute);
      _repeat = t.repeatType;
      _days.addAll(t.repeatDays);
      _start = t.startDate;
      _end = t.endDate;
      _fCount = t.followupCount;
      _fInterval = t.followupInterval;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    _question.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final p = await showTimePicker(context: context, initialTime: _time);
    if (p != null) setState(() => _time = p);
  }

  Future<void> _pickStart() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _start,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => _start = DateTime(d.year, d.month, d.day));
  }

  Future<void> _pickEnd() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _end ?? _start,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => _end = DateTime(d.year, d.month, d.day));
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_repeat == 'weekly' && _days.isEmpty) {
      _snack('اختر يوماً واحداً على الأقل');
      return;
    }
    if (_repeat != 'once' && _end != null && _end!.isBefore(_start)) {
      _snack('تاريخ النهاية قبل تاريخ البداية');
      return;
    }
    final desc = _desc.text.trim();
    final q = _question.text.trim();
    final task = Task(
      id: widget.task?.id,
      name: _name.text.trim(),
      description: desc.isEmpty ? null : desc,
      category: _category,
      hour: _time.hour,
      minute: _time.minute,
      startDate: _start,
      endDate: _repeat == 'once' ? null : _end,
      repeatType: _repeat,
      repeatDays: _repeat == 'weekly' ? (_days.toList()..sort()) : [],
      question: q.isEmpty ? null : q,
      enabled: widget.task?.enabled ?? true,
      followupCount: _fCount,
      followupInterval: _fInterval,
    );
    if (task.id == null) {
      await AppDb.instance.insertTask(task);
    } else {
      await AppDb.instance.updateTask(task);
    }
    dataVersion.value++;
    if (!mounted) return;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.task != null;
    return Scaffold(
      appBar: AppBar(title: Text(isEdit ? 'تعديل المهمة' : 'مهمة جديدة')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'اسم المهمة', border: OutlineInputBorder()),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'اكتب اسم المهمة' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _desc,
              decoration: const InputDecoration(labelText: 'وصف (اختياري)', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 16),
            const Text('التصنيف'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final e in categories.entries)
                  ChoiceChip(
                    label: Text(e.value),
                    selected: _category == e.key,
                    onSelected: (_) => setState(() => _category = e.key),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.access_time),
              title: const Text('الوقت'),
              trailing: Text('${two(_time.hour)}:${two(_time.minute)}'),
              onTap: _pickTime,
            ),
            const SizedBox(height: 8),
            const Text('التكرار'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final e in repeatTypes.entries)
                  ChoiceChip(
                    label: Text(e.value),
                    selected: _repeat == e.key,
                    onSelected: (_) => setState(() => _repeat = e.key),
                  ),
              ],
            ),
            if (_repeat == 'weekly') ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  for (final d in weekdayOrder)
                    FilterChip(
                      label: Text(weekdayNames[d]!),
                      selected: _days.contains(d),
                      onSelected: (v) => setState(() => v ? _days.add(d) : _days.remove(d)),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event),
              title: Text(_repeat == 'once' ? 'التاريخ' : 'تبدأ من'),
              trailing: Text(dateKey(_start)),
              onTap: _pickStart,
            ),
            if (_repeat != 'once')
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_busy),
                title: const Text('تنتهي في (اختياري)'),
                trailing: _end == null
                    ? const Text('بدون نهاية')
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(dateKey(_end!)),
                          IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () => setState(() => _end = null),
                          ),
                        ],
                      ),
                onTap: _pickEnd,
              ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _question,
              decoration: const InputDecoration(
                labelText: 'سؤال المتابعة (اختياري)',
                hintText: 'مثال: هل ذهبت للنادي؟',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            const Text('كم مرة نعيد التذكير إذا ما ردّيت؟'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final c in followupCounts)
                  ChoiceChip(
                    label: Text(c == 0 ? 'بدون' : '$c'),
                    selected: _fCount == c,
                    onSelected: (_) => setState(() => _fCount = c),
                  ),
              ],
            ),
            if (_fCount > 0) ...[
              const SizedBox(height: 12),
              const Text('كل كم دقيقة؟'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final i in followupIntervals)
                    ChoiceChip(
                      label: Text('$i د'),
                      selected: _fInterval == i,
                      onSelected: (_) => setState(() => _fInterval = i),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(onPressed: _save, child: const Text('حفظ')),
          ],
        ),
      ),
    );
  }
}
