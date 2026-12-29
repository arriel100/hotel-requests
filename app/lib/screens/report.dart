import 'package:flutter/material.dart';

import '../api.dart';
import '../main.dart';
import '../models.dart';
import '../widgets.dart';

/// The manager's report: how many requests, about what, and how fast.
class ReportPage extends StatefulWidget {
  const ReportPage({super.key, required this.api});

  final Api api;

  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  Map<String, dynamic>? _data;
  ApiError? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await widget.api.report();
      if (mounted) {
        setState(() {
          _data = d;
          _error = null;
        });
      }
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
      if (e.status == 401) showError(context, widget.api, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    if (error != null) {
      return PageMessage(error.message, icon: Icons.wifi_off, onRetry: _load);
    }
    final d = _data;
    if (d == null) return const Center(child: CircularProgressIndicator());
    final total = d['total'] as int;
    if (total == 0) {
      return const PageMessage('עוד אין בקשות לדוח', icon: Icons.bar_chart);
    }
    final minutes = d['avg_minutes'];
    final byStatus = {
      for (final j in d['by_status'] as List) Status.of(j['status']): j['n'] as int,
    };
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Row(
            children: [
              _tile('$total', 'בקשות בסך הכול'),
              const SizedBox(width: 12),
              _tile(minutes == null ? '-' : '$minutes', 'דקות טיפול בממוצע'),
            ],
          ),
          _title('לפי סטטוס'),
          for (final s in Status.values)
            _bar(s.label, byStatus[s] ?? 0, total, s.color),
          _title('לפי שירות'),
          for (final j in d['by_service'] as List)
            _bar(j['service'] as String, j['n'] as int, total, orange),
          const SizedBox(height: 24),
          Card(
            margin: EdgeInsets.zero,
            color: mist,
            child: ListTile(
              leading: const Icon(Icons.science, color: deep),
              title: const Text('חיבור ל-REZID.NET: הדמיה בלבד'),
              subtitle: Text(
                '${d['razid_demo']} בקשות היו נשלחות. אין חיבור אמיתי',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _title(String text) => Padding(
    padding: const EdgeInsets.only(top: 26, bottom: 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
    ),
  );

  Widget _tile(String number, String label) => Expanded(
    child: Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: deep,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Text(
            number,
            style: const TextStyle(
              color: Color(0xFFFFC95C),
              fontSize: 38,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white),
          ),
        ],
      ),
    ),
  );

  Widget _bar(String label, int n, int total, Color color) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        SizedBox(width: 110, child: Text(label)),
        Expanded(
          child: LinearProgressIndicator(
            value: n / total,
            minHeight: 16,
            color: color,
            backgroundColor: mist,
            borderRadius: BorderRadius.circular(8),
          ),
        ),
        SizedBox(width: 36, child: Text('$n', textAlign: TextAlign.end)),
      ],
    ),
  );
}
