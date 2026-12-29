import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import '../main.dart';
import '../models.dart';
import '../widgets.dart';
import 'report.dart';
import 'request_details.dart';

/// The staff list. A manager also gets the report page.
class StaffHome extends StatefulWidget {
  const StaffHome({super.key, required this.api});

  final Api api;

  @override
  State<StaffHome> createState() => _StaffHomeState();
}

class _StaffHomeState extends State<StaffHome> {
  static const _filters = {
    'OPEN': 'פתוחות',
    'NEW': 'התקבלו',
    'IN_PROGRESS': 'בטיפול',
    'DONE': 'הושלמו',
    'CANCELLED': 'בוטלו',
  };

  late final Session _me = widget.api.session!;
  int _page = 0;
  String _status = 'OPEN';
  Service? _service;
  List<Service> _services = [];
  List<HotelRequest>? _list;
  ApiError? _error;

  /// The newest request seen so far. A higher number means a new request.
  int? _lastSeen;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final status = _status;
    final service = _service;
    try {
      if (_services.isEmpty) _services = await widget.api.services();
      final list = await widget.api.staffRequests(
        status: status,
        serviceId: service?.id,
      );
      final fresh = status == 'NEW' && service == null
          ? list
          : await widget.api.staffRequests(status: 'NEW');
      if (!mounted || status != _status || service != _service) return;
      setState(() {
        _list = list;
        _error = null;
      });
      _announce(fresh);
    } on ApiError catch (e) {
      if (!mounted) return;
      if (e.status == 401) {
        _timer?.cancel();
        showError(context, widget.api, e);
      } else {
        setState(() => _error = e);
      }
    }
  }

  void _announce(List<HotelRequest> fresh) {
    final newest = fresh.fold(0, (m, r) => r.id > m ? r.id : m);
    final before = _lastSeen;
    if (before == null || newest > before) _lastSeen = newest;
    if (before == null || newest <= before) return;
    final r = fresh.firstWhere((r) => r.id == newest);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('בקשה חדשה! חדר ${r.room}: ${r.service}')),
      );
  }

  void _filter(VoidCallback change) {
    setState(() {
      change();
      _list = null;
    });
    _load();
  }

  Future<void> _open(HotelRequest r) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RequestDetails(api: widget.api, request: r),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(_me.name),
      actions: [LogoutButton(api: widget.api)],
    ),
    body: _page == 0 ? _requestsPage() : ReportPage(api: widget.api),
    bottomNavigationBar: _me.role != Role.manager
        ? null
        : NavigationBar(
            selectedIndex: _page,
            onDestinationSelected: (p) => setState(() => _page = p),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.list_alt), label: 'בקשות'),
              NavigationDestination(icon: Icon(Icons.bar_chart), label: 'דוח'),
            ],
          ),
  );

  Widget _requestsPage() {
    final list = _list;
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              for (final f in _filters.entries)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                    label: Text(f.value),
                    selected: _status == f.key,
                    onSelected: (_) => _filter(() => _status = f.key),
                  ),
                ),
            ],
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: PopupMenuButton<int>(
              tooltip: 'סינון לפי שירות',
              onSelected: (id) => _filter(
                () => _service = id == 0
                    ? null
                    : _services.firstWhere((s) => s.id == id),
              ),
              itemBuilder: (_) => [
                const PopupMenuItem(value: 0, child: Text('כל השירותים')),
                for (final s in _services)
                  PopupMenuItem(value: s.id, child: Text(s.name)),
              ],
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.filter_list, color: deep),
                    const SizedBox(width: 6),
                    Text(
                      _service?.name ?? 'כל השירותים',
                      style: const TextStyle(fontSize: 16),
                    ),
                    const Icon(Icons.arrow_drop_down),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (_error != null && list != null)
          Container(
            width: double.infinity,
            color: const Color(0xFFFFE1D1),
            padding: const EdgeInsets.all(10),
            child: Text(_error!.message, textAlign: TextAlign.center),
          ),
        Expanded(
          child: list == null
              ? _error == null
                    ? const Center(child: CircularProgressIndicator())
                    : PageMessage(
                        _error!.message,
                        icon: Icons.wifi_off,
                        onRetry: _load,
                      )
              : list.isEmpty
              ? const PageMessage('אין כאן בקשות', icon: Icons.done_all)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 16),
                    children: [
                      for (final r in list)
                        RequestCard(r, showRoom: true, onTap: () => _open(r)),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}
