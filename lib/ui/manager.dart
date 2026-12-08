import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:qr/qr.dart';

import '../app_state.dart';
import '../core/models.dart';
import 'art.dart';
import 'parts.dart';
import 'start.dart';
import 'theme.dart';

class ReportView extends StatefulWidget {
  const ReportView({super.key});
  @override
  State<ReportView> createState() => _ReportViewState();
}

class _ReportViewState extends State<ReportView> {
  int _days = 1;
  Report? _report;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    final days = _days;
    try {
      final r = Report.from(await Scope.read(context).call('report', {'days': days}));
      if (mounted && days == _days) {
        setState(() {
          _report = r;
          _error = null;
        });
      }
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = Scope.of(context), r = _report;
    return RefreshIndicator(
      onRefresh: _load,
      child: Narrow(
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (d, l) in const [(1, 'Today'), (7, '7 days'), (30, '30 days')])
                  Pick(
                    label: l,
                    on: _days == d,
                    onTap: () {
                      setState(() => _days = d);
                      _load();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 22),
            if (_error != null) ...[
              Text(_error!, style: context.type.bodyLarge),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(onPressed: _load, child: const Text('Try again')),
              ),
            ] else if (r == null)
              const Center(child: CircularProgressIndicator(semanticsLabel: 'Loading'))
            else ...[
              Text('₹${r.sales} in sales', style: context.type.displaySmall, textScaler: headScale(context)),
              if (app.info?.testPayments ?? false)
                Text('These are test payments. No money was collected.', style: context.type.bodyMedium),
              const SizedBox(height: 14),
              AmountRow('Orders', '${r.orders}'),
              AmountRow('Average order', r.orders == 0 ? '–' : '₹${(r.sales / r.orders).round()}'),
              AmountRow('Discounts given', '₹${r.discounts}'),
              AmountRow('Average time to seat', r.minutes == null ? '–' : '${r.minutes!.toStringAsFixed(1)} min'),
              const SizedBox(height: 24),
              Text('Most ordered', style: context.type.titleLarge),
              const SizedBox(height: 6),
              if (r.top.isEmpty) Text('This fills in after the first order.', style: context.type.bodyMedium),
              for (final t in r.top) AmountRow(t.name, '${t.qty}'),
              if (r.refundsDue.isNotEmpty) ...[
                const SizedBox(height: 24),
                Text('Refunds to give', style: context.type.titleLarge),
                const SizedBox(height: 4),
                Text('Return the money first, then mark it here.', style: context.type.bodyMedium),
                for (final o in r.refundsDue)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text('Order ${o.number}, seat ${o.seat}\n₹${o.total}', style: context.type.bodyLarge),
                        ),
                        TextButton(
                          onPressed: () async {
                            await attempt(context, () => app.act('refunded', {'id': o.id}));
                            await _load();
                          },
                          child: const Text('Mark refunded'),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class MenuEditor extends StatelessWidget {
  const MenuEditor({super.key});
  @override
  Widget build(BuildContext context) {
    final items = Scope.of(context).info?.items ?? const <MenuItem>[];
    return Narrow(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          FilledButton(onPressed: () => push(context, const ItemPage()), child: const Text('Add item')),
          const SizedBox(height: 12),
          for (final i in items)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              leading: FoodArt(i.art, size: 52, faded: !i.available),
              title: Text(i.name, style: context.type.titleMedium),
              subtitle: Text(
                '${i.category}, ${i.sizes.map((s) => '₹${s.price}').join(' and ')}${i.available ? '' : ', sold out'}',
                style: context.type.bodyMedium,
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => push(context, ItemPage(item: i)),
            ),
        ],
      ),
    );
  }
}

class ItemPage extends StatefulWidget {
  const ItemPage({super.key, this.item});
  final MenuItem? item;
  @override
  State<ItemPage> createState() => _ItemPageState();
}

class _ItemPageState extends State<ItemPage> {
  late final i = widget.item;
  late final _name = TextEditingController(text: i?.name);
  late final _note = TextEditingController(text: i?.note);
  late final _category = TextEditingController(text: i?.category ?? 'Snacks');
  late final _sizes = [
    for (final s in i?.sizes ?? const [SizeOption('', 0)])
      (TextEditingController(text: s.name), TextEditingController(text: s.price == 0 ? '' : '${s.price}')),
  ];
  late String _art = i?.art ?? artNames.first;
  late bool _veg = i?.veg ?? true;

  @override
  void dispose() {
    for (final c in [_name, _note, _category, for (final s in _sizes) ...[s.$1, s.$2]]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final app = Scope.read(context), nav = Navigator.of(context);
    if (_sizes.length > 1 && _sizes.any((s) => s.$1.text.trim().isEmpty)) {
      say(context, 'Name each size, like Regular and Large.');
      return;
    }
    final ok = await attempt(
      context,
      () => app.act('saveItem', {
        'id': i?.id,
        'name': _name.text.trim(),
        'note': _note.text.trim(),
        'category': _category.text.trim(),
        'art': _art,
        'veg': _veg,
        'available': i?.available ?? true,
        'sizes': [
          for (final s in _sizes) {'name': s.$1.text.trim(), 'price': int.tryParse(s.$2.text.trim()) ?? 0},
        ],
      }),
    );
    if (ok) nav.pop();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(i == null ? 'Add item' : 'Edit item')),
    body: Narrow(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'Name')),
          const SizedBox(height: 20),
          TextField(
            controller: _note,
            decoration: const InputDecoration(labelText: 'Short description', helperText: 'Optional'),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _category,
            decoration: const InputDecoration(labelText: 'Section', helperText: 'Like Snacks or Drinks'),
          ),
          const SizedBox(height: 20),
          Text('Price', style: context.type.titleLarge),
          const SizedBox(height: 8),
          for (final (n, s) in _sizes.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  if (_sizes.length > 1) ...[
                    Expanded(
                      flex: 3,
                      child: TextField(controller: s.$1, decoration: const InputDecoration(labelText: 'Size')),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: s.$2,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Price', prefixText: '₹'),
                    ),
                  ),
                  if (_sizes.length > 1)
                    IconButton(
                      tooltip: 'Remove this size',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => setState(() => _sizes.removeAt(n)),
                    ),
                ],
              ),
            ),
          if (_sizes.length < 4)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() => _sizes.add((TextEditingController(), TextEditingController()))),
                child: const Text('Add another size'),
              ),
            ),
          const SizedBox(height: 12),
          Text('Picture', style: context.type.titleLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final a in artNames)
                Semantics(
                  button: true,
                  selected: a == _art,
                  label: a,
                  child: GestureDetector(
                    onTap: () => setState(() => _art = a),
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(width: 3, color: a == _art ? context.hues.text : Colors.transparent),
                      ),
                      child: FoodArt(a, size: 60),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            value: _veg,
            onChanged: (v) => setState(() => _veg = v),
            title: Text('Vegetarian', style: context.type.bodyLarge),
            contentPadding: EdgeInsets.zero,
          ),
          const SizedBox(height: 16),
          BusyButton(label: 'Save item', onPressed: _save),
          if (i != null)
            TextButton(
              onPressed: () async {
                final app = Scope.read(context), nav = Navigator.of(context);
                if (await confirm(
                      context,
                      'Delete ${i!.name}?',
                      'It leaves the menu for good. Past orders keep it.',
                      'Delete item',
                      'Keep item',
                    ) &&
                    context.mounted &&
                    await attempt(context, () => app.act('deleteItem', {'id': i!.id}))) {
                  nav.pop();
                }
              },
              child: Text('Delete item', style: TextStyle(color: context.hues.bad)),
            ),
        ],
      ),
    ),
  );
}

class SetupView extends StatelessWidget {
  const SetupView({super.key});

  @override
  Widget build(BuildContext context) {
    final app = Scope.of(context), info = app.info;
    if (info == null) return const SizedBox.shrink();
    Widget row(String title, String sub, Widget page) => ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      title: Text(title, style: context.type.titleMedium),
      subtitle: Text(sub, style: context.type.bodyMedium),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => push(context, page),
    );
    return Narrow(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            value: !info.paused,
            onChanged: (v) => attempt(context, () => app.act('settings', {'paused': !v})),
            title: Text('Taking orders', style: context.type.titleMedium),
            subtitle: Text(
              info.paused ? 'Customers can look but not order' : 'Turn off when the kitchen can’t keep up',
              style: context.type.bodyMedium,
            ),
          ),
          row('Seat codes', 'See or print the QR code for every seat', const CodesPage()),
          row('Look and message', '${info.name}, ${accents[info.accent].name.toLowerCase()}', const BrandPage()),
          row(
            'Offers',
            [
              for (final t in info.tiers) '${t.percent}% over ₹${t.spend}',
              if (info.birthday.amount > 0) 'birthday ₹${info.birthday.amount}',
            ].join(', '),
            const OffersPage(),
          ),
          row(
            'Screens and seats',
            [for (final s in info.screens) '${s.name}: ${s.rows * s.perRow}'].join(', '),
            const ScreensPage(),
          ),
          row('Staff PINs', info.defaultPins ? 'Change the demo PINs before real use' : 'Change a PIN', const PinsPage()),
          row('Delete a customer’s details', 'When someone asks you to remove their birthday', const ForgetPage()),
        ],
      ),
    );
  }
}

/// A page of fields with one save button.
class _Form extends StatelessWidget {
  const _Form({required this.title, required this.children, required this.onSave, this.save = 'Save'});
  final String title, save;
  final List<Widget> children;
  final Future<void> Function() onSave;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: Narrow(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          ...children,
          const SizedBox(height: 24),
          BusyButton(
            label: save,
            onPressed: () async {
              final nav = Navigator.of(context);
              if (await attempt(context, onSave)) nav.pop();
            },
          ),
        ],
      ),
    ),
  );
}

Widget _number(TextEditingController c, String label, {String? prefix, String? suffix}) => TextField(
  controller: c,
  keyboardType: TextInputType.number,
  decoration: InputDecoration(labelText: label, prefixText: prefix, suffixText: suffix),
);

int _int(TextEditingController c, String what) =>
    int.tryParse(c.text.trim()) ?? (throw ApiError('Enter a whole number for $what.'));

class BrandPage extends StatefulWidget {
  const BrandPage({super.key});
  @override
  State<BrandPage> createState() => _BrandPageState();
}

class _BrandPageState extends State<BrandPage> {
  late final info = Scope.read(context).info!;
  late final _name = TextEditingController(text: info.name);
  late final _ad = TextEditingController(text: info.ad);
  late int _accent = info.accent;

  @override
  void dispose() {
    _name.dispose();
    _ad.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Form(
    title: 'Look and message',
    onSave: () => Scope.read(context).act('settings', {'name': _name.text, 'ad': _ad.text, 'accent': _accent}),
    children: [
      TextField(controller: _name, decoration: const InputDecoration(labelText: 'Theater name')),
      const SizedBox(height: 20),
      Text('Colour', style: context.type.titleLarge),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (n, a) in accents.indexed)
            Semantics(
              button: true,
              selected: n == _accent,
              child: Material(
                color: a.color,
                shape: StadiumBorder(
                  side: BorderSide(width: 3, color: n == _accent ? context.hues.text : Colors.transparent),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => setState(() => _accent = n),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    child: Text(a.name, style: context.type.labelLarge!.copyWith(color: ink)),
                  ),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 24),
      TextField(
        controller: _ad,
        minLines: 2,
        maxLines: 4,
        maxLength: 140,
        decoration: const InputDecoration(
          labelText: 'Message or advert',
          helperText: 'Shown under each customer’s order. Leave empty to hide it.',
        ),
      ),
    ],
  );
}

class OffersPage extends StatefulWidget {
  const OffersPage({super.key});
  @override
  State<OffersPage> createState() => _OffersPageState();
}

class _OffersPageState extends State<OffersPage> {
  late final info = Scope.read(context).info!;
  late final _tiers = [
    for (final t in info.tiers)
      (TextEditingController(text: '${t.spend}'), TextEditingController(text: '${t.percent}')),
  ];
  late final _amount = TextEditingController(text: '${info.birthday.amount}');
  late final _min = TextEditingController(text: '${info.birthday.minSpend}');

  @override
  void dispose() {
    for (final c in [_amount, _min, for (final t in _tiers) ...[t.$1, t.$2]]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Form(
    title: 'Offers',
    onSave: () => Scope.read(context).act('settings', {
      'tiers': [
        for (final t in _tiers) {'spend': _int(t.$1, 'the spend'), 'percent': _int(t.$2, 'the discount')},
      ],
      'birthday': {'amount': _int(_amount, 'the birthday discount'), 'minSpend': _int(_min, 'the minimum spend')},
    }),
    children: [
      Text('Customers get the one offer that saves them the most.', style: context.type.bodyMedium),
      const SizedBox(height: 16),
      Text('Spend more, save more', style: context.type.titleLarge),
      const SizedBox(height: 8),
      for (final (n, t) in _tiers.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              Expanded(child: _number(t.$1, 'Spend', prefix: '₹')),
              const SizedBox(width: 10),
              Expanded(child: _number(t.$2, 'Discount', suffix: '%')),
              IconButton(
                tooltip: 'Remove this offer',
                icon: const Icon(Icons.close_rounded),
                onPressed: () => setState(() => _tiers.removeAt(n)),
              ),
            ],
          ),
        ),
      if (_tiers.length < 4)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => setState(() => _tiers.add((TextEditingController(), TextEditingController()))),
            child: const Text('Add an offer'),
          ),
        ),
      const SizedBox(height: 16),
      Text('Birthday treat', style: context.type.titleLarge),
      const SizedBox(height: 4),
      Text('Enter 0 off to turn it off.', style: context.type.bodyMedium),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(child: _number(_amount, 'Amount off', prefix: '₹')),
          const SizedBox(width: 10),
          Expanded(child: _number(_min, 'Minimum spend', prefix: '₹')),
        ],
      ),
    ],
  );
}

class ScreensPage extends StatefulWidget {
  const ScreensPage({super.key});
  @override
  State<ScreensPage> createState() => _ScreensPageState();
}

class _ScreensPageState extends State<ScreensPage> {
  static List<TextEditingController> _row(String name, String rows, String seats) => [
    TextEditingController(text: name),
    TextEditingController(text: rows),
    TextEditingController(text: seats),
  ];
  late final _screens = [
    for (final s in Scope.read(context).info!.screens) _row(s.name, '${s.rows}', '${s.perRow}'),
  ];

  @override
  void dispose() {
    for (final c in _screens.expand((s) => s)) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Form(
    title: 'Screens and seats',
    onSave: () => Scope.read(context).act('settings', {
      'screens': [
        for (final s in _screens)
          {'name': s[0].text.trim(), 'rows': _int(s[1], 'rows'), 'perRow': _int(s[2], 'seats in a row')},
      ],
    }),
    children: [
      Text(
        'Row A is nearest the screen. Printed codes keep working unless you rename the screen.',
        style: context.type.bodyMedium,
      ),
      const SizedBox(height: 16),
      for (final (n, s) in _screens.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(controller: s[0], decoration: const InputDecoration(labelText: 'Screen name')),
                  ),
                  if (_screens.length > 1)
                    IconButton(
                      tooltip: 'Remove this screen',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => setState(() => _screens.removeAt(n)),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _number(s[1], 'Rows')),
                  const SizedBox(width: 10),
                  Expanded(child: _number(s[2], 'Seats in a row')),
                ],
              ),
            ],
          ),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          onPressed: () => setState(() => _screens.add(_row('Screen ${_screens.length + 1}', '10', '14'))),
          child: const Text('Add a screen'),
        ),
      ),
    ],
  );
}

class PinsPage extends StatefulWidget {
  const PinsPage({super.key});
  @override
  State<PinsPage> createState() => _PinsPageState();
}

class _PinsPageState extends State<PinsPage> {
  final _pins = {for (final r in ['kitchen', 'runner', 'manager']) r: TextEditingController()};

  @override
  void dispose() {
    for (final c in _pins.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Form(
    title: 'Staff PINs',
    save: 'Save PINs',
    onSave: () => Scope.read(context).act('settings', {
      'pins': {
        for (final e in _pins.entries)
          if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(),
      },
    }),
    children: [
      Text(
        'Use 4 to 8 digits. Leave a box empty to keep that PIN. Kitchen and delivery staff must sign in again after a change.',
        style: context.type.bodyMedium,
      ),
      const SizedBox(height: 16),
      for (final (r, l) in const [('kitchen', 'New kitchen PIN'), ('runner', 'New delivery PIN'), ('manager', 'New manager PIN')])
        Padding(padding: const EdgeInsets.only(bottom: 12), child: _number(_pins[r]!, l)),
    ],
  );
}

class ForgetPage extends StatefulWidget {
  const ForgetPage({super.key});
  @override
  State<ForgetPage> createState() => _ForgetPageState();
}

class _ForgetPageState extends State<ForgetPage> {
  final _phone = TextEditingController();

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Form(
    title: 'Delete details',
    save: 'Delete details',
    onSave: () => Scope.read(context).act('removeCustomer', {'phone': _phone.text}),
    children: [
      Text('This deletes the saved number and birthday. Their orders stay in your sales.', style: context.type.bodyMedium),
      const SizedBox(height: 16),
      TextField(
        controller: _phone,
        keyboardType: TextInputType.phone,
        decoration: const InputDecoration(labelText: 'Customer’s mobile number'),
      ),
    ],
  );
}

typedef SeatCode = ({String seat, String code});

class CodesPage extends StatefulWidget {
  const CodesPage({super.key});
  @override
  State<CodesPage> createState() => _CodesPageState();
}

class _CodesPageState extends State<CodesPage> {
  late String _screen = Scope.read(context).info!.screens.first.name;
  List<SeatCode> _codes = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final app = Scope.read(context), screen = _screen;
    await attempt(context, () async {
      final r = await app.call('tokens', {'screen': screen});
      if (!mounted || screen != _screen) return;
      setState(
        () => _codes = [
          for (final s in r['seats'] as List)
            (seat: s['seat'] as String, code: app.codeFor(s['t'] as String)),
        ],
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = Scope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Seat codes')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in app.info!.screens)
                Pick(
                  label: s.name,
                  on: s.name == _screen,
                  onTap: () {
                    setState(() {
                      _screen = s.name;
                      _codes = [];
                    });
                    _load();
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (app.server.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                'These are demo codes and only work on this phone. Connect to a server before printing stickers.',
                style: context.type.bodyMedium,
              ),
            ),
          BusyButton(
            label: 'Print all codes',
            onPressed: _codes.isEmpty
                ? null
                : () async {
                    final name = app.info!.name, screen = _screen, codes = _codes;
                    try {
                      await Printing.layoutPdf(
                        name: '$screen seat codes',
                        onLayout: (_) => stickerSheet(name, screen, codes),
                      );
                    } catch (_) {
                      if (context.mounted) say(context, 'Printing didn’t start. Try again.');
                    }
                  },
          ),
          const SizedBox(height: 20),
          Text('Tap a seat to see its code', style: context.type.titleLarge),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final c in _codes)
                SizedBox(
                  width: 58,
                  height: 48,
                  child: Material(
                    color: context.hues.surface,
                    borderRadius: BorderRadius.circular(12),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => showDialog<void>(
                        context: context,
                        builder: (_) => AlertDialog(
                          title: Text('Seat ${c.seat}'),
                          content: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Always dark on white, or cameras struggle to read it.
                              Container(
                                color: Colors.white,
                                padding: const EdgeInsets.all(16),
                                child: CustomPaint(size: const Size.square(220), painter: QrPainter(c.code)),
                              ),
                              const SizedBox(height: 14),
                              Text(whereToStick(c.seat), textAlign: TextAlign.center),
                            ],
                          ),
                        ),
                      ),
                      child: Center(child: Text(c.seat, style: context.type.labelLarge, textScaler: TextScaler.noScaling)),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The code for F12 goes on the back of E12, so spell that out for whoever sticks it.
String whereToStick(String seat) => seat[0] == 'A'
    ? 'Stick on the armrest of $seat'
    : 'Stick on the back of ${String.fromCharCode(seat.codeUnitAt(0) - 1)}${seat.substring(1)}';

class QrPainter extends CustomPainter {
  QrPainter(this.data);
  final String data;
  late final _image = QrImage(
    QrCode.fromData(data: data, errorCorrectLevel: QrErrorCorrectLevel.M),
  );

  @override
  void paint(Canvas c, Size s) {
    final n = _image.moduleCount, d = s.width / n, p = Paint()..color = Colors.black;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (_image.isDark(y, x)) c.drawRect(Rect.fromLTWH(x * d, y * d, d + .4, d + .4), p);
      }
    }
  }

  @override
  bool shouldRepaint(QrPainter old) => old.data != data;
}

Future<Uint8List> stickerSheet(String theater, String screen, List<SeatCode> codes) async {
  final font = pw.Font.ttf(await rootBundle.load('assets/fonts/Baloo2.ttf'));
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: font));
  const perPage = 12;
  for (var i = 0; i < codes.length; i += perPage) {
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (_) => pw.GridView(
          crossAxisCount: 3,
          childAspectRatio: 1.08,
          children: [
            for (final c in codes.skip(i).take(perPage))
              pw.Container(
                padding: const pw.EdgeInsets.all(8),
                decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400, width: .5)),
                child: pw.Column(
                  mainAxisAlignment: pw.MainAxisAlignment.center,
                  children: [
                    pw.Text(theater, style: const pw.TextStyle(fontSize: 10), maxLines: 1),
                    pw.Text('Snacks to seat ${c.seat}', style: const pw.TextStyle(fontSize: 15)),
                    pw.SizedBox(height: 4),
                    pw.BarcodeWidget(
                      barcode: pw.Barcode.qrCode(errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium),
                      data: c.code,
                      width: 96,
                      height: 96,
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text('Scan with the Interval app', style: const pw.TextStyle(fontSize: 9)),
                    pw.Text(
                      '$screen. ${whereToStick(c.seat)}',
                      style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
  return doc.save();
}
