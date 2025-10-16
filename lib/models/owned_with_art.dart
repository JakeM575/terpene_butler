import 'collector_card.dart';
import 'user_card.dart';

/// Combines a UserCard (ownership info) with its matching CollectorCard (art & metadata).
class OwnedWithArt {
  final UserCard owned;
  final CollectorCard catalog;

  const OwnedWithArt({
    required this.owned,
    required this.catalog,
  });

  /// Display-friendly name. Falls back to catalog name if user copy is missing.
  String get displayName => owned.name.isNotEmpty ? owned.name : catalog.name;

  /// e.g., "No. 003/250" or "No. 003"
  String get displaySerial {
    final s = owned.serial.toString().padLeft(3, '0');
    if (owned.serialTotal != null) {
      return 'No. $s/${owned.serialTotal}';
    }
    if (catalog.totalSupply > 0) {
      return 'No. $s/${catalog.totalSupply}';
    }
    return 'No. $s';
  }

  /// Rarity: use owned if available, else fall back to catalog.
  String get rarity => owned.rarity.isNotEmpty ? owned.rarity : catalog.rarity;

  /// For thumbnails.
  String get frontPath => catalog.frontPath;
  String get backPath => catalog.backPath;
  int get version => catalog.version;

  /// Whether this card is enabled/live (from catalog).
  bool get isLive => catalog.enabled && catalog.dropStatus == 'live';
}
