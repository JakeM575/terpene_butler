// lib/models/user_card.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class UserCard {
  final String id;            // doc id under user_cards/{uid}/cards/{id}
  final String cardId;        // links to catalog: cards/{cardId}
  final String name;          // display name (duplicated for convenience)
  final String rarity;        // 'epic' | 'rare' | 'regular'
  final int serial;           // e.g., 1
  final int? serialTotal;     // e.g., 250 (optional; may be null if not stored)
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

  /// Reads both new and legacy shapes:
  /// - prefers: cardId, serial, serialTotal
  /// - falls back to: card_id, serial_total
  factory UserCard.fromFirestore(String id, Map<String, dynamic> d) {
    int asInt(dynamic v, [int def = 0]) {
      if (v is int) return v;
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v) ?? def;
      return def;
    }

    DateTime? asDate(dynamic v) {
      if (v is Timestamp) return v.toDate();
      if (v is int) return DateTime.fromMillisecondsSinceEpoch(v);
      return null;
    }

    final cardId   = (d['cardId'] ?? d['card_id'] ?? '').toString();
    final name     = (d['name'] ?? '').toString();
    final rarity   = (d['rarity'] ?? 'regular').toString();
    final serial   = asInt(d['serial'], 0);
    final total    = d.containsKey('serialTotal') ? asInt(d['serialTotal'])
                    : d.containsKey('serial_total') ? asInt(d['serial_total'])
                    : null;
    final enabled  = (d['enabled'] == true);
    final status   = (d['drop_status'] ?? d['dropStatus'] ?? 'live').toString();
    final ownedAt  = asDate(d['ownedAt'] ?? d['claimedAt']);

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

  Map<String, Object?> toMap() => {
        'cardId': cardId,
        'name': name,
        'rarity': rarity,
        'serial': serial,
        if (serialTotal != null) 'serialTotal': serialTotal,
        'enabled': enabled,
        'drop_status': dropStatus,
        'ownedAt': ownedAt != null ? Timestamp.fromDate(ownedAt!) : null,
      };

  /// UI helper: "No. 001/250" or "No. 001" if total unknown
  String get displaySerial {
    final s = serial.toString().padLeft(3, '0');
    return serialTotal != null ? 'No. $s/$serialTotal' : 'No. $s';
  }
}
