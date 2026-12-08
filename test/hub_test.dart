import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:interval/core/hub.dart';
import 'package:interval/core/models.dart';
import 'package:interval/core/theater.dart';
import 'package:interval/core/ticket_text.dart';

void main() {
  var now = DateTime(2026, 12, 3, 18);
  late Hub h;
  setUp(() {
    now = DateTime(2026, 12, 3, 18);
    h = Hub.demo(clock: () => now);
  });
  Matcher fails(String part) =>
      throwsA(isA<ApiError>().having((e) => e.message, 'message', contains(part)));
  List<Place> places() => [
    for (final p in h.call('theaters', {})['theaters'] as List) Place.from(p as Json),
  ];

  test('a ticket number finds its theater and every seat on it', () {
    final seats = h.call('ticket', {'code': 'show-102'})['seats'] as List;
    expect([for (final s in seats) '${s['theater']} ${s['seat']}'], ['demo2 F5', 'demo2 F6']);
    expect(() => h.call('ticket', {'code': 'NOPE123'}), fails('can’t find'));
  });

  test('tickets open 3 hours before the show and close after it', () {
    final t = h.theaters['demo1']!;
    final s = t.call('login', {'pin': '9999'})['session'] as String;
    t.call('importTickets', {'text': 'BOOK-9001, screen 2, b3, 2026-12-03 22:00\n'}, s);
    expect(() => h.call('ticket', {'code': 'BOOK9001'}), fails('opens 3 hours'));
    now = DateTime(2026, 12, 3, 19, 30);
    expect(h.call('ticket', {'code': 'book 9001'})['seats'], hasLength(1));
    now = DateTime(2026, 12, 4, 9);
    expect(() => h.call('ticket', {'code': 'BOOK9001'}), fails('has ended'));
    expect(() => t.call('importTickets', {'text': 'GOOD123, Screen 1, A1\nBAD1234, Screen 9, A1'}, s), fails('Line 2'));
    expect(() => h.call('ticket', {'code': 'GOOD123'}), fails('can’t find'));
  });

  test('staff of one theater have no power in another', () {
    final s = h.call('login', {'pin': '9999'}, theater: 'demo1')['session'] as String;
    h.call('queue', {}, theater: 'demo1', session: s);
    expect(() => h.call('queue', {}, theater: 'demo2', session: s), fails('Sign in'));
    expect(() => h.call('saveTheater', {}, session: s), fails('platform owner'));
  });

  test('the owner adds a theater, and hiding one stops orders', () {
    final s = h.call('ownerLogin', {'pin': Hub.demoOwnerPin})['session'] as String;
    final made = h.call('saveTheater', {
      'name': 'New Hall', 'area': 'Kollam', 'lat': 8.89, 'lng': 76.61, 'listed': false,
    }, session: s);
    expect(places().any((p) => p.name == 'New Hall'), isFalse);
    expect((made['pins'] as Map).values.toSet(), hasLength(3));
    expect(() => h.call('login', {'pin': '9999'}, theater: made['id'] as String), fails('isn’t right'));

    final seat = h.call('seat', {'screen': 'Screen 1', 'seat': 'A1'}, theater: 'demo1');
    h.call('saveTheater', {'id': 'demo1', 'name': 'X', 'area': 'Y', 'lat': null, 'lng': null, 'listed': false}, session: s);
    expect(
      () => h.call('place', {
        't': seat['t'], 'atInterval': false, 'lines': [{'id': 'cola', 'size': 0, 'qty': 1}],
      }, theater: 'demo1'),
      fails('isn’t taking orders'),
    );
  });

  test('orders from several theaters come back together after a restart', () {
    final ids = <String>[];
    for (final id in ['demo1', 'demo3']) {
      final seat = h.call('seat', {'screen': 'Screen 1', 'seat': 'A1'}, theater: id);
      ids.add(h.call('place', {
        't': seat['t'], 'atInterval': false, 'lines': [{'id': 'cola', 'size': 0, 'qty': 1}],
      }, theater: id)['id'] as String);
    }
    final u = Hub.from(jsonDecode(jsonEncode(h.toJson())) as Json, clock: () => now);
    final got = u.call('orders', {'ids': ids})['orders'] as List;
    expect([for (final o in got) o['theater']], ['demo1', 'demo3']);
  });

  test('a file from the one-theater version still opens', () {
    final old = jsonDecode(jsonEncode(Theater().toJson())) as Json..remove('id');
    expect(Hub.from(old).theaters, hasLength(1));
  });

  test('printed tickets are read', () {
    final t = TicketText.read(
      'MOONLIGHT TALKIES\nThrissur\nBooking ID: WXB4K2P\nAUDI 02\nSeats: F-12, F-13\n₹250', places());
    expect((t.place?.id, t.code, t.screen, t.seat), ('demo2', 'WXB4K2P', '02', 'F12'));
    const screens = [Screen('Screen 1', 5, 5), Screen('Screen 2', 5, 5), Screen('Screen 12', 5, 5)];
    expect(TicketText.matchScreen('2', screens), 'Screen 2');
    expect(TicketText.matchScreen('7', screens), isNull);
    final n = TicketText.read('Seat No. G7\nSCREEN NO: 1\nTicket number enclosed', places());
    expect((n.place, n.code, n.screen, n.seat), (null, null, '1', 'G7'));
  });
}
