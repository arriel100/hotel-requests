import 'package:flutter/material.dart';

import 'api.dart';
import 'main.dart';
import 'models.dart';
import 'screens/welcome.dart';

/// Shows an error. After a session has ended, goes back to the first screen.
void showError(BuildContext context, Api api, ApiError e) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(e.message)));
  if (e.status == 401 && api.session != null) {
    api.session = null;
    goToWelcome(context, api);
  }
}

void goToWelcome(BuildContext context, Api api) =>
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => WelcomeScreen(api: api)),
      (_) => false,
    );

class LogoutButton extends StatelessWidget {
  const LogoutButton({super.key, required this.api});

  final Api api;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'יציאה',
    icon: const Icon(Icons.logout),
    onPressed: () async {
      await api.logout();
      if (context.mounted) goToWelcome(context, api);
    },
  );
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});

  final Status status;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: status.color,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(status.icon, size: 16, color: const Color(0xFF0A2A30)),
        const SizedBox(width: 5),
        Text(
          status.label,
          style: const TextStyle(
            color: Color(0xFF0A2A30),
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    ),
  );
}

class RequestCard extends StatelessWidget {
  const RequestCard(this.request, {super.key, this.showRoom = false, this.onTap});

  final HotelRequest request;
  final bool showRoom;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final r = request;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: mist,
          child: Icon(serviceIcon(r.icon), color: deep),
        ),
        title: Text(
          showRoom ? 'חדר ${r.room}: ${r.service}' : r.service,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          [
            'בקשה מספר ${r.id}, ${formatTime(r.createdAt)}',
            if (r.note.isNotEmpty) r.note,
          ].join('\n'),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: StatusChip(r.status),
      ),
    );
  }
}

/// A full-page message: nothing here yet, or something went wrong.
class PageMessage extends StatelessWidget {
  const PageMessage(this.text, {super.key, required this.icon, this.onRetry});

  final String text;
  final IconData icon;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 64, color: const Color(0xFF41616A)),
          const SizedBox(height: 16),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 16),
            OutlinedButton(onPressed: onRetry, child: const Text('ניסיון נוסף')),
          ],
        ],
      ),
    ),
  );
}
