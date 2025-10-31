// lib/models/user_card.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class UserCard {
  final String id;            // doc id under user_cards/{uid}/cards/{id}
  final String cardId;        // links to catalog: cards/{cardId}
  final String name;          // display name (duplicated for convenience)
  final String rarity;        // 'epic' | 'rare' | 'regular'
  final int serial;           // e.g., 1
  final int? serialTotal;     // e.g., 250 (optional)
  final bool enabled;         // snapshot of catalog flag at claim time (optional)
  final String dropStatus;    // snapshot at claim time (optional)
  final DateTime? ownedAt;    // when user claimed it (optional)

  const UserCard({
    required this.id,
    required this.cardId,
    required this.name,
    required this.rarity,
    required this.serial,
    this.serialTotal,
    this.enabled = true,
    this.dropStatus = 'live',
    this.ownedAt,
  });

  // ────────────────────────────────────────────────────────────────
  // Helpers

  static int _asInt(dynamic v, [int def = 0]) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? def;
    return def;
  }

  static bool _asBool(dynamic v, [bool def = false]) {
    if (v is bool) return v;
    if (v is String) {
      final s = v.toLowerCase().trim();
      if (s == 'true' || s == '1' || s == 'yes') return true;
      if (s == 'false' || s == '0' || s == 'no') return false;
    }
    return def;
  }

  static DateTime? _asDate(dynamic v) {
    if (v is Timestamp) return v.toDate();
    if (v is int) return DateTime.fromMillisecondsSinceEpoch(v);
    if (v is String) {
      // ISO strings from exports
      final dt = DateTime.tryParse(v);
      if (dt != null) return dt.toLocal();
    }
    return null;
  }

  // ────────────────────────────────────────────────────────────────
  // Factories

  /// Reads both new and legacy shapes:
  /// - prefers: cardId, serial, serialTotal
  /// - falls back to: card_id, serial_total
  factory UserCard.fromFirestore(String id, Map<String, dynamic> d) {
    final cardId = (d['cardId'] ?? d['card_id'] ?? '').toString();
    final name   = (d['name'] ?? '').toString();
    final rarity = (d['rarity'] ?? 'regular').toString();
    final serial = _asInt(d['serial'], 0);

    final total = d.containsKey('serialTotal')
        ? _asInt(d['serialTotal'])
        : (d.containsKey('serial_total') ? _asInt(d['serial_total']) : null);

    // Default enabled to true if missing.
    final enabled = d.containsKey('enabled') ? _asBool(d['enabled']) : true;

    final status  = (d['drop_status'] ?? d['dropStatus'] ?? 'live').toString();

    // Accept either ownedAt or claimedAt
    final ownedAt = _asDate(d['ownedAt'] ?? d['claimedAt']);

    return UserCard(
      id: id,
      cardId: cardId,
      name: name.isNotEmpty ? name : cardId,
      rarity: rarity,
      serial: serial,
      serialTotal: total,
      enabled: enabled,
      dropStatus: status,
      ownedAt: ownedAt,
    );
  }

  factory UserCard.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> snap) {
    return UserCard.fromFirestore(snap.id, snap.data() ?? const {});
  }

  Map<String, Object?> toMap() {
    final map = <String, Object?>{
      'cardId': cardId,
      'name': name,
      'rarity': rarity,
      'serial': serial,
      if (serialTotal != null) 'serialTotal': serialTotal,
      'enabled': enabled,
      'drop_status': dropStatus,
      if (ownedAt != null) 'ownedAt': Timestamp.fromDate(ownedAt!),
    };
    // No nulls written.
    return map;
  }

  /// UI helper: "No. 001/250" or "No. 001" if total unknown
  String get displaySerial {
    final s = serial.toString().padLeft(3, '0');
    return serialTotal != null ? 'No. $s/$serialTotal' : 'No. $s';
  }

  // ────────────────────────────────────────────────────────────────
  // Ergonomics

  UserCard copyWith({
    String? id,
    String? cardId,
    String? name,
    String? rarity,
    int? serial,
    int? serialTotal,
    bool? enabled,
    String? dropStatus,
    DateTime? ownedAt,
  }) {
    return UserCard(
      id: id ?? this.id,
      cardId: cardId ?? this.cardId,
      name: name ?? this.name,
      rarity: rarity ?? this.rarity,
      serial: serial ?? this.serial,
      serialTotal: serialTotal ?? this.serialTotal,
      enabled: enabled ?? this.enabled,
      dropStatus: dropStatus ?? this.dropStatus,
      ownedAt: ownedAt ?? this.ownedAt,
    );
  }

  @override
  String toString() =>
      'UserCard(id=$id, cardId=$cardId, serial=$serial, total=$serialTotal, rarity=$rarity, enabled=$enabled, drop=$dropStatus)';

  @override
  bool operator ==(Object other) =>
      other is UserCard &&
      other.id == id &&
      other.cardId == cardId &&
      other.serial == serial &&
      other.serialTotal == serialTotal &&
      other.rarity == rarity &&
      other.enabled == enabled &&
      other.dropStatus == dropStatus &&
      other.ownedAt == ownedAt;

  @override
  int get hashCode => Object.hash(
        id, cardId, serial, serialTotal, rarity, enabled, dropStatus, ownedAt,
      );
}
