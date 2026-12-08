import 'dart:math';

import 'models.dart';

/// One theater's data and rules. The same class runs inside the app (demo on
/// one device) and behind bin/server.dart (many phones), so prices, offers and
/// permissions are always decided here and never by the customer's screen.
class Theater {
  Theater({this.id = 'demo', DateTime Function()? clock, this.onChange})
    : _now = clock ?? DateTime.now {
    _syncTokens();
  }

  Theater.from(Json j, {DateTime Function()? clock, this.onChange})
    : id = j['id'] as String? ?? 'first',
      _now = clock ?? DateTime.now {
    area = j['area'] as String? ?? '';
    lat = (j['lat'] as num?)?.toDouble();
    lng = (j['lng'] as num?)?.toDouble();
    listed = j['listed'] as bool? ?? true;
    _tickets = {
      for (final e in (j['tickets'] as Map? ?? const {}).entries)
        e.key as String: Map<String, dynamic>.from(e.value as Map),
    };
    name = j['name'] as String;
    accent = j['accent'] as int;
    paused = j['paused'] as bool;
    ad = j['ad'] as String;
    screens = [for (final s in j['screens'] as List) Screen.from(s as Json)];
    items = [for (final i in j['items'] as List) MenuItem.from(i as Json)];
    tiers = [for (final t in j['tiers'] as List) Tier.from(t as Json)];
    birthday = BirthdayOffer.from(j['birthday'] as Json);
    pins = Map<String, String>.from(j['pins'] as Map);
    _tokens = Map<String, String>.from(j['tokens'] as Map);
    _sessions = Map<String, String>.from(j['sessions'] as Map);
    _customers = {
      for (final e in (j['customers'] as Map).entries)
        e.key as String: Map<String, dynamic>.from(e.value as Map),
    };
    orders = [for (final o in j['orders'] as List) Order.from(o as Json)];
    _syncTokens();
  }

  static const demoPins = {'kitchen': '1111', 'runner': '2222', 'manager': '9999'};

  final String id;
  final DateTime Function() _now;
  void Function()? onChange;

  String name = 'Interval Cinema';
  String area = '';
  double? lat, lng;

  /// Set by the platform owner. Unlisted theaters can't be found or ordered from.
  bool listed = true;
  int accent = 0;
  bool paused = false;
  String ad = 'Next week: first day, first show bookings open at the counter.';
  List<Screen> screens = const [Screen('Screen 1', 10, 14), Screen('Screen 2', 8, 12)];
  List<MenuItem> items = [..._sampleMenu];
  List<Tier> tiers = const [Tier(400, 10), Tier(700, 15)];
  BirthdayOffer birthday = const BirthdayOffer(100, 300);
  Map<String, String> pins = {...demoPins};
  List<Order> orders = [];

  Map<String, String> _tokens = {}; // "Screen 1|F12" -> token
  Map<String, String> _seatOf = {}; // token -> "Screen 1|F12"
  Map<String, String> _sessions = {}; // session -> role
  Map<String, Json> _customers = {}; // private key -> {phone, day, month, used}
  Map<String, Json> _tickets = {}; // code -> {screen, seats, show}
  int _badPins = 0;
  DateTime? _lockedUntil;

  Json get place => {
    'id': id, 'name': name, 'area': area, 'lat': lat, 'lng': lng, 'listed': listed,
  };

  Json toJson() => {
    ...place,
    'tickets': _tickets,
    'name': name,
    'accent': accent,
    'paused': paused,
    'ad': ad,
    'screens': [for (final s in screens) s.toJson()],
    'items': [for (final i in items) i.toJson()],
    'tiers': [for (final t in tiers) t.toJson()],
    'birthday': birthday.toJson(),
    'pins': pins,
    'tokens': _tokens,
    'sessions': _sessions,
    'customers': _customers,
    'orders': [for (final o in orders) o.toJson(private: true)],
  };

  /// The only way in. Returns JSON or throws [ApiError].
  Json call(String op, Json a, [String? session]) {
    try {
      return _dispatch(op, a, session);
    } on TypeError {
      throw ApiError('That request is missing something.');
    } on FormatException {
      throw ApiError('That request is missing something.');
    }
  }

  Json _dispatch(String op, Json a, String? session) {
    final role = _sessions[session];
    void need(List<String> roles) {
      if (role == null) {
        throw ApiError('Sign in with your staff PIN.', signedOut: true);
      }
      if (role != 'manager' && !roles.contains(role)) {
        throw ApiError('Your PIN can’t do this. Ask the manager.');
      }
    }

    switch (op) {
      case 'info':
        return _info();
      case 'seat':
        return _seat(a);
      case 'quote':
        return _quote(a['lines'] as List, a['customer'] as String?).toJson();
      case 'place':
        return _place(a);
      case 'pay':
        return _pay(a['id'] as String);
      case 'orders':
        final ids = (a['ids'] as List).cast<String>().take(50).toSet();
        return {
          'orders': [
            for (final o in orders)
              if (ids.contains(o.id)) o.toJson(),
          ],
        };
      case 'profile':
        return _profile(a);
      case 'login':
        return _login(a['pin'] as String);
      case 'logout':
        _sessions.remove(session);
        return _saved();
      case 'queue':
        need(['kitchen', 'runner']);
        return {
          'orders': [
            for (final o in orders)
              if (o.active) o.toJson(),
          ],
        };
      case 'advance':
        need(['kitchen', 'runner']);
        return _advance(
          a['id'] as String,
          Status.values.asNameMap()[a['to']] ??
              (throw ApiError('Unknown step.')),
          role!,
        );
      case 'cancel':
        need(['kitchen']);
        return _cancel(_order(a['id'] as String));
      case 'available':
        need(['kitchen']);
        final i = items.indexWhere((m) => m.id == a['id']);
        if (i < 0) throw ApiError('That item is no longer on the menu.');
        items[i] = items[i].withAvailable(a['available'] as bool);
        return _saved();
    }

    need(const []); // Manager only from here on.
    switch (op) {
      case 'saveItem':
        return _saveItem(a);
      case 'deleteItem':
        items.removeWhere((m) => m.id == a['id']);
        return _saved();
      case 'settings':
        return _settings(a);
      case 'tokens':
        final s = _screen(a['screen'] as String);
        return {
          'seats': [
            for (final seat in s.seats)
              {'seat': seat, 't': _tokens['${s.name}|$seat']},
          ],
        };
      case 'refunded':
        _order(a['id'] as String).refunded = true;
        return _saved();
      case 'removeCustomer':
        final phone = _cleanPhone(a['phone'] as String);
        final before = _customers.length;
        _customers.removeWhere((_, c) => c['phone'] == phone);
        if (_customers.length == before) {
          throw ApiError('No birthday is saved for that number.');
        }
        return _saved();
      case 'importTickets':
        return _importTickets(a['text'] as String);
      case 'ticketCount':
        return {'count': _tickets.length};
      case 'report':
        return _report(a['days'] as int);
    }
    throw ApiError('This app and the theater server don’t match. Update both.');
  }

  Json _saved() {
    onChange?.call();
    return {'ok': true};
  }

  // Customer side

  Json _info() => {
    'id': id,
    'name': name,
    'accent': accent,
    'paused': paused,
    'ad': ad,
    // There is no payment gateway yet. See README, "Before real money".
    'testPayments': true,
    'defaultPins': pins.values.any(demoPins.values.contains),
    'screens': [for (final s in screens) s.toJson()],
    'items': [for (final i in items) i.toJson()],
    'tiers': [for (final t in tiers) t.toJson()],
    'birthday': birthday.toJson(),
  };

  Json _seat(Json a) {
    var key = _seatOf[a['t']];
    if (key == null && a['t'] != null) {
      throw ApiError('This code isn’t from this theater. Type your seat instead.');
    }
    if (key == null) {
      final s = _screen(a['screen'] as String);
      final seat = s.normalize(a['seat'] as String);
      if (seat == null) {
        throw ApiError(
          '${s.name} has rows A to ${Screen.rowName(s.rows - 1)} and seats 1 to ${s.perRow}. '
          'Type it like F12.',
        );
      }
      key = '${s.name}|$seat';
    }
    return _seatJson(key);
  }

  Json _seatJson(String key) {
    final parts = key.split('|');
    return {'theater': id, 't': _tokens[key], 'screen': parts[0], 'seat': parts[1]};
  }

  bool hasToken(String token) => _seatOf.containsKey(token);

  static String cleanCode(String s) => s.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  /// Seats on a ticket, or null when this theater doesn't know the code.
  List<Json>? ticketSeats(String code) {
    final t = _tickets[cleanCode(code)];
    if (t == null) return null;
    final show = t['show'] as int?;
    if (show != null) {
      final wait = DateTime.fromMillisecondsSinceEpoch(show).difference(_now());
      if (wait > const Duration(hours: 3)) {
        throw ApiError('Ordering opens 3 hours before your show.');
      }
      if (wait < const Duration(hours: -5)) throw ApiError('That ticket’s show has ended.');
    }
    return [
      for (final s in t['seats'] as List)
        if (_tokens['${t['screen']}|$s'] case final String token when hasToken(token))
          _seatJson('${t['screen']}|$s'),
    ];
  }

  /// One ticket a line: code, screen, seats, show time (optional).
  Json _importTickets(String text) {
    final add = <String, Json>{};
    final lines = text.split('\n');
    for (final (i, line) in lines.indexed) {
      if (line.trim().isEmpty) continue;
      Never bad(String why) => throw ApiError('Line ${i + 1}: $why Nothing was added.');
      final p = [for (final x in line.split(',')) x.trim()];
      if (p.length < 3) bad('use code, screen, seats, time.');
      final code = cleanCode(p[0]);
      if (code.length < 6) bad('the code needs at least 6 letters or numbers.');
      final screen = screens.where((s) => s.name.toLowerCase() == p[1].toLowerCase()).firstOrNull;
      if (screen == null) bad('there is no screen called ${p[1]}.');
      final seats = [
        for (final s in p[2].split(RegExp(r'\s+'))) screen.normalize(s) ?? bad('${screen.name} has no seat $s.'),
      ];
      final show = p.length > 3 && p[3].isNotEmpty ? DateTime.tryParse(p[3]) : null;
      if (p.length > 3 && p[3].isNotEmpty && show == null) bad('write the time like 2026-12-03 18:30.');
      add[code] = {'screen': screen.name, 'seats': seats, 'show': show?.millisecondsSinceEpoch};
    }
    if (add.isEmpty) throw ApiError('Paste at least one ticket.');
    final old = _now().subtract(const Duration(days: 1)).millisecondsSinceEpoch;
    _tickets
      ..removeWhere((_, t) => ((t['show'] as int?) ?? old) < old)
      ..addAll(add);
    _saved();
    return {'added': add.length};
  }

  Quote _quote(List raw, String? customer) {
    if (raw.isEmpty) throw ApiError('Your order is empty. Add something first.');
    if (raw.length > 40) throw ApiError('That’s too many items for one order.');
    final lines = <OrderLine>[];
    for (final r in raw) {
      final i = items.indexWhere((m) => m.id == r['id']);
      if (i < 0) throw ApiError('An item in your order is no longer on the menu.');
      final m = items[i];
      if (!m.available) {
        throw ApiError('${m.name} just sold out. Remove it to continue.');
      }
      final size = r['size'] as int, qty = r['qty'] as int;
      if (size < 0 || size >= m.sizes.length) {
        throw ApiError('${m.name} has changed. Remove it and add it again.');
      }
      if (qty < 1 || qty > 20) throw ApiError('Order between 1 and 20 of each item.');
      lines.add(OrderLine(m.id, m.name, m.sizes[size].name, qty, m.sizes[size].price));
    }
    final subtotal = lines.fold(0, (n, l) => n + l.qty * l.price);

    // Offers don't stack. The customer gets whichever saves the most.
    var discount = 0;
    var offer = '';
    Tier? next;
    for (final t in tiers) {
      if (subtotal >= t.spend) {
        final d = subtotal * t.percent ~/ 100;
        if (d > discount) {
          discount = d;
          offer = '${t.percent}% off over ₹${t.spend}';
        }
      } else if (next == null || t.spend < next.spend) {
        next = t;
      }
    }
    if (_birthdayOpen(customer) && subtotal >= birthday.minSpend) {
      final d = min(birthday.amount, subtotal);
      if (d > discount) {
        discount = d;
        offer = _birthdayLabel;
      }
    }
    var hint = '';
    if (next != null && next.spend * next.percent ~/ 100 > discount) {
      hint = 'Add ₹${next.spend - subtotal} more for ${next.percent}% off';
    }
    return Quote(lines, subtotal, discount, offer, hint);
  }

  static const _birthdayLabel = 'Birthday treat';

  /// Open from three days before to three days after, once a year.
  bool _birthdayOpen(String? key) {
    final c = _customers[key];
    if (c == null || birthday.amount == 0) return false;
    final now = _now(), today = DateTime.utc(now.year, now.month, now.day);
    final used = c['used'] as int?;
    if (used != null &&
        now.millisecondsSinceEpoch - used < const Duration(days: 300).inMilliseconds) {
      return false;
    }
    return [-1, 0, 1].any((y) {
      final b = DateTime.utc(now.year + y, c['month'] as int, c['day'] as int);
      return b.difference(today).inDays.abs() <= 3;
    });
  }

  void _checkOpen() {
    if (!listed) throw ApiError('$name isn’t taking orders in this app right now.');
    if (paused) {
      throw ApiError('The kitchen has paused orders. Try again in a few minutes.');
    }
  }

  Json _place(Json a) {
    _checkOpen();
    final key = _seatOf[a['t']];
    if (key == null) throw ApiError('Scan your seat code again.');
    final customer = a['customer'] as String?;
    final q = _quote(a['lines'] as List, customer);
    final now = _now().millisecondsSinceEpoch;
    const hour = 3600000;
    orders.removeWhere(
      (o) =>
          (o.status == Status.unpaid && now - o.created > hour) ||
          now - o.created > 90 * 24 * hour,
    );
    final order = Order(
      id: randomKey(20),
      theater: id,
      number: (orders.isEmpty ? 100 : orders.last.number) % 999 + 1,
      screen: key.split('|')[0],
      seat: key.split('|')[1],
      lines: q.lines,
      subtotal: q.subtotal,
      discount: q.discount,
      offer: q.offer,
      atInterval: a['atInterval'] as bool,
      created: now,
      customer: customer,
    );
    orders.add(order);
    _saved();
    return order.toJson();
  }

  /// Test payments only. With a gateway, the customer's phone must not be able
  /// to call this: the gateway's signed webhook should.
  Json _pay(String id) {
    final o = _order(id);
    if (o.status != Status.unpaid) return o.toJson(); // Safe to retry.
    _checkOpen();
    for (final l in o.lines) {
      if (!items.any((m) => m.id == l.itemId && m.available)) {
        throw ApiError('${l.name} just sold out. You haven’t been charged.');
      }
    }
    if (o.offer == _birthdayLabel) {
      if (!_birthdayOpen(o.customer)) {
        throw ApiError('Your birthday treat is already used. Go back to see the new total.');
      }
      _customers[o.customer]!['used'] = _now().millisecondsSinceEpoch;
    }
    _move(o, Status.placed);
    return o.toJson();
  }

  Json _profile(Json a) {
    final phone = _cleanPhone(a['phone'] as String);
    final day = a['day'] as int, month = a['month'] as int;
    final d = DateTime.utc(2024, month, day); // Leap year, so 29 Feb is valid.
    if (d.month != month || d.day != day) throw ApiError('That date doesn’t exist.');
    if (_customers.values.any((c) => c['phone'] == phone)) {
      throw ApiError('This number already has a birthday saved. Ask at the counter to change it.');
    }
    final key = randomKey(24);
    _customers[key] = {'phone': phone, 'day': day, 'month': month};
    _saved();
    return {'customer': key};
  }

  static String _cleanPhone(String s) {
    var p = s.replaceAll(RegExp(r'\D'), '');
    if (p.length == 12 && p.startsWith('91')) p = p.substring(2);
    if (p.length == 11 && p.startsWith('0')) p = p.substring(1);
    if (!RegExp(r'^[6-9]\d{9}$').hasMatch(p)) {
      throw ApiError('Enter a 10-digit mobile number.');
    }
    return p;
  }

  // Staff side

  Json _login(String pin) {
    final now = _now();
    if (_lockedUntil != null && now.isBefore(_lockedUntil!)) {
      throw ApiError('Too many wrong PINs. Wait a minute, then try again.');
    }
    for (final e in pins.entries) {
      if (e.value == pin) {
        _badPins = 0;
        final s = randomKey(24);
        _sessions[s] = e.key;
        _saved();
        return {'session': s, 'role': e.key};
      }
    }
    if (++_badPins >= 5) {
      _badPins = 0;
      _lockedUntil = now.add(const Duration(minutes: 1));
    }
    throw ApiError('That PIN isn’t right. Check it and try again.');
  }

  Json _advance(String id, Status to, String role) {
    final o = _order(id);
    if (o.status == to) return o.toJson(); // Two people tapped at once.
    const steps = {
      Status.preparing: (Status.placed, 'kitchen'),
      Status.ready: (Status.preparing, 'kitchen'),
      Status.delivered: (Status.ready, 'runner'),
    };
    final step = steps[to];
    if (step == null || step.$1 != o.status) {
      throw ApiError('Order ${o.number} has already moved on.');
    }
    if (role != 'manager' && role != step.$2) {
      throw ApiError('Only the ${step.$2} can do this.');
    }
    _move(o, to);
    return o.toJson();
  }

  Json _cancel(Order o) {
    if (!o.active) throw ApiError('Order ${o.number} has already moved on.');
    if (o.offer == _birthdayLabel) _customers[o.customer]?.remove('used');
    _move(o, Status.cancelled);
    return o.toJson();
  }

  void _move(Order o, Status to) {
    o.status = to;
    o.times[to.name] = _now().millisecondsSinceEpoch;
    _saved();
  }

  Json _saveItem(Json a) {
    final m = MenuItem.from({...a, 'id': a['id'] ?? randomKey(8)});
    if (m.name.trim().isEmpty) throw ApiError('Give the item a name.');
    if (m.category.trim().isEmpty) throw ApiError('Give the item a section, like Snacks.');
    if (m.sizes.isEmpty || m.sizes.any((s) => s.price < 1 || s.price > 10000)) {
      throw ApiError('Enter a price between ₹1 and ₹10,000.');
    }
    final i = items.indexWhere((x) => x.id == m.id);
    i < 0 ? items.add(m) : items[i] = m;
    return _saved();
  }

  Json _settings(Json a) {
    // Read and check everything before changing anything.
    final newName = (a['name'] as String? ?? name).trim();
    final newAccent = a['accent'] as int? ?? accent;
    final newPaused = a['paused'] as bool? ?? paused;
    final newAd = (a['ad'] as String? ?? ad).trim();
    final newTiers = a['tiers'] == null
        ? tiers
        : [for (final t in a['tiers'] as List) Tier.from(t as Json)];
    final newBirthday = a['birthday'] == null
        ? birthday
        : BirthdayOffer.from(a['birthday'] as Json);
    final newScreens = a['screens'] == null
        ? screens
        : [for (final s in a['screens'] as List) Screen.from(s as Json)];
    final newPins = {...pins, ...?(a['pins'] as Map?)?.cast<String, String>()};

    if (newName.isEmpty) throw ApiError('Enter the theater’s name.');
    if (newTiers.any((t) => t.spend < 1 || t.percent < 1 || t.percent > 90)) {
      throw ApiError('Discounts must be between 1% and 90%.');
    }
    if (newBirthday.amount < 0 || newBirthday.minSpend < newBirthday.amount) {
      throw ApiError('The birthday minimum spend must be at least the discount.');
    }
    if (newScreens.isEmpty) throw ApiError('Keep at least one screen.');
    if (newScreens.map((s) => s.name).toSet().length != newScreens.length) {
      throw ApiError('Each screen needs its own name.');
    }
    for (final s in newScreens) {
      if (s.name.trim().isEmpty || s.name.contains('|')) {
        throw ApiError('Give every screen a simple name.');
      }
      if (s.rows < 1 || s.rows > 26 || s.perRow < 1 || s.perRow > 60) {
        throw ApiError('A screen can have up to 26 rows and 60 seats a row.');
      }
    }
    if (newPins.keys.toSet().difference(demoPins.keys.toSet()).isNotEmpty ||
        newPins.values.any((p) => !RegExp(r'^\d{4,8}$').hasMatch(p))) {
      throw ApiError('PINs must be 4 to 8 digits.');
    }
    if (newPins.values.toSet().length != newPins.length) {
      throw ApiError('Each role needs a different PIN.');
    }

    name = newName;
    accent = newAccent;
    paused = newPaused;
    ad = newAd;
    tiers = [...newTiers]..sort((x, y) => x.spend.compareTo(y.spend));
    birthday = newBirthday;
    screens = newScreens;
    // A changed PIN signs out everyone who used the old one, except managers,
    // or the person changing it would be thrown out mid-task.
    _sessions.removeWhere((_, r) => r != 'manager' && newPins[r] != pins[r]);
    pins = newPins;
    _syncTokens();
    return _saved();
  }

  Json _report(int days) {
    final now = _now();
    final since = DateTime(now.year, now.month, now.day - (days - 1)).millisecondsSinceEpoch;
    final paid = [
      for (final o in orders)
        if ((o.times['placed'] ?? 0) >= since && o.status != Status.cancelled) o,
    ];
    final qty = <String, int>{};
    for (final o in paid) {
      for (final l in o.lines) {
        qty[l.name] = (qty[l.name] ?? 0) + l.qty;
      }
    }
    final waits = [
      for (final o in paid)
        if (o.status == Status.delivered && !o.atInterval)
          (o.times['delivered']! - o.times['placed']!) / 60000,
    ];
    final top = qty.entries.toList()..sort((x, y) => y.value.compareTo(x.value));
    return {
      'sales': paid.fold(0, (n, o) => n + o.total),
      'orders': paid.length,
      'discounts': paid.fold(0, (n, o) => n + o.discount),
      'minutes': waits.isEmpty ? null : waits.reduce((x, y) => x + y) / waits.length,
      'refundsDue': [
        for (final o in orders)
          if (o.status == Status.cancelled && !o.refunded) o.toJson(),
      ],
      'top': [
        for (final e in top.take(5)) {'name': e.key, 'qty': e.value},
      ],
    };
  }

  /// For the platform owner, when a theater is locked out. Signs everyone out.
  void resetPins(Map<String, String> next) {
    pins = next;
    _sessions.clear();
    _saved();
  }

  // Helpers

  Order _order(String id) => orders.firstWhere(
    (o) => o.id == id,
    orElse: () => throw ApiError('That order can’t be found.'),
  );

  Screen _screen(String n) => screens.firstWhere(
    (s) => s.name == n,
    orElse: () => throw ApiError('That screen no longer exists.'),
  );

  /// Existing seats keep their token, so printed stickers keep working.
  void _syncTokens() {
    for (final s in screens) {
      for (final seat in s.seats) {
        _tokens.putIfAbsent('${s.name}|$seat', () => randomKey(10));
      }
    }
    _seatOf = {
      for (final s in screens)
        for (final seat in s.seats) _tokens['${s.name}|$seat']!: '${s.name}|$seat',
    };
  }

  static final _rng = Random.secure();
  static String randomKey(int n) {
    const abc = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    return [for (var i = 0; i < n; i++) abc[_rng.nextInt(abc.length)]].join();
  }
}

const _sampleMenu = [
  MenuItem(
    id: 'popcorn', name: 'Salted popcorn', category: 'Popcorn', art: 'popcorn',
    note: 'Popped fresh for each show',
    sizes: [SizeOption('Regular', 120), SizeOption('Large', 180)],
  ),
  MenuItem(
    id: 'caramel', name: 'Caramel popcorn', category: 'Popcorn', art: 'popcorn',
    note: 'Sweet and crunchy',
    sizes: [SizeOption('Regular', 150), SizeOption('Large', 220)],
  ),
  MenuItem(
    id: 'combo', name: 'Popcorn and two colas', category: 'Combos', art: 'combo',
    note: 'One large popcorn, two regular colas', sizes: [SizeOption('', 320)],
  ),
  MenuItem(
    id: 'samosa', name: 'Samosa', category: 'Snacks', art: 'samosa',
    note: 'Two pieces with mint chutney', sizes: [SizeOption('', 60)],
  ),
  MenuItem(
    id: 'nachos', name: 'Nachos with cheese', category: 'Snacks', art: 'nachos',
    note: 'Warm cheese and salsa', sizes: [SizeOption('', 160)],
  ),
  MenuItem(
    id: 'puff', name: 'Chicken roll', category: 'Snacks', art: 'roll',
    note: 'Spiced chicken, onion, soft wrap', veg: false, sizes: [SizeOption('', 130)],
  ),
  MenuItem(
    id: 'cola', name: 'Cola', category: 'Drinks', art: 'cup',
    note: 'Served with ice', sizes: [SizeOption('Regular', 80), SizeOption('Large', 120)],
  ),
  MenuItem(
    id: 'lime', name: 'Fresh lime soda', category: 'Drinks', art: 'cup',
    note: 'Sweet and salted', sizes: [SizeOption('', 90)],
  ),
  MenuItem(
    id: 'coffee', name: 'Hot coffee', category: 'Drinks', art: 'mug',
    note: 'With a lid', sizes: [SizeOption('', 70)],
  ),
  MenuItem(
    id: 'water', name: 'Water', category: 'Drinks', art: 'bottle',
    note: '500 ml bottle', sizes: [SizeOption('', 20)],
  ),
  MenuItem(
    id: 'icecream', name: 'Vanilla ice cream', category: 'Sweet', art: 'cone',
    note: 'One scoop in a cone', sizes: [SizeOption('', 80)],
  ),
];
