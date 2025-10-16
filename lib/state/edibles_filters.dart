import 'package:flutter/foundation.dart';
import '../data/edibles_repository.dart';

/// App-level state for filtering the Edibles grid.
/// - Keeps Firestore limits in mind (≤10 items for array-contains-any/whereIn)
class EdiblesFilters extends ChangeNotifier {
  final Set<String> _flavorsLc = <String>{};
  final Set<String> _forms = <String>{};
  EdibleSort _sort = EdibleSort.latest;

  /// Read-only views
  List<String> get flavorsLc => List.unmodifiable(_flavorsLc);
  List<String> get forms     => List.unmodifiable(_forms);
  EdibleSort get sort        => _sort;

  bool get isDefault =>
      _flavorsLc.isEmpty && _forms.isEmpty && _sort == EdibleSort.latest;

  // ── Mutators ────────────────────────────────────────────────────────────────
  void toggleFlavor(String flavor) {
    final lc = flavor.trim().toLowerCase();
    if (lc.isEmpty) return;
    if (_flavorsLc.contains(lc)) {
      _flavorsLc.remove(lc);
    } else {
      if (_flavorsLc.length >= 10) return; // Firestore array-contains-any limit
      _flavorsLc.add(lc);
    }
    notifyListeners();
  }

  void toggleForm(String form) {
    final v = form.trim().toLowerCase();
    if (v.isEmpty) return;
    if (_forms.contains(v)) {
      _forms.remove(v);
    } else {
      if (_forms.length >= 10) return; // Firestore whereIn limit
      _forms.add(v);
    }
    notifyListeners();
  }

  void setSort(EdibleSort s) {
    if (_sort == s) return;
    _sort = s;
    notifyListeners();
  }

  void clear() {
    _flavorsLc.clear();
    _forms.clear();
    _sort = EdibleSort.latest;
    notifyListeners();
  }
}
