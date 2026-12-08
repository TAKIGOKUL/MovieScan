import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../core/models.dart';
import 'art.dart';
import 'menu.dart';
import 'parts.dart';
import 'start.dart';
import 'theme.dart';

String headline(Order o) => switch (o.status) {
  Status.unpaid => 'Not paid',
  Status.placed => o.atInterval ? 'Booked for the interval' : 'The kitchen has your order',
  Status.preparing => 'Being made now',
  Status.ready => 'On its way to ${o.seat}',
  Status.delivered => 'Delivered. Enjoy!',
  Status.cancelled => 'Cancelled',
};

class CartPage extends StatefulWidget {
  const CartPage({super.key});
  @override
  State<CartPage> createState() => _CartPageState();
}

class _CartPageState extends State<CartPage> {
  bool _interval = false;

  Future<void> _pay() async {
    final app = Scope.read(context), nav = Navigator.of(context);
    await attempt(context, () async {
      final order = await app.place(atInterval: _interval);
      // Not awaited, or the button would keep spinning behind the next page.
      unawaited(
        nav
            .push(MaterialPageRoute<void>(builder: (_) => PayPage(order)))
            .then((_) => app.updateQuote()),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = Scope.of(context), info = app.info, q = app.quote, seat = app.seat;
    if (info == null || seat == null) return const Scaffold();
    return Scaffold(
      appBar: AppBar(title: const Text('Your order')),
      bottomNavigationBar: app.cart.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Narrow1(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      BusyButton(
                        label: info.paused
                            ? 'Kitchen paused'
                            : q == null
                            ? 'Pay'
                            : 'Pay ₹${q.total}',
                        onPressed: q == null || info.paused ? null : _pay,
                      ),
                    ],
                  ),
                ),
              ),
            ),
      body: app.cart.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Nothing here yet', style: context.type.titleLarge),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Choose snacks')),
                  ],
                ),
              ),
            )
          : Narrow(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                children: [
                  for (final l in app.cart) _line(context, app, info, l),
                  const SizedBox(height: 18),
                  Text('When would you like it?', style: context.type.titleLarge),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Pick(label: 'Now', on: !_interval, onTap: () => setState(() => _interval = false)),
                      Pick(label: 'At the interval', on: _interval, onTap: () => setState(() => _interval = true)),
                    ],
                  ),
                  const SizedBox(height: 24),
                  if (app.customer == null && info.birthday.amount > 0) ...[
                    Panel(
                      padding: EdgeInsets.zero,
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                        onTap: () => showModalBottomSheet<void>(
                          context: context,
                          isScrollControlled: true,
                          useSafeArea: true,
                          builder: (_) => const _BirthdaySheet(),
                        ),
                        title: Text('Birthday this week?', style: context.type.titleMedium),
                        subtitle: Text(
                          'Get ₹${info.birthday.amount} off when you spend ₹${info.birthday.minSpend}',
                          style: context.type.bodyMedium,
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],
                  if (app.quoteError != null)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        app.quoteError!,
                        style: context.type.titleMedium!.copyWith(color: context.hues.bad),
                      ),
                    ),
                  if (app.quoteError != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(onPressed: app.updateQuote, child: const Text('Try again')),
                    ),
                  if (q != null) ...[
                    if (q.discount > 0) ...[
                      AmountRow('Items', '₹${q.subtotal}'),
                      AmountRow(q.offer, '−₹${q.discount}'),
                    ],
                    AmountRow('Total', '₹${q.total}', strong: true),
                    if (q.hint.isNotEmpty) Text(q.hint, style: context.type.bodyMedium),
                  ],
                  const SizedBox(height: 12),
                  Text('Delivering to seat ${seat.seat}, ${seat.screen}', style: context.type.bodyMedium),
                ],
              ),
            ),
    );
  }

  Widget _line(BuildContext context, AppState app, Info info, CartLine l) {
    final item = info.items.where((i) => i.id == l.itemId).firstOrNull;
    final size = item == null || l.size >= item.sizes.length ? null : item.sizes[l.size];
    final name = item?.name ?? 'No longer on the menu';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(size == null || size.name.isEmpty ? name : '$name, ${size.name}', style: context.type.titleMedium),
                Text(
                  item != null && !item.available
                      ? 'Sold out'
                      : size == null
                      ? 'Remove this to continue'
                      : '₹${size.price * l.qty}',
                  style: context.type.bodyMedium,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Stepper2(name: name, qty: l.qty, onChange: (by) => app.change(l.itemId, l.size, by)),
        ],
      ),
    );
  }
}

class _BirthdaySheet extends StatefulWidget {
  const _BirthdaySheet();
  @override
  State<_BirthdaySheet> createState() => _BirthdaySheetState();
}

class _BirthdaySheetState extends State<_BirthdaySheet> {
  final _phone = TextEditingController();
  int? _day, _month;
  bool _agreed = false;
  String? _error;

  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July',
    'August', 'September', 'October', 'November', 'December',
  ];

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_day == null || _month == null) {
      setState(() => _error = 'Choose the day and month of your birthday.');
      return;
    }
    if (!_agreed) {
      setState(() => _error = 'Tick the box so the theater can save your details.');
      return;
    }
    try {
      await Scope.read(context).saveBirthday(_phone.text, _day!, _month!);
      if (mounted) Navigator.pop(context);
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final big = MediaQuery.textScalerOf(context).scale(16) > 22;
    final day = DropdownButtonFormField<int>(
      isExpanded: true,
      initialValue: _day,
      decoration: const InputDecoration(labelText: 'Day'),
      items: [for (var d = 1; d <= 31; d++) DropdownMenuItem(value: d, child: Text('$d'))],
      onChanged: (v) => _day = v,
    );
    final month = DropdownButtonFormField<int>(
      isExpanded: true,
      initialValue: _month,
      decoration: const InputDecoration(labelText: 'Month'),
      items: [
        for (final (i, m) in _months.indexed) DropdownMenuItem(value: i + 1, child: Text(m)),
      ],
      onChanged: (v) => _month = v,
    );
    return SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(24, 28, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
    child: Narrow(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Your birthday', style: context.type.headlineMedium, textScaler: headScale(context)),
          const SizedBox(height: 6),
          Text(
            'The treat works once a year, from three days before to three days after. You can’t change the date later.',
            style: context.type.bodyMedium,
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumberNational],
            decoration: const InputDecoration(labelText: 'Mobile number'),
          ),
          const SizedBox(height: 12),
          Flex(
            direction: big ? Axis.vertical : Axis.horizontal,
            spacing: 12,
            children: [
              for (final (flex, field) in [(2, day), (3, month)])
                big ? field : Expanded(flex: flex, child: field),
            ],
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            value: _agreed,
            onChanged: (v) => setState(() => _agreed = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: Text(
              'The theater may keep my number and birthday for this offer. I can ask at the counter to delete them.',
              style: context.type.bodyMedium,
            ),
          ),
          if (_error != null)
            Semantics(
              liveRegion: true,
              child: Text(_error!, style: context.type.labelLarge!.copyWith(color: context.hues.bad)),
            ),
          const SizedBox(height: 16),
          BusyButton(label: 'Save birthday', onPressed: _save),
        ],
      ),
    ),
  );
  }
}

/// Stands in for the payment gateway. It says plainly that no money moves.
class PayPage extends StatelessWidget {
  const PayPage(this.order, {super.key});
  final Order order;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Payment')),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
        child: Narrow(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('₹${order.total}', style: context.type.displaySmall, textScaler: headScale(context)),
              Text(
                'Seat ${order.seat}, ${order.atInterval ? 'at the interval' : 'now'}',
                style: context.type.bodyLarge,
              ),
              const SizedBox(height: 24),
              Panel(
                child: Text(
                  'This is a test payment. No money will be taken.',
                  style: context.type.titleMedium,
                ),
              ),
              const SizedBox(height: 24),
              BusyButton(
                label: 'Make test payment',
                onPressed: () async {
                  final app = Scope.read(context), nav = Navigator.of(context);
                  await attempt(context, () async {
                    final paid = await app.pay(order);
                    unawaited(HapticFeedback.mediumImpact());
                    // Back from the status screen should reach the menu, not this page.
                    nav
                      ..pop()
                      ..pop();
                    unawaited(nav.push(MaterialPageRoute<void>(builder: (_) => StatusPage(paid.id))));
                  });
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class StatusPage extends StatelessWidget {
  const StatusPage(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context) {
    final app = Scope.of(context), info = app.info, o = app.myOrder(id), h = context.hues;
    if (o == null || info == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: Text('This order is no longer saved.')));
    }
    // Orders saved before there were several theaters don't name one.
    final here = o.theater.isEmpty || o.theater == info.id;
    final screen = here ? info.screens.where((s) => s.name == o.screen).firstOrNull : null;
    final sub = switch (o.status) {
      Status.placed when o.atInterval => 'Stay seated. We start just before the break.',
      Status.placed => 'They’ll start on it soon. You can put your phone away.',
      Status.preparing => 'We’ll bring it over when it’s ready.',
      Status.ready => 'Look out for someone in the aisle.',
      Status.cancelled =>
        o.refunded
            ? 'The theater has marked ₹${o.total} as refunded.'
            : 'The theater will refund ₹${o.total}. Show this screen at the counter if you have a question.',
      _ => '',
    };
    return Scaffold(
      appBar: AppBar(title: Text('Order ${o.number}'), actions: const [DimButton(), SizedBox(width: 8)]),
      body: Column(
        children: [
          const OfflineBar(),
          Expanded(
            child: Narrow(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
                children: [
                  if (screen != null && o.status != Status.cancelled) ...[
                    HallView(
                      screen: screen,
                      seat: o.seat,
                      progress: switch (o.status) {
                        Status.placed => .08,
                        Status.preparing => .35,
                        Status.ready => .75,
                        _ => 1,
                      },
                    ),
                    const SizedBox(height: 28),
                  ],
                  Semantics(
                    liveRegion: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(headline(o), style: context.type.headlineMedium, textScaler: headScale(context)),
                        if (sub.isNotEmpty)
                          Text(sub, style: context.type.bodyLarge!.copyWith(color: h.soft)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  for (final l in o.lines) AmountRow('${l.qty} × ${l.label}', '₹${l.qty * l.price}'),
                  if (o.discount > 0) AmountRow(o.offer, '−₹${o.discount}'),
                  AmountRow(info.testPayments ? 'Total (test)' : 'Paid', '₹${o.total}', strong: true),
                  if (here && info.ad.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    Panel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('From ${info.name}', style: context.type.bodyMedium),
                          const SizedBox(height: 4),
                          Text(info.ad, style: context.type.titleMedium),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class MyOrdersPage extends StatelessWidget {
  const MyOrdersPage({super.key});
  @override
  Widget build(BuildContext context) {
    final app = Scope.of(context), orders = app.myOrders;
    return Scaffold(
      appBar: AppBar(title: const Text('My orders')),
      body: orders.isEmpty
          ? Center(child: Text('Orders you place show up here.', style: context.type.bodyLarge))
          : Narrow(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                itemCount: orders.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, i) {
                  final o = orders[i], d = DateTime.fromMillisecondsSinceEpoch(o.created);
                  return Panel(
                    padding: EdgeInsets.zero,
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                      onTap: () => push(context, StatusPage(o.id)),
                      title: Text(headline(o), style: context.type.titleMedium),
                      subtitle: Text(
                        '${app.places.length > 1 && app.placeOf(o.theater) != null ? '${app.placeOf(o.theater)!.name}\n' : ''}'
                        'Order ${o.number}, ₹${o.total}\n${d.day}/${d.month}/${d.year}, ${clock(o.created)}',
                        style: context.type.bodyMedium,
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                    ),
                  );
                },
              ),
            ),
    );
  }
}
