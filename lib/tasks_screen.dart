import 'package:flutter/material.dart';
import 'db.dart';
import 'models.dart';
import 'task_form.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});
  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  List<Task> _tasks = [];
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
    final all = await AppDb.instance.allTasks();
    if (!mounted) return;
    setState(() {
      _tasks = all;
      _loading = false;
    });
  }

  void _openForm([Task? t]) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => TaskForm(task: t)));
  }

  Future<void> _confirmDelete(Task t) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('حذف المهمة؟'),
        content: Text('سيتم حذف "${t.name}". سجلها السابق يبقى محفوظاً.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('حذف')),
        ],
      ),
    );
    if (ok != true) return;
    await AppDb.instance.softDelete(t.id!);
    dataVersion.value++;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _tasks.isEmpty
              ? const Center(child: Text('ما أضفت مهام بعد. اضغط + للإضافة.'))
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 88),
                  itemCount: _tasks.length,
                  itemBuilder: (context, i) {
                    final t = _tasks[i];
                    return ListTile(
                      title: Text(t.name),
                      subtitle: Text('${t.categoryLabel} • ${t.timeLabel} • ${t.repeatSummary}'),
                      onTap: () => _openForm(t),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Switch(
                            value: t.enabled,
                            onChanged: (v) async {
                              await AppDb.instance.setEnabled(t.id!, v);
                              dataVersion.value++;
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => _confirmDelete(t),
                          ),
                        ],
                      ),
                    );
                  },
                ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openForm(),
        child: const Icon(Icons.add),
      ),
    );
  }
}
