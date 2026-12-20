import 'package:flutter/material.dart';
import 'notifications.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.notifications_active_outlined),
            title: const Text('اختبار الإشعار'),
            subtitle: const Text('يصلك إشعار بعد 10 ثواني بأزرار نعم / لا / تأجيل'),
            onTap: () async {
              await NotificationService.scheduleTest();
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('تم. اطلع من التطبيق وانتظر 10 ثواني')),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'إذا ما وصلت الإشعارات: من إعدادات الجوال > التطبيقات > يومياتي، '
          'فعّل التشغيل التلقائي (Autostart) وخلّ البطارية "بدون قيود". '
          'هذا مهم خصوصاً في أجهزة شاومي.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}
