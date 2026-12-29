import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import '../main.dart';
import '../models.dart';
import '../widgets.dart';
import 'new_request.dart';

/// The guest's two pages: choose a service, and follow my requests.
class GuestHome extends StatefulWidget {
  const GuestHome({super.key, required this.api});

  final Api api;

  @override
  State<GuestHome> createState() => _GuestHomeState();
}

class _GuestHomeState extends State<GuestHome> {
  int _page = 0;
  List<Service>? _services;
  List<HotelRequest>? _mine;
  ApiError? _error;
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
    try {
      final services = _services ?? await widget.api.services();
      final mine = await widget.api.myRequests();
      if (!mounted) return;
      setState(() {
        _services = services;
        _mine = mine;
        _error = null;
      });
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

  Future<void> _choose(Service s) async {
    final sent = await Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) => NewRequestScreen(api: widget.api, service: s),
      ),
    );
    if (sent == true && mounted) setState(() => _page = 1);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final Widget body;
    if (_mine == null || _services == null) {
      body = _error == null
          ? const Center(child: CircularProgressIndicator())
          : PageMessage(
              _error!.message,
              icon: Icons.wifi_off,
              onRetry: _load,
            );
    } else {
      body = _page == 0 ? _servicesPage(_services!) : _minePage(_mine!);
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.api.session?.name ?? ''),
        actions: [LogoutButton(api: widget.api)],
      ),
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _page,
        onDestinationSelected: (p) => setState(() => _page = p),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.room_service),
            label: 'בקשה חדשה',
          ),
          NavigationDestination(icon: Icon(Icons.list_alt), label: 'הבקשות שלי'),
        ],
      ),
    );
  }

  Widget _servicesPage(List<Service> services) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'מה תרצו לבקש?',
          style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
        ),
      ),
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 1.15,
        children: [
          for (final s in services)
            Card(
              margin: EdgeInsets.zero,
              color: mist,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _choose(s),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(serviceIcon(s.icon), size: 46, color: deep),
                    const SizedBox(height: 10),
                    Text(
                      s.name,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ],
  );

  Widget _minePage(List<HotelRequest> mine) => mine.isEmpty
      ? const PageMessage('עוד לא שלחתם בקשות', icon: Icons.inbox)
      : RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 10),
            children: [for (final r in mine) RequestCard(r)],
          ),
        );
}
