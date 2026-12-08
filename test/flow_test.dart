import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:interval/app_state.dart';
import 'package:interval/core/theater.dart';
import 'package:interval/main.dart';
import 'package:interval/ui/manager.dart';
import 'package:interval/ui/parts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Set SHOTS=/some/folder to save a picture of every step.
final shots = Platform.environment['SHOTS'];
final _root = GlobalKey();

Future<void> shot(WidgetTester t, String name) async {
  await t.pumpAndSettle();
  expect(t.takeException(), isNull, reason: name);
  if (shots == null) return;
  await t.runAsync(() async {
    final b = _root.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await b.toImage(pixelRatio: 1);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$shots/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}

Future<void> tap(WidgetTester t, Finder f) async {
  if (f.evaluate().isEmpty) {
    await t.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).last);
  }
  await t.ensureVisible(f.first);
  await t.pumpAndSettle();
  await t.tap(f.first);
  await t.pumpAndSettle();
}

Future<AppState> start(WidgetTester t, Size size, double scale) async {
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  final state = AppState(await SharedPreferences.getInstance(), poll: false);
  await t.pumpWidget(RepaintBoundary(key: _root, child: IntervalApp(state)));
  await t.pumpAndSettle();
  return state;
}

void main() {
  setUpAll(() async {
    final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final f in manifest) {
      final loader = FontLoader(f['family'] as String);
      for (final a in f['fonts'] as List) {
        loader.addFont(rootBundle.load(a['asset'] as String));
      }
      await loader.load();
    }
  });

  for (final (name, size, scale) in const [
    ('phone', Size(393, 851), 1.0),
    ('small-big-text', Size(320, 640), 2.0),
    ('tablet', Size(1180, 820), 1.0),
  ]) {
    testWidgets('order to delivery on $name', (t) async {
      final app = await start(t, size, scale);
      await shot(t, '$name/01-start');

      await tap(t, find.text('Type seat number'));
      await t.enterText(find.byType(TextField), 'Z99');
      await tap(t, find.text('Find my seat'));
      expect(find.textContaining('rows A to J'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'f5');
      await tap(t, find.text('Find my seat'));
      await shot(t, '$name/02-confirm');
      await tap(t, find.text('Yes, show the menu'));
      await shot(t, '$name/03-menu');

      await tap(t, find.byTooltip('Choose a size of Salted popcorn'));
      await tap(t, find.byTooltip('Add Large Salted popcorn'));
      await tap(t, find.byTooltip('Add one Large Salted popcorn'));
      await shot(t, '$name/04-size');
      await tap(t, find.text('Done'));
      await tap(t, find.byTooltip('Add Samosa'));
      await shot(t, '$name/05-menu-cart');
      await tap(t, find.textContaining('View order'));
      expect(app.quote!.total, 378); // 420 less 10%.
      await shot(t, '$name/06-cart');
      await tap(t, find.text('Birthday this week?'));
      await shot(t, '$name/07-birthday');
      Navigator.of(t.element(find.text('Your birthday'))).pop();
      await t.pumpAndSettle();
      await tap(t, find.text('Pay ₹378'));
      await shot(t, '$name/08-pay');
      await tap(t, find.text('Make test payment'));
      expect(find.text('The kitchen has your order'), findsOneWidget);
      await shot(t, '$name/09-status');

      // Back goes to the menu, then the start page.
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.text('Seat F5'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();

      await tap(t, find.text('Staff sign in'));
      await shot(t, '$name/10-signin');
      await t.enterText(find.byType(TextField), '9999');
      await tap(t, find.text('Sign in'));
      await tap(t, find.text('Kitchen'));
      await shot(t, '$name/11-kitchen');
      await tap(t, find.text('Start making'));
      if (find.text('Making 1').evaluate().isNotEmpty) await tap(t, find.text('Making 1'));
      await tap(t, find.text('Ready to deliver'));
      await tap(t, find.text('Deliver'));
      await shot(t, '$name/12-deliver');
      await tap(t, find.widgetWithText(BusyButton, 'Delivered'));
      await tap(t, find.text('Today'));
      expect(find.text('₹378 in sales'), findsOneWidget);
      await shot(t, '$name/13-today');

      await tap(t, find.text('Menu'));
      await shot(t, '$name/14-menu-editor');
      await tap(t, find.text('Salted popcorn'));
      await shot(t, '$name/15-item');
      await t.pageBack();
      await t.pumpAndSettle();
      await tap(t, find.text('Setup'));
      await shot(t, '$name/16-setup');
      for (final p in ['Seat codes', 'Look and message', 'Offers', 'Screens and seats', 'Staff PINs', 'Delete a customer’s details']) {
        await tap(t, find.text(p));
        await shot(t, '$name/17-${p.split(' ').first}');
        await t.pageBack();
        await t.pumpAndSettle();
      }
      await t.pageBack();
      await t.pumpAndSettle();
      await tap(t, find.text('My orders'));
      await tap(t, find.text('Delivered. Enjoy!'));
      await shot(t, '$name/18-delivered');
      app.dispose();
    });
  }

  testWidgets('tap targets, labels and contrast meet the guidelines', (t) async {
    final handle = t.ensureSemantics();
    final app = await start(t, const Size(393, 851), 1);
    Future<void> check() async {
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(t, meetsGuideline(textContrastGuideline));
    }

    for (var i = 0; i < 2; i++) {
      await check();
      app.toggleDim();
      await t.pumpAndSettle();
    }
    app.sit(await app.findSeat('Screen 1', 'F5'));
    await tap(t, find.text('Type seat number'));
    await t.enterText(find.byType(TextField), 'f5');
    await tap(t, find.text('Find my seat'));
    await tap(t, find.text('Yes, show the menu'));
    app.change('samosa', 0, 2);
    await t.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await check();
      app.toggleDim();
      await t.pumpAndSettle();
    }
    handle.dispose();
    app.dispose();
  });

  testWidgets('changing theater moves the seat, the order and the sign-in', (t) async {
    final app = await start(t, const Size(393, 851), 1);
    await app.login('9999');
    app.sit(await app.findSeat('Screen 1', 'F5'));
    app.change('samosa', 0, 1);
    await t.pumpAndSettle();
    final first = await app.pay(await app.place(atInterval: false));
    expect(first.theater, 'demo1');
    final code = app.codeFor(app.seat!.token);
    app.change('samosa', 0, 1);
    await t.pumpAndSettle();

    await tap(t, find.text('Change theater'));
    await shot(t, 'theaters');
    await tap(t, find.textContaining('Moonlight Talkies'));
    expect((app.theater, app.info!.name), ('demo2', 'Moonlight Talkies'));
    expect((app.session, app.seat, app.cart.length), (null, null, 0));

    app.sit(await app.findSeat('Screen 1', 'F5'));
    app.change('samosa', 0, 1);
    await t.pumpAndSettle();
    final second = await app.pay(await app.place(atInterval: false));
    expect(second.theater, 'demo2');
    await app.refresh(everything: true);
    expect({for (final o in app.myOrders) o.theater}, {'demo1', 'demo2'});

    // A sticker from the first theater takes the phone back there.
    final s = await app.findSeatByCode(code);
    expect((s.theater, s.seat, app.theater, app.info!.id), ('demo1', 'F5', 'demo1', 'demo1'));
    await t.pumpAndSettle();
    app.dispose();

    final again = AppState(await SharedPreferences.getInstance(), poll: false);
    await t.pump(const Duration(milliseconds: 100));
    expect((again.theater, again.myOrders.length), ('demo1', 2));
    again.dispose();
  });

  testWidgets('a phone updated from the one-theater version keeps its sign-in', (t) async {
    final old = Theater();
    final session = old.call('login', {'pin': '9999'})['session'] as String;
    SharedPreferences.setMockInitialValues({
      'theater': jsonEncode(old.toJson()..remove('id')),
      'session': session,
      'role': 'manager',
    });
    final app = AppState(await SharedPreferences.getInstance(), poll: false);
    await t.pump(const Duration(milliseconds: 100));
    expect((app.places.length, app.info?.name, app.session), (1, 'Interval Cinema', session));
    app.dispose();
  });

  testWidgets('sticker sheet builds', (t) async {
    final codes = [
      for (var i = 1; i <= 14; i++) (seat: 'B$i', code: 'http://192.168.1.5:8080/s/abcdefghj$i'),
    ];
    await t.runAsync(() async {
      final pdf = await stickerSheet('Interval Cinema', 'Screen 1', codes);
      expect(pdf.length, greaterThan(2000));
      if (shots != null) File('$shots/stickers.pdf').writeAsBytesSync(pdf);
    });
  });
}
