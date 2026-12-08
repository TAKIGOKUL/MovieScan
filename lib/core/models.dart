// Plain Dart only: shared by the app and bin/server.dart. Money is whole rupees.

typedef Json = Map<String, dynamic>;

class ApiError implements Exception {
  ApiError(this.message, {this.signedOut = false});
  final String message;
  final bool signedOut;
  @override
  String toString() => message;
}

class SizeOption {
  const SizeOption(this.name, this.price);
  SizeOption.from(Json j) : name = j['name'] as String, price = j['price'] as int;
  final String name;
  final int price;
  Json toJson() => {'name': name, 'price': price};
}

class MenuItem {
  const MenuItem({
    required this.id,
    required this.name,
    required this.category,
    required this.art,
    required this.sizes,
    this.note = '',
    this.veg = true,
    this.available = true,
  });
  MenuItem.from(Json j)
    : id = j['id'] as String,
      name = j['name'] as String,
      category = j['category'] as String,
      art = j['art'] as String,
      note = j['note'] as String? ?? '',
      veg = j['veg'] as bool? ?? true,
      available = j['available'] as bool? ?? true,
      sizes = [for (final s in j['sizes'] as List) SizeOption.from(s as Json)];

  final String id, name, category, art, note;
  final bool veg, available;

  /// Always at least one. A single size may have an empty name.
  final List<SizeOption> sizes;

  Json toJson() => {
    'id': id,
    'name': name,
    'category': category,
    'art': art,
    'note': note,
    'veg': veg,
    'available': available,
    'sizes': [for (final s in sizes) s.toJson()],
  };

  MenuItem withAvailable(bool v) =>
      MenuItem.from({...toJson(), 'available': v});
}

class Screen {
  const Screen(this.name, this.rows, this.perRow);
  Screen.from(Json j)
    : name = j['name'] as String,
      rows = j['rows'] as int,
      perRow = j['perRow'] as int;
  final String name;
  final int rows, perRow;
  Json toJson() => {'name': name, 'rows': rows, 'perRow': perRow};

  static String rowName(int i) => String.fromCharCode(65 + i);

  Iterable<String> get seats sync* {
    for (var r = 0; r < rows; r++) {
      for (var s = 1; s <= perRow; s++) {
        yield '${rowName(r)}$s';
      }
    }
  }

  /// Accepts "f12", "F 12", "F-12". Returns null when the seat doesn't exist.
  String? normalize(String input) {
    final m = RegExp(r'^([A-Z])0*(\d{1,2})$')
        .firstMatch(input.toUpperCase().replaceAll(RegExp(r'[\s-]'), ''));
    if (m == null) return null;
    final row = m[1]!.codeUnitAt(0) - 65, seat = int.parse(m[2]!);
    if (row >= rows || seat < 1 || seat > perRow) return null;
    return '${m[1]}$seat';
  }
}

/// "Spend [spend], get [percent]% off."
class Tier {
  const Tier(this.spend, this.percent);
  Tier.from(Json j) : spend = j['spend'] as int, percent = j['percent'] as int;
  final int spend, percent;
  Json toJson() => {'spend': spend, 'percent': percent};
}

class BirthdayOffer {
  const BirthdayOffer(this.amount, this.minSpend);
  BirthdayOffer.from(Json j)
    : amount = j['amount'] as int,
      minSpend = j['minSpend'] as int;

  /// Zero turns the offer off.
  final int amount;
  final int minSpend;
  Json toJson() => {'amount': amount, 'minSpend': minSpend};
}

class OrderLine {
  const OrderLine(this.itemId, this.name, this.size, this.qty, this.price);
  OrderLine.from(Json j)
    : itemId = j['itemId'] as String,
      name = j['name'] as String,
      size = j['size'] as String,
      qty = j['qty'] as int,
      price = j['price'] as int;
  final String itemId, name, size;
  final int qty, price;
  String get label => size.isEmpty ? name : '$name, $size';
  Json toJson() =>
      {'itemId': itemId, 'name': name, 'size': size, 'qty': qty, 'price': price};
}

class Quote {
  const Quote(this.lines, this.subtotal, this.discount, this.offer, this.hint);
  Quote.from(Json j)
    : lines = [for (final l in j['lines'] as List) OrderLine.from(l as Json)],
      subtotal = j['subtotal'] as int,
      discount = j['discount'] as int,
      offer = j['offer'] as String,
      hint = j['hint'] as String;
  final List<OrderLine> lines;
  final int subtotal, discount;

  /// Name of the applied offer, or empty.
  final String offer;

  /// "Add ₹80 more for 10% off", or empty.
  final String hint;
  int get total => subtotal - discount;
  Json toJson() => {
    'lines': [for (final l in lines) l.toJson()],
    'subtotal': subtotal,
    'discount': discount,
    'offer': offer,
    'hint': hint,
  };
}

enum Status { unpaid, placed, preparing, ready, delivered, cancelled }

class Order {
  Order({
    required this.id,
    required this.number,
    required this.screen,
    required this.seat,
    required this.lines,
    required this.subtotal,
    required this.discount,
    required this.offer,
    required this.atInterval,
    required this.created,
    this.customer,
    this.status = Status.unpaid,
    Map<String, int>? times,
    this.refunded = false,
    this.theater = '',
  }) : times = times ?? {};

  Order.from(Json j)
    : id = j['id'] as String,
      theater = j['theater'] as String? ?? '',
      number = j['number'] as int,
      screen = j['screen'] as String,
      seat = j['seat'] as String,
      lines = [for (final l in j['lines'] as List) OrderLine.from(l as Json)],
      subtotal = j['subtotal'] as int,
      discount = j['discount'] as int,
      offer = j['offer'] as String,
      atInterval = j['atInterval'] as bool,
      created = j['created'] as int,
      customer = j['customer'] as String?,
      status = Status.values.byName(j['status'] as String),
      times = Map<String, int>.from(j['times'] as Map),
      refunded = j['refunded'] as bool? ?? false;

  final String id, theater, screen, seat, offer;
  final int number, subtotal, discount, created;
  final List<OrderLine> lines;
  final bool atInterval;
  final String? customer;
  Status status;

  /// Status name to epoch milliseconds.
  final Map<String, int> times;
  bool refunded;

  int get total => subtotal - discount;
  int get count => lines.fold(0, (n, l) => n + l.qty);
  bool get active =>
      status == Status.placed ||
      status == Status.preparing ||
      status == Status.ready;

  /// [customer] is a private key, so it only goes to storage.
  Json toJson({bool private = false}) => {
    'id': id,
    'theater': theater,
    'number': number,
    'screen': screen,
    'seat': seat,
    'lines': [for (final l in lines) l.toJson()],
    'subtotal': subtotal,
    'discount': discount,
    'offer': offer,
    'atInterval': atInterval,
    'created': created,
    if (private) 'customer': customer,
    'status': status.name,
    'times': times,
    'refunded': refunded,
  };
}

/// One row in the list of theaters.
class Place {
  Place.from(Json j)
    : id = j['id'] as String,
      name = j['name'] as String,
      area = j['area'] as String,
      lat = (j['lat'] as num?)?.toDouble(),
      lng = (j['lng'] as num?)?.toDouble(),
      listed = j['listed'] as bool;
  final String id, name, area;
  final double? lat, lng;

  /// Unlisted theaters are only shown to the platform owner.
  final bool listed;
}

/// A seat someone could order to, with the private token that allows it.
typedef Seat = ({String theater, String token, String screen, String seat});

/// Everything a customer's phone needs to show the menu.
class Info {
  Info.from(Json j)
    : id = j['id'] as String,
      name = j['name'] as String,
      accent = j['accent'] as int,
      paused = j['paused'] as bool,
      ad = j['ad'] as String,
      testPayments = j['testPayments'] as bool,
      defaultPins = j['defaultPins'] as bool,
      screens = [for (final s in j['screens'] as List) Screen.from(s as Json)],
      items = [for (final i in j['items'] as List) MenuItem.from(i as Json)],
      tiers = [for (final t in j['tiers'] as List) Tier.from(t as Json)],
      birthday = BirthdayOffer.from(j['birthday'] as Json);
  final String id, name, ad;
  final int accent;
  final bool paused, testPayments, defaultPins;
  final List<Screen> screens;
  final List<MenuItem> items;
  final List<Tier> tiers;
  final BirthdayOffer birthday;
}

class Report {
  Report.from(Json j)
    : sales = j['sales'] as int,
      orders = j['orders'] as int,
      discounts = j['discounts'] as int,
      minutes = (j['minutes'] as num?)?.toDouble(),
      refundsDue = [
        for (final o in j['refundsDue'] as List) Order.from(o as Json),
      ],
      top = [
        for (final t in j['top'] as List)
          (name: t['name'] as String, qty: t['qty'] as int),
      ];
  final int sales, orders, discounts;

  /// Average minutes from payment to delivery. Interval orders are left out.
  final double? minutes;
  final List<Order> refundsDue;
  final List<({String name, int qty})> top;
}
