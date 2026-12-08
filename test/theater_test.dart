import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:interval/core/models.dart';
import 'package:interval/core/theater.dart';

void main() {
  var now = DateTime(2026, 12, 31, 20);
  late Theater t;
  setUp(() {
    now = DateTime(2026, 12, 31, 20);
    t = Theater(clock: () => now);
  });

  List<Json> cart(String id, int qty, [int size = 0]) => [
    {'id': id, 'size': size, 'qty': qty},
  ];
  String login(String role) => t.call('login', {'pin': t.pins[role]})['session'] as String;
  Json place(List<Json> lines, {String? customer}) {
    final seat = t.call('seat', {'screen': 'Screen 1', 'seat': 'f 12'});
    return t.call('place', {
      't': seat['t'], 'lines': lines, 'atInterval': false, 'customer': customer,
    });
  }

  Matcher fails(String part) =>
      throwsA(isA<ApiError>().having((e) => e.message, 'message', contains(part)));

  test('best spend offer wins and the next one is hinted', () {
    final q = Quote.from(t.call('quote', {'lines': cart('popcorn', 4)})); // 480
    expect((q.subtotal, q.discount, q.hint), (480, 48, 'Add ₹220 more for 15% off'));
    expect(Quote.from(t.call('quote', {'lines': cart('popcorn', 6)})).discount, 108);
  });

  test('bad seats, sizes and quantities are refused', () {
    expect(() => t.call('seat', {'screen': 'Screen 1', 'seat': 'Z9'}), fails('rows A to J'));
    expect(() => t.call('seat', {'t': 'nope'}), fails('isn’t from this theater'));
    expect(() => t.call('quote', {'lines': cart('popcorn', -3)}), fails('between 1 and 20'));
    expect(() => t.call('quote', {'lines': cart('popcorn', 1, 9)}), fails('changed'));
    expect(() => t.call('place', {}), fails(''));
  });

  test('an order is hidden until paid, then moves step by step', () {
    final k = login('kitchen'), r = login('runner');
    final id = place(cart('cola', 1))['id'];
    expect(t.call('queue', {}, k)['orders'], isEmpty);
    t.call('pay', {'id': id});
    t.call('pay', {'id': id});
    expect(t.call('queue', {}, k)['orders'], hasLength(1));
    expect(() => t.call('advance', {'id': id, 'to': 'ready'}, k), fails('moved on'));
    t.call('advance', {'id': id, 'to': 'preparing'}, k);
    t.call('advance', {'id': id, 'to': 'ready'}, k);
    expect(() => t.call('advance', {'id': id, 'to': 'delivered'}, k), fails('Only the runner'));
    now = now.add(const Duration(minutes: 8));
    t.call('advance', {'id': id, 'to': 'delivered'}, r);
    final rep = Report.from(t.call('report', {'days': 1}, login('manager')));
    expect((rep.sales, rep.orders, rep.minutes), (80, 1, 8.0));
  });

  test('customers and junior staff can’t reach manager actions', () {
    expect(() => t.call('queue', {}), fails('Sign in'));
    for (final op in ['settings', 'saveItem', 'report', 'tokens', 'refunded']) {
      expect(() => t.call(op, {}), fails('Sign in'));
      expect(() => t.call(op, {}, login('kitchen')), fails('Ask the manager'));
    }
  });

  test('birthday works across new year, once, and returns if cancelled', () {
    final c = t.call('profile', {'phone': '+91 98765 43210', 'day': 2, 'month': 1})['customer'] as String;
    expect(() => t.call('profile', {'phone': '9876543210', 'day': 5, 'month': 5}), fails('already'));
    final a = place(cart('popcorn', 3), customer: c), b = place(cart('popcorn', 3), customer: c);
    expect(a['discount'], 100);
    t.call('pay', {'id': a['id']});
    expect(() => t.call('pay', {'id': b['id']}), fails('already used'));
    t.call('cancel', {'id': a['id']}, login('kitchen'));
    t.call('pay', {'id': b['id']});
    now = DateTime(2027, 6, 1);
    expect(place(cart('popcorn', 3), customer: c)['discount'], 0);
    now = DateTime(2028, 1, 1);
    expect(place(cart('popcorn', 3), customer: c)['discount'], 100);
  });

  test('sold out or paused stops payment', () {
    final k = login('kitchen'), m = login('manager');
    final id = place(cart('cola', 1))['id'];
    t.call('available', {'id': 'cola', 'available': false}, k);
    expect(() => t.call('pay', {'id': id}), fails('sold out'));
    t.call('settings', {'paused': true}, m);
    expect(() => place(cart('water', 1)), fails('paused'));
  });

  test('five wrong PINs lock sign-in for a minute', () {
    for (var i = 0; i < 5; i++) {
      expect(() => t.call('login', {'pin': '0000'}), fails('isn’t right'));
    }
    expect(() => login('manager'), fails('Wait a minute'));
    now = now.add(const Duration(minutes: 2));
    login('manager');
  });

  test('saving keeps orders, sessions and printed seat codes', () {
    final m = login('manager');
    place(cart('cola', 2));
    final seat = t.call('seat', {'screen': 'Screen 2', 'seat': 'A1'});
    final u = Theater.from(jsonDecode(jsonEncode(t.toJson())) as Json, clock: () => now);
    expect(u.orders.single.total, 160);
    expect(u.call('seat', {'t': seat['t']})['seat'], 'A1');
    u.call('settings', {'screens': [{'name': 'Screen 2', 'rows': 12, 'perRow': 20}]}, m);
    expect(u.call('seat', {'t': seat['t']})['seat'], 'A1');
  });
}
