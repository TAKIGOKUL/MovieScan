import 'dart:math';

import 'models.dart';
import 'theater.dart';

/// Every theater on the platform, plus the platform owner's actions. Calls that
/// name a theater go to it. Each theater keeps its own staff, orders and
/// customers, so one can never see another's.
class Hub {
  Hub({DateTime Function()? clock}) : _now = clock ?? DateTime.now;

  Hub.from(Json j, {DateTime Function()? clock}) : _now = clock ?? DateTime.now {
    if (j['theaters'] == null) {
      // A file saved before the platform had more than one theater.
      _add(Theater.from(j, clock: _now));
      ownerPin = _pin();
      return;
    }
    ownerPin = j['ownerPin'] as String;
    _owners = {...(j['owners'] as List).cast<String>()};
    for (final t in j['theaters'] as List) {
      _add(Theater.from(t as Json, clock: _now));
    }
  }

  /// Made-up theaters for trying the app on one phone.
  factory Hub.demo({DateTime Function()? clock}) {
    final h = Hub(clock: clock)..ownerPin = demoOwnerPin;
    for (final (id, name, area, lat, lng, accent) in const [
      ('demo1', 'Interval Cinema', 'Kochi', 9.9816, 76.2999, 0),
      ('demo2', 'Moonlight Talkies', 'Thrissur', 10.5276, 76.2144, 3),
      ('demo3', 'Palm Grove Screens', 'Thiruvananthapuram', 8.5241, 76.9366, 2),
    ]) {
      final t = Theater(id: id, clock: h._now)
        ..name = name
        ..area = area
        ..lat = lat
        ..lng = lng
        ..accent = accent;
      h._add(t);
      final s = t.call('login', {'pin': t.pins['manager']})['session'] as String;
      t
        ..call('importTickets', {'text': 'SHOW10${id.substring(4)}, Screen 1, F5 F6'}, s)
        ..call('logout', {}, s);
    }
    return h;
  }

  static const demoOwnerPin = '777777';

  final DateTime Function() _now;
  void Function()? onChange;
  String ownerPin = _pin();
  Set<String> _owners = {};
  final Map<String, Theater> theaters = {};
  int _badPins = 0;
  DateTime? _lockedUntil;

  void _add(Theater t) {
    theaters[t.id] = t;
    t.onChange = () => onChange?.call();
  }

  Json toJson() => {
    'ownerPin': ownerPin,
    'owners': [..._owners],
    'theaters': [for (final t in theaters.values) t.toJson()],
  };

  Json call(String op, Json a, {String? theater, String? session}) {
    if (theater != null) {
      final t = theaters[theater];
      if (t == null) throw ApiError('That theater has left the app.');
      return t.call(op, a, session);
    }
    try {
      return _dispatch(op, a, session);
    } on TypeError {
      throw ApiError('That request is missing something.');
    }
  }

  Json _dispatch(String op, Json a, String? session) {
    final owner = _owners.contains(session);
    switch (op) {
      case 'theaters':
        return {
          'theaters': [
            for (final t in theaters.values)
              if (t.listed || owner) t.place,
          ],
        };
      case 'findSeat': // Seat stickers. Codes are unique across theaters.
        final token = a['t'] as String;
        for (final t in theaters.values) {
          if (t.hasToken(token)) return t.call('seat', {'t': token});
        }
        throw ApiError('This seat code isn’t in use any more. Type your seat instead.');
      case 'ticket':
        return _ticket(a['code'] as String);
      case 'orders':
        final ids = (a['ids'] as List).cast<String>().take(50).toList();
        return {
          'orders': [
            for (final t in theaters.values) ...t.call('orders', {'ids': ids})['orders'] as List,
          ],
        };
      case 'ownerLogin':
        return _login(a['pin'] as String);
    }
    if (!owner) throw ApiError('Sign in as the platform owner.', signedOut: true);
    switch (op) {
      case 'ownerLogout':
        _owners.remove(session);
        onChange?.call();
        return {'ok': true};
      case 'saveTheater':
        return _save(a);
      case 'newPins':
        final t = theaters[a['id']] ?? (throw ApiError('That theater has left the app.'));
        t.resetPins(_pins());
        return {'pins': t.pins};
    }
    throw ApiError('This app and the server don’t match. Update both.');
  }

  Json _ticket(String code) {
    ApiError? late;
    final seats = <Json>[];
    for (final t in theaters.values.where((t) => t.listed)) {
      try {
        seats.addAll(t.ticketSeats(code) ?? const []);
      } on ApiError catch (e) {
        late = e;
      }
    }
    if (seats.isEmpty) {
      throw late ?? ApiError('We can’t find that ticket. Choose your theater and type your seat instead.');
    }
    return {'seats': seats};
  }

  Json _login(String pin) {
    final now = _now();
    if (_lockedUntil != null && now.isBefore(_lockedUntil!)) {
      throw ApiError('Too many wrong PINs. Wait a minute, then try again.');
    }
    if (pin != ownerPin) {
      if (++_badPins >= 5) {
        _badPins = 0;
        _lockedUntil = now.add(const Duration(minutes: 1));
      }
      throw ApiError('That PIN isn’t right. Check it and try again.');
    }
    _badPins = 0;
    final s = Theater.randomKey(24);
    _owners.add(s);
    onChange?.call();
    return {'session': s, 'role': 'owner'};
  }

  Json _save(Json a) {
    final name = (a['name'] as String).trim(), area = (a['area'] as String).trim();
    final lat = (a['lat'] as num?)?.toDouble(), lng = (a['lng'] as num?)?.toDouble();
    if (name.isEmpty || area.isEmpty) throw ApiError('Enter the theater’s name and area.');
    if ((lat == null) != (lng == null) || (lat ?? 0).abs() > 90 || (lng ?? 0).abs() > 180) {
      throw ApiError('That location isn’t valid.');
    }
    final isNew = a['id'] == null;
    final t = isNew
        ? Theater(id: Theater.randomKey(8), clock: _now)
        : theaters[a['id']] ?? (throw ApiError('That theater has left the app.'));
    if (isNew) {
      t
        ..pins = _pins()
        ..ad = '';
    }
    t
      ..name = name
      ..area = area
      ..lat = lat
      ..lng = lng
      ..listed = a['listed'] as bool;
    if (isNew) _add(t);
    onChange?.call();
    return {'id': t.id, if (isNew) 'pins': t.pins};
  }

  static String _pin() => '${100000 + Random.secure().nextInt(900000)}';

  static Map<String, String> _pins() {
    final p = <String>{};
    while (p.length < 3) {
      p.add(_pin());
    }
    return Map.fromIterables(Theater.demoPins.keys, p);
  }
}
