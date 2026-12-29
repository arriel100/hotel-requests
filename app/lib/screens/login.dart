import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../models.dart';
import 'guest_home.dart';
import 'staff_home.dart';

/// One sign-in screen for guests (room and code) and staff (name and password).
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.api, required this.staff});

  final Api api;
  final bool staff;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _secret = TextEditingController();
  bool _busy = false;
  bool _hidden = true;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _secret.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final api = widget.api;
      final session = widget.staff
          ? await api.staffLogin(_name.text.trim(), _secret.text)
          : await api.guestLogin(_name.text.trim(), _secret.text.trim());
      if (!mounted) return;
      await Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) => session.role == Role.guest
              ? GuestHome(api: api)
              : StaffHome(api: api),
        ),
        (_) => false,
      );
    } on ApiError catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  String? _required(String? v) =>
      v == null || v.trim().isEmpty ? 'צריך למלא את השדה' : null;

  @override
  Widget build(BuildContext context) {
    final staff = widget.staff;
    return Scaffold(
      appBar: AppBar(title: Text(staff ? 'כניסת עובדים' : 'כניסת אורחים')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  staff
                      ? 'הזינו את שם המשתמש והסיסמה שלכם'
                      : 'הזינו את מספר החדר ואת הקוד שקיבלתם בצ׳ק-אין',
                  style: const TextStyle(fontSize: 18),
                ),
                const SizedBox(height: 24),
                TextFormField(
                  key: const Key('name'),
                  controller: _name,
                  validator: _required,
                  autocorrect: false,
                  textInputAction: TextInputAction.next,
                  keyboardType: staff
                      ? TextInputType.visiblePassword
                      : TextInputType.number,
                  inputFormatters: staff
                      ? null
                      : [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: staff ? 'שם משתמש' : 'מספר חדר',
                    prefixIcon: Icon(staff ? Icons.person : Icons.meeting_room),
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const Key('secret'),
                  controller: _secret,
                  validator: _required,
                  obscureText: _hidden,
                  autocorrect: false,
                  enableSuggestions: false,
                  keyboardType: staff
                      ? TextInputType.visiblePassword
                      : TextInputType.number,
                  onFieldSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    labelText: staff ? 'סיסמה' : 'קוד אימות',
                    prefixIcon: const Icon(Icons.lock),
                    suffixIcon: IconButton(
                      tooltip: _hidden ? 'הצגה' : 'הסתרה',
                      icon: Icon(
                        _hidden ? Icons.visibility : Icons.visibility_off,
                      ),
                      onPressed: () => setState(() => _hidden = !_hidden),
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontSize: 16,
                    ),
                  ),
                ],
                const SizedBox(height: 28),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: Text(_busy ? 'רק רגע...' : 'כניסה'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
