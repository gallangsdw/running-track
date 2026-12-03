import 'package:material_ui/material_ui.dart';

class ActivityDetailScreen extends StatelessWidget {
  const ActivityDetailScreen({required this.activityId, super.key});

  final String activityId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Detail Aktivitas')),
      body: Center(child: Text('Memuat aktivitas $activityId...')),
    );
  }
}
