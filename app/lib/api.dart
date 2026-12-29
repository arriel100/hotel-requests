import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

/// An error with a Hebrew message that can be shown as it is.
class ApiError implements Exception {
  const ApiError(this.status, this.message);

  final int status;
  final String message;

  @override
  String toString() => message;
}

/// Talks to the Java server. 10.0.2.2 is how the emulator reaches this computer.
class Api {
  Api({http.Client? client, this.base = 'http://10.0.2.2:8080'})
    : _http = client ?? http.Client();

  final http.Client _http;
  final String base;
  Session? session;

  Future<dynamic> _call(String method, String path, [Object? body]) async {
    final request = http.Request(method, Uri.parse('$base$path'));
    final token = session?.token;
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.bodyBytes = utf8.encode(jsonEncode(body));
    }
    final http.Response response;
    try {
      response = await _send(request).timeout(const Duration(seconds: 10));
    } on Exception {
      throw const ApiError(0, 'אין חיבור לשרת. בדקו שהוא פועל ונסו שוב');
    }
    final dynamic json;
    try {
      json = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw ApiError(response.statusCode, 'השרת החזיר תשובה לא ברורה');
    }
    if (response.statusCode >= 400) {
      throw ApiError(response.statusCode, json['error'] as String);
    }
    return json;
  }

  Future<http.Response> _send(http.Request request) async =>
      http.Response.fromStream(await _http.send(request));

  Future<Session> _login(String path, Map<String, String> body) async {
    final j = await _call('POST', path, body);
    final role = Role.values.byName((j['role'] as String).toLowerCase());
    return session = Session(j['token'] as String, role, j['name'] as String);
  }

  Future<Session> guestLogin(String room, String code) =>
      _login('/api/guest/login', {'room': room, 'code': code});

  Future<Session> staffLogin(String username, String password) =>
      _login('/api/staff/login', {'username': username, 'password': password});

  Future<void> logout() async {
    try {
      await _call('POST', '/api/logout');
    } on ApiError {
      // The user leaves in any case, and the server ends old sessions by itself.
    }
    session = null;
  }

  Future<List<Service>> services() async => [
    for (final j in await _call('GET', '/api/services') as List)
      Service.fromJson(j as Map<String, dynamic>),
  ];

  Future<HotelRequest> send(int serviceId, String note, String clientKey) async {
    final j = await _call('POST', '/api/requests', {
      'service_id': serviceId,
      'note': note,
      'client_key': clientKey,
    });
    return HotelRequest.fromJson(j as Map<String, dynamic>);
  }

  Future<List<HotelRequest>> _requests(String path) async => [
    for (final j in await _call('GET', path) as List)
      HotelRequest.fromJson(j as Map<String, dynamic>),
  ];

  Future<List<HotelRequest>> myRequests() => _requests('/api/requests/mine');

  /// [status] is a status code, or OPEN for everything that still needs work.
  Future<List<HotelRequest>> staffRequests({String? status, int? serviceId}) =>
      _requests(
        Uri(
          path: '/api/requests',
          queryParameters: {
            if (status != null) 'status': status,
            if (serviceId != null) 'service': '$serviceId',
          },
        ).toString(),
      );

  Future<HotelRequest> changeStatus(HotelRequest r, Status next) async {
    final j = await _call('PATCH', '/api/requests/${r.id}', {
      'status': next.code,
      'version': r.version,
    });
    return HotelRequest.fromJson(j as Map<String, dynamic>);
  }

  Future<List<HistoryEntry>> history(int id) async => [
    for (final j in await _call('GET', '/api/requests/$id/history') as List)
      HistoryEntry.fromJson(j as Map<String, dynamic>),
  ];

  Future<Map<String, dynamic>> report() async =>
      await _call('GET', '/api/report') as Map<String, dynamic>;
}
