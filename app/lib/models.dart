import 'package:flutter/material.dart';

enum Status {
  newRequest('NEW', 'התקבלה', Color(0xFFFFC95C), Icons.inbox),
  inProgress('IN_PROGRESS', 'בטיפול', Color(0xFFF7A072), Icons.directions_run),
  done('DONE', 'הושלמה', Color(0xFFA9DCC3), Icons.check_circle),
  cancelled('CANCELLED', 'בוטלה', Color(0xFFD5DCDD), Icons.cancel);

  const Status(this.code, this.label, this.color, this.icon);

  final String code;
  final String label;
  final Color color;
  final IconData icon;

  bool get isOpen => this == newRequest || this == inProgress;

  static Status of(Object? code) => values.firstWhere((s) => s.code == code);
}

class Service {
  const Service(this.id, this.name, this.icon);

  Service.fromJson(Map<String, dynamic> j)
    : this(j['id'] as int, j['name'] as String, j['icon'] as String);

  final int id;
  final String name;
  final String icon;
}

IconData serviceIcon(String name) => switch (name) {
  'towel' => Icons.dry_cleaning,
  'soap' => Icons.soap,
  'clean' => Icons.cleaning_services,
  'bed' => Icons.bed,
  'repair' => Icons.build,
  _ => Icons.room_service,
};

class HotelRequest {
  HotelRequest.fromJson(Map<String, dynamic> j)
    : id = j['id'] as int,
      room = j['room'] as String,
      service = j['service'] as String,
      icon = j['icon'] as String,
      note = j['note'] as String,
      status = Status.of(j['status']),
      version = j['version'] as int,
      createdAt = DateTime.fromMillisecondsSinceEpoch(j['created_at'] as int);

  final int id;
  final String room;
  final String service;
  final String icon;
  final String note;
  final Status status;
  final int version;
  final DateTime createdAt;
}

class HistoryEntry {
  HistoryEntry.fromJson(Map<String, dynamic> j)
    : status = Status.of(j['status']),
      changedBy = j['changed_by'] as String,
      changedAt = DateTime.fromMillisecondsSinceEpoch(j['changed_at'] as int);

  final Status status;
  final String changedBy;
  final DateTime changedAt;
}

enum Role { guest, reception, housekeeping, manager }

class Session {
  const Session(this.token, this.role, this.name);

  final String token;
  final Role role;
  final String name;
}

/// 28.12 בשעה 20:05
String formatTime(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${t.day}.${t.month} בשעה ${two(t.hour)}:${two(t.minute)}';
}
