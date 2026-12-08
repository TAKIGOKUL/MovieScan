import 'models.dart';

/// What could be read from the words printed on a ticket. Any part can be
/// missing, and the customer always confirms the seat before ordering.
class TicketText {
  TicketText.read(String raw, List<Place> places)
    : code = _code.firstMatch(raw)?[1],
      screen = _screen.firstMatch(raw)?[1]?.toUpperCase(),
      seat = _seat.firstMatch(raw)?[1]?.toUpperCase().replaceAll(RegExp(r'[\s-]'), ''),
      place = _find(raw, places);

  final String? code, screen, seat;
  final Place? place;

  static final _code = RegExp(
    r'(?:booking|ticket|order)\s*(?:id|no|number|code|ref)\b[\s.:#-]*((?=[A-Z-]*\d)[A-Z0-9-]{6,24})',
    caseSensitive: false,
  );
  static final _screen = RegExp(
    r'\b(?:screen|audi|auditorium|hall)\b[\s.:#-]*(?:(?:no|number)\b[\s.:#-]*)?([A-Z]?\d{1,2})\b',
    caseSensitive: false,
  );
  static final _seat = RegExp(
    r'\bseats?\b[\s.:#-]*(?:(?:nos?|numbers?)\b[\s.:#-]*)?([A-Z]\s*-?\s*\d{1,2})\b',
    caseSensitive: false,
  );

  static String _plain(String s) => s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');

  static Place? _find(String raw, List<Place> places) {
    final text = _plain(raw);
    final hits = [
      for (final p in places)
        if (_plain(p.name).length > 3 && text.contains(_plain(p.name))) p,
    ];
    // Two branches can share a name. The area decides, or the customer does.
    if (hits.length > 1) {
      final near = [for (final p in hits) if (p.area.isNotEmpty && text.contains(_plain(p.area))) p];
      return near.length == 1 ? near.single : null;
    }
    return hits.firstOrNull;
  }

  /// The theater's own name for this screen, when only one fits.
  static String? matchScreen(String? hint, List<Screen> screens) {
    if (screens.length == 1) return screens.single.name;
    if (hint == null) return null;
    final m = [
      for (final s in screens)
        if (RegExp('(^|[^0-9A-Z])0*${RegExp.escape(hint)}\$').hasMatch(s.name.toUpperCase())) s.name,
    ];
    return m.length == 1 ? m.single : null;
  }
}
