import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'core/hub.dart';
import 'core/models.dart';

class CartLine {
  CartLine(this.itemId, this.size, this.qty);
  final String itemId;
  final int size;
  int qty;
  Json toJson() => {'id': itemId, 'size': size, 'qty': qty};
}

class AppState extends ChangeNotifier with WidgetsBindingObserver {
  AppState(this._prefs, {this.poll = true}) {
    server = _prefs.getString('server') ?? '';
    theater = _prefs.getString('theaterId');
    customer = _prefs.getString('customer');
    session = _prefs.getString('session');
    role = _prefs.getString('role');
    _orderIds = _prefs.getStringList('orderIds') ?? [];
    dim = _prefs.getBool('dim') ?? true;
    staffDim = _prefs.getBool('staffDim') ?? false;
    if (server.isEmpty) _openLocal();
    WidgetsBinding.instance.addObserver(this);
    _startPolling();
  }

  final SharedPreferences _prefs;
  final bool poll;
  static const _device = MethodChannel('interval/device');

  /// Empty means the theaters run on this phone, for demos.
  String server = '';
  Hub? _local;

  /// The theater this phone is in, out of [places].
  String? theater;
  List<Place> places = [];
  Info? info;
  bool offline = false;

  Seat? seat;
  final List<CartLine> cart = [];
  Quote? quote;
  String? quoteError;
  String? customer;
  List<String> _orderIds = [];
  List<Order> myOrders = [];

  String? session, role;
  List<Order> queue = [];
  Set<String>? _seen;

  bool dim = true, staffDim = false;
  bool _staffOpen = false;

  bool get isDim => _staffOpen ? staffDim : dim;

  // Connection

  void _openLocal() {
    final saved = _prefs.getString('theater');
    // Also opens what the one-theater version saved.
    _local = saved == null ? Hub.demo() : Hub.from(jsonDecode(saved) as Json);
    _local!.onChange = () => _prefs.setString('theater', jsonEncode(_local!.toJson()));
    _local!.onChange!(); // Seat codes must survive a restart.
  }

  /// Answered for the whole platform. Everything else goes to one theater.
  static const _platformOps = {'theaters', 'findSeat', 'orders'};

  /// [at] is the theater to ask, if not the current one.
  Future<Json> call(String op, [Json args = const {}, String? at]) async {
    final platform = _platformOps.contains(op);
    final to = platform ? null : at ?? theater;
    // A sign-in only means something to the theater that gave it.
    final key = to == theater && !platform ? session : null;
    try {
      if (server.isEmpty) return _local!.call(op, args, theater: to, session: key);
      return await _post(server, op, args, theater: to, session: key);
    } on ApiError catch (e) {
      if (e.signedOut && session != null) _clearSession();
      rethrow;
    }
  }

  static Future<Json> _post(
    String base,
    String op,
    Json args, {
    String? theater,
    String? session,
  }) async {
    final http.Response r;
    try {
      r = await http
          .post(
            Uri.parse('$base/api/$op'),
            headers: {'content-type': 'application/json', 'x-theater': ?theater, 'x-session': ?session},
            body: jsonEncode(args),
          )
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      throw OfflineError();
    }
    final Json body;
    try {
      body = jsonDecode(utf8.decode(r.bodyBytes)) as Json;
    } catch (_) {
      throw OfflineError();
    }
    if (r.statusCode == 200) return body;
    throw ApiError(
      body['error'] as String? ?? 'The theater’s server had a problem. Try again.',
      signedOut: r.statusCode == 401,
    );
  }

  /// Switches server. Nothing changes unless the new one answers.
  Future<void> connect(String address) async {
    var base = address.trim();
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    if (base.isNotEmpty && !base.contains('://')) base = 'http://$base';
    if (base == server) return;
    if (base.isNotEmpty) {
      final u = Uri.tryParse(base);
      if (u == null || !u.scheme.startsWith('http') || u.host.isEmpty) {
        throw ApiError('Type the address like 192.168.1.5:8080.');
      }
      if (_places(await _post(base, 'theaters', {})).isEmpty) {
        throw ApiError('That server has no theaters yet.');
      }
    }
    server = base;
    _local = null;
    if (base.isEmpty) _openLocal();
    await _prefs.setString('server', base);
    _leaveTheater();
    places = [];
    _orderIds = [];
    await _prefs.remove('orderIds');
    myOrders = [];
    await refresh(everything: true);
  }

  /// Moves to another theater on the same server. Nothing changes unless it answers.
  Future<void> chooseTheater(String id) async {
    if (id == theater && info != null) return;
    final from = server;
    final i = Info.from(await call('info', const {}, id));
    if (from != server) return;
    if (id != theater) _leaveTheater();
    _enterTheater(id);
    info = i;
    notifyListeners();
    await refresh(everything: true);
  }

  void _enterTheater(String id) {
    theater = id;
    unawaited(_prefs.setString('theaterId', id));
  }

  /// Sign-ins, carts and birthdays belong to the theater they came from.
  void _leaveTheater() {
    _clearSession();
    customer = null;
    unawaited(_prefs.remove('customer'));
    theater = null;
    unawaited(_prefs.remove('theaterId'));
    seat = null;
    cart.clear();
    _quoteRun++; // Drops a price that is still on its way.
    quote = null;
    quoteError = null;
    info = null;
  }

  Place? placeOf(String id) => places.where((p) => p.id == id).firstOrNull;

  static List<Place> _places(Json r) => [
    for (final p in r['theaters'] as List) Place.from(p as Json),
  ];

  Timer? _timer;
  int _tick = 0;
  bool _busy = false;

  void _startPolling() {
    unawaited(refresh(everything: true));
    if (!poll) return;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) {
      unawaited(refresh(everything: ++_tick % 5 == 0 || info == null));
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startPolling();
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
    }
  }

  /// A poll is skipped if one is already running. Anything the person did
  /// ([everything]) waits its turn instead, so they always see the result.
  Future<void> refresh({bool everything = false}) async {
    if (_busy && !everything) return;
    while (_busy) {
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    _busy = true;
    final from = server;
    try {
      if (everything) {
        final list = _places(await call('theaters'));
        if (from != server) return;
        places = list;
        if (theater == null && list.isNotEmpty) _enterTheater(list.first.id);
        final at = theater;
        if (at != null) {
          try {
            final i = Info.from(await call('info'));
            if (from != server) return;
            if (at == theater) info = i;
          } on OfflineError {
            rethrow;
          } on ApiError {
            // This theater has left the platform. The next refresh picks another.
            if (from == server && at == theater && placeOf(at) == null) _leaveTheater();
          }
        }
      }
      if (_orderIds.isNotEmpty &&
          (everything || myOrders.any((o) => o.active || o.status == Status.unpaid))) {
        final r = await call('orders', {'ids': _orderIds});
        if (from != server) return;
        myOrders = _orders(r)
          ..removeWhere((o) => o.status == Status.unpaid)
          ..sort((a, b) => b.created.compareTo(a.created));
      }
      if (session != null) {
        final at = theater;
        final r = await call('queue');
        if (from != server || at != theater) return;
        _setQueue(_orders(r));
      }
      offline = false;
    } on OfflineError {
      offline = true;
    } on ApiError {
      // Signed out: call() already cleared the session.
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  static List<Order> _orders(Json r) => [
    for (final o in r['orders'] as List) Order.from(o as Json),
  ];

  void _setQueue(List<Order> next) {
    queue = next..sort((a, b) => a.times['placed']!.compareTo(b.times['placed']!));
    // The kitchen hears new orders. Runners hear orders that are ready.
    final watch = role == 'runner' ? Status.ready : Status.placed;
    final ids = {for (final o in queue) if (o.status == watch) o.id};
    if (_seen != null && _staffOpen && ids.difference(_seen!).isNotEmpty) {
      unawaited(_invoke('chime'));
      unawaited(HapticFeedback.heavyImpact());
    }
    _seen = ids;
  }

  static Future<void> _invoke(String m, [Object? arg]) async {
    try {
      await _device.invokeMethod<void>(m, arg);
    } on MissingPluginException {
      // Tests have no Android side.
    }
  }

  // Customer

  /// [code] is whatever the camera read.
  Future<Seat> findSeatByCode(String code) async {
    final local = RegExp(r'^interval:(\w+)$').firstMatch(code);
    final remote = RegExp(r'^(https?://[^/]+)/s/(\w+)$').firstMatch(code);
    if (local == null && remote == null) {
      throw ApiError('That isn’t a seat code. Look for the one on the seat ahead.');
    }
    if (remote != null) {
      await connect(remote[1]!);
    } else if (server.isNotEmpty) {
      throw ApiError('This is a demo code from another phone. Type your seat instead.');
    }
    final s = _toSeat(await call('findSeat', {'t': (local?[1] ?? remote![2])!}));
    await chooseTheater(s.theater);
    return s;
  }

  Future<Seat> findSeat(String screen, String s) async =>
      _toSeat(await call('seat', {'screen': screen, 'seat': s}));

  static Seat _toSeat(Json j) => (
    theater: j['theater'] as String,
    token: j['t'] as String,
    screen: j['screen'] as String,
    seat: j['seat'] as String,
  );

  /// What a sticker for this seat should contain.
  String codeFor(String token) => server.isEmpty ? 'interval:$token' : '$server/s/$token';

  void sit(Seat? s) {
    seat = s;
    notifyListeners();
  }

  int qtyOf(String itemId, [int? size]) => cart
      .where((l) => l.itemId == itemId && (size == null || l.size == size))
      .fold(0, (n, l) => n + l.qty);

  int get cartCount => cart.fold(0, (n, l) => n + l.qty);

  void change(String itemId, int size, int by) {
    final i = cart.indexWhere((l) => l.itemId == itemId && l.size == size);
    if (i < 0) {
      if (by > 0) cart.add(CartLine(itemId, size, by));
    } else {
      cart[i].qty = (cart[i].qty + by).clamp(0, 20);
      if (cart[i].qty == 0) cart.removeAt(i);
    }
    notifyListeners();
    unawaited(updateQuote());
  }

  int _quoteRun = 0;
  Future<void> updateQuote() async {
    final run = ++_quoteRun;
    Quote? q;
    String? error;
    if (cart.isNotEmpty) {
      try {
        q = Quote.from(await call('quote', {'lines': _lines, 'customer': customer}));
      } on ApiError catch (e) {
        error = e.message;
      }
    }
    if (run != _quoteRun) return; // A newer tap is already being priced.
    quote = q;
    quoteError = error;
    notifyListeners();
  }

  List<Json> get _lines => [for (final l in cart) l.toJson()];

  Future<Order> place({required bool atInterval}) async => Order.from(
    await call('place', {
      't': seat!.token,
      'lines': _lines,
      'atInterval': atInterval,
      'customer': customer,
    }, seat!.theater),
  );

  Future<Order> pay(Order o) async {
    // Remembered first: if the reply is lost, the order still shows up here.
    if (!_orderIds.contains(o.id)) {
      _orderIds = [o.id, ..._orderIds.take(49)];
      await _prefs.setStringList('orderIds', _orderIds);
    }
    final paid = Order.from(await call('pay', {'id': o.id}, o.theater));
    myOrders = [paid, ...myOrders.where((x) => x.id != paid.id)];
    cart.clear();
    quote = null;
    notifyListeners();
    return paid;
  }

  Order? myOrder(String id) {
    for (final o in myOrders) {
      if (o.id == id) return o;
    }
    return null;
  }

  Future<void> saveBirthday(String phone, int day, int month) async {
    final r = await call('profile', {'phone': phone, 'day': day, 'month': month});
    customer = r['customer'] as String;
    await _prefs.setString('customer', customer!);
    notifyListeners();
    await updateQuote();
  }

  // Staff

  Future<void> login(String pin) async {
    final r = await call('login', {'pin': pin});
    session = r['session'] as String;
    role = r['role'] as String;
    _seen = null;
    await _prefs.setString('session', session!);
    await _prefs.setString('role', role!);
    await refresh(everything: true);
  }

  Future<void> logout() async {
    try {
      await call('logout');
    } on ApiError {
      // Signing out on this phone must work even without a connection.
    }
    _clearSession();
    notifyListeners();
  }

  void _clearSession() {
    session = null;
    role = null;
    queue = [];
    _seen = null;
    unawaited(_prefs.remove('session'));
    unawaited(_prefs.remove('role'));
  }

  Future<void> advance(Order o, Status to) => act('advance', {'id': o.id, 'to': to.name});

  /// Runs a staff action, then reloads so the screen shows the result.
  Future<void> act(String op, [Json args = const {}]) async {
    await call(op, args);
    await refresh(everything: true);
  }

  // Display

  void openStaff(bool open) {
    _staffOpen = open;
    unawaited(_invoke('awake', open));
    notifyListeners();
  }

  void toggleDim() {
    if (_staffOpen) {
      staffDim = !staffDim;
      unawaited(_prefs.setBool('staffDim', staffDim));
    } else {
      dim = !dim;
      unawaited(_prefs.setBool('dim', dim));
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

class OfflineError extends ApiError {
  OfflineError() : super('Can’t reach the theater. Check your Wi-Fi or mobile data, then try again.');
}

class Scope extends InheritedNotifier<AppState> {
  const Scope({super.key, required AppState state, required super.child}) : super(notifier: state);
  static AppState of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<Scope>()!.notifier!;
  static AppState read(BuildContext c) => c.getInheritedWidgetOfExactType<Scope>()!.notifier!;
}
