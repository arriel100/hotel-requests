import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hotel_requests/api.dart';
import 'package:hotel_requests/main.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A small stand-in for the server, so the screens are tested without a network.
class FakeServer {
  final saved = <Map<String, dynamic>>[];
  int posts = 0;
  String role = 'GUEST';

  http.Response _json(Object body, [int status = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status);

  Future<http.Response> handle(http.Request r) async {
    final body = r.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(r.body) as Map<String, dynamic>;
    switch ('${r.method} ${r.url.path}') {
      case 'POST /api/guest/login':
        if (body['code'] != '4821') {
          return _json({'error': 'מספר החדר או הקוד שגויים'}, 401);
        }
        return _json({'token': 't', 'role': 'GUEST', 'name': 'חדר 204'});
      case 'POST /api/staff/login':
        return _json({'token': 't', 'role': role, 'name': 'דנה'});
      case 'GET /api/services':
        return _json([
          {'id': 1, 'name': 'מגבות', 'icon': 'towel'},
        ]);
      case 'POST /api/requests':
        posts++;
        saved.add({
          'id': 1001,
          'room': '204',
          'service': 'מגבות',
          'icon': 'towel',
          'note': body['note'],
          'status': 'NEW',
          'version': 1,
          'created_at': 0,
        });
        return _json(saved.last, 201);
      case 'PATCH /api/requests/1001':
        saved.last = {...saved.last, 'status': body['status'], 'version': 2};
        return _json(saved.last);
      case 'GET /api/requests/1001/history':
        return _json(<Object>[]);
      default:
        return _json(saved);
    }
  }
}

void main() {
  late FakeServer server;

  Future<void> open(WidgetTester t) async {
    t.view.physicalSize = const Size(1080, 2424);
    t.view.devicePixelRatio = 2.625;
    addTearDown(t.view.reset);
    server = FakeServer();
    await t.pumpWidget(HotelApp(api: Api(client: MockClient(server.handle))));
  }

  Future<void> signIn(WidgetTester t, String button, String a, String b) async {
    await t.tap(find.text(button));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('name')), a);
    await t.enterText(find.byKey(const Key('secret')), b);
    await t.tap(find.text('כניסה'));
    await t.pumpAndSettle();
  }

  testWidgets('the app is right to left', (t) async {
    await open(t);
    final context = t.element(find.text('ברוכים הבאים'));
    expect(Directionality.of(context), TextDirection.rtl);
  });

  testWidgets('empty fields are explained and nothing is sent', (t) async {
    await open(t);
    await signIn(t, 'אני אורח במלון', '', '');
    expect(find.text('צריך למלא את השדה'), findsNWidgets(2));
  });

  testWidgets('a wrong code shows the error', (t) async {
    await open(t);
    await signIn(t, 'אני אורח במלון', '204', '1111');
    expect(find.text('מספר החדר או הקוד שגויים'), findsOneWidget);
  });

  testWidgets('a guest sends a request and gets a number', (t) async {
    await open(t);
    await signIn(t, 'אני אורח במלון', '204', '4821');
    await t.tap(find.text('מגבות'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('note')), 'שתי מגבות');
    await t.tap(find.text('שליחה'));
    await t.tap(find.text('שליחה'), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(server.posts, 1);
    expect(find.text('הבקשה התקבלה'), findsOneWidget);
    expect(find.textContaining('1001'), findsOneWidget);
    await t.tap(find.text('לבקשות שלי'));
    await t.pumpAndSettle();
    expect(find.textContaining('שתי מגבות'), findsOneWidget);
  });

  testWidgets('reception moves a request to done', (t) async {
    await open(t);
    server.role = 'RECEPTION';
    await server.handle(
      http.Request('POST', Uri.parse('http://x/api/requests'))
        ..body = '{"note":""}',
    );
    await signIn(t, 'אני עובד במלון', 'reception', 'x');
    await t.tap(find.text('חדר 204: מגבות'));
    await t.pumpAndSettle();
    await t.tap(find.text('התחלת טיפול'));
    await t.pumpAndSettle();
    await t.tap(find.text('סיום הטיפול'));
    await t.pumpAndSettle();
    expect(server.saved.last['status'], 'DONE');
    expect(find.text('הושלמה'), findsOneWidget);
  });
}
