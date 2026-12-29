import 'dart:math';

import 'package:flutter/material.dart';

import '../api.dart';
import '../main.dart';
import '../models.dart';
import '../widgets.dart';

/// Checks the request before sending, then shows the confirmation.
class NewRequestScreen extends StatefulWidget {
  const NewRequestScreen({super.key, required this.api, required this.service});

  final Api api;
  final Service service;

  @override
  State<NewRequestScreen> createState() => _NewRequestScreenState();
}

class _NewRequestScreenState extends State<NewRequestScreen> {
  final _note = TextEditingController();

  /// Stays the same if sending is tried again, so the server never saves it twice.
  final _key = List.generate(
    4,
    (_) => Random.secure().nextInt(1 << 32).toRadixString(16),
  ).join('-');
  bool _busy = false;
  HotelRequest? _sent;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final r = await widget.api.send(
        widget.service.id,
        _note.text.trim(),
        _key,
      );
      if (mounted) setState(() => _sent = r);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showError(context, widget.api, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sent = _sent;
    return Scaffold(
      appBar: AppBar(title: Text(sent == null ? 'הבקשה שלכם' : 'אישור')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: sent == null ? _form() : _confirmation(sent),
          ),
        ),
      ),
    );
  }

  List<Widget> _form() => [
    Card(
      margin: EdgeInsets.zero,
      color: mist,
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: Icon(serviceIcon(widget.service.icon), size: 44, color: deep),
        title: Text(
          widget.service.name,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        subtitle: Text(widget.api.session?.name ?? ''),
      ),
    ),
    const SizedBox(height: 20),
    TextField(
      key: const Key('note'),
      controller: _note,
      enabled: !_busy,
      maxLength: 200,
      minLines: 3,
      maxLines: 5,
      decoration: const InputDecoration(
        labelText: 'הערה (לא חובה)',
        hintText: 'למשל: שתי מגבות גדולות',
        alignLabelWithHint: true,
      ),
    ),
    const SizedBox(height: 16),
    FilledButton.icon(
      onPressed: _busy ? null : _send,
      icon: const Icon(Icons.send),
      label: Text(_busy ? 'שולח...' : 'שליחה'),
    ),
  ];

  List<Widget> _confirmation(HotelRequest r) => [
    const SizedBox(height: 32),
    const Icon(Icons.check_circle, size: 130, color: orange),
    const SizedBox(height: 20),
    const Text(
      'הבקשה התקבלה',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold),
    ),
    const SizedBox(height: 10),
    Text(
      'בקשה מספר ${r.id}: ${r.service}',
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 20),
    ),
    const SizedBox(height: 10),
    const Text(
      'אפשר לעקוב אחריה במסך ״הבקשות שלי״',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 16),
    ),
    const SizedBox(height: 36),
    FilledButton(
      onPressed: () => Navigator.of(context).pop(true),
      child: const Text('לבקשות שלי'),
    ),
  ];
}
