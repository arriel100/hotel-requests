import 'package:flutter/material.dart';

import '../api.dart';
import '../main.dart';
import '../models.dart';
import '../widgets.dart';

/// One request: what was asked, what happened so far, and the next step.
class RequestDetails extends StatefulWidget {
  const RequestDetails({super.key, required this.api, required this.request});

  final Api api;
  final HotelRequest request;

  @override
  State<RequestDetails> createState() => _RequestDetailsState();
}

class _RequestDetailsState extends State<RequestDetails> {
  late HotelRequest _r = widget.request;
  List<HistoryEntry>? _history;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    try {
      final h = await widget.api.history(_r.id);
      if (mounted) setState(() => _history = h);
    } on ApiError catch (e) {
      if (mounted) showError(context, widget.api, e);
    }
  }

  Future<void> _move(Status next) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final r = await widget.api.changeStatus(_r, next);
      if (!mounted) return;
      setState(() => _r = r);
      await _loadHistory();
    } on ApiError catch (e) {
      if (!mounted) return;
      showError(context, widget.api, e);
      // Someone else was faster: go back to the list, which loads again.
      if (e.status == 409) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('לבטל את הבקשה?'),
        content: const Text('אי אפשר להחזיר בקשה שבוטלה.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: const Text('חזרה'),
          ),
          TextButton(
            onPressed: () => Navigator.of(c).pop(true),
            child: const Text('ביטול הבקשה'),
          ),
        ],
      ),
    );
    if (sure == true && mounted) await _move(Status.cancelled);
  }

  @override
  Widget build(BuildContext context) {
    final role = widget.api.session?.role;
    final canWork = role == Role.reception || role == Role.housekeeping;
    return Scaffold(
      appBar: AppBar(title: Text('בקשה מספר ${_r.id}')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Row(
              children: [
                Icon(serviceIcon(_r.icon), size: 52, color: deep),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _r.service,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'חדר ${_r.room}',
                        style: const TextStyle(fontSize: 18),
                      ),
                    ],
                  ),
                ),
                StatusChip(_r.status),
              ],
            ),
            if (_r.note.isNotEmpty) ...[
              const SizedBox(height: 18),
              Card(
                margin: EdgeInsets.zero,
                color: mist,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(_r.note, style: const TextStyle(fontSize: 18)),
                ),
              ),
            ],
            const SizedBox(height: 24),
            if (canWork && _r.status == Status.newRequest)
              FilledButton.icon(
                onPressed: _busy ? null : () => _move(Status.inProgress),
                icon: const Icon(Icons.directions_run),
                label: const Text('התחלת טיפול'),
              ),
            if (canWork && _r.status == Status.inProgress)
              FilledButton.icon(
                onPressed: _busy ? null : () => _move(Status.done),
                icon: const Icon(Icons.check),
                label: const Text('סיום הטיפול'),
              ),
            if (role == Role.reception && _r.status.isOpen) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: _busy ? null : _cancel,
                child: const Text('ביטול הבקשה'),
              ),
            ],
            const SizedBox(height: 20),
            const Text(
              'מה קרה עד עכשיו',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            for (final h in _history ?? const <HistoryEntry>[])
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(h.status.icon, color: deep),
                title: Text(h.status.label),
                subtitle: Text('${h.changedBy}, ${formatTime(h.changedAt)}'),
              ),
          ],
        ),
      ),
    );
  }
}
