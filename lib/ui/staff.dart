import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../core/models.dart';
import 'manager.dart';
import 'parts.dart';
import 'start.dart';
import 'theme.dart';

Future<void> openStaff(BuildContext context) async {
  final app = Scope.read(context), nav = Navigator.of(context);
  app.openStaff(true);
  await nav.push(MaterialPageRoute<void>(builder: (_) => const StaffPage()));
  app.openStaff(false);
}

class StaffPage extends StatelessWidget {
  const StaffPage({super.key});
  @override
  Widget build(BuildContext context) {
    final app = Scope.of(context);
    return switch (app.session == null ? null : app.role) {
      'manager' => const _ManagerHome(),
      'runner' => const _Shell(title: 'Deliver', child: RunnerView()),
      'kitchen' => const _Shell(title: 'Kitchen', stock: true, child: KitchenView()),
      _ => const _SignIn(),
    };
  }
}

class _SignIn extends StatefulWidget {
  const _SignIn();
  @override
  State<_SignIn> createState() => _SignInState();
}

class _SignInState extends State<_SignIn> {
  final _pin = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    try {
      await Scope.read(context).login(_pin.text.trim());
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = Scope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Staff sign in'), actions: const [DimButton(), SizedBox(width: 8)]),
      body: Narrow(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          children: [
            TextField(
              controller: _pin,
              obscureText: true,
              keyboardType: TextInputType.number,
              style: context.type.titleLarge,
              decoration: InputDecoration(
                labelText: 'PIN',
                helperText: 'Your PIN opens the kitchen, delivery or manager screen${app.info == null ? '' : ' at ${app.info!.name}'}.',
                errorText: _error,
              ),
              onSubmitted: (_) => _go(),
            ),
            const SizedBox(height: 16),
            BusyButton(label: 'Sign in', onPressed: _go),
            if (app.server.isEmpty && (app.info?.defaultPins ?? false)) ...[
              const SizedBox(height: 24),
              Panel(
                child: Text(
                  'Demo PINs\nKitchen 1111\nDelivery 2222\nManager 9999\n\nThis note goes away once the manager changes all three.',
                  style: context.type.bodyLarge,
                ),
              ),
            ],
            const SizedBox(height: 24),
            Text(
              app.server.isEmpty
                  ? 'This phone is running its own demo theater. Connect to a server to share orders between phones.'
                  : 'Connected to ${app.server}',
              style: context.type.bodyMedium,
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => showDialog<void>(context: context, builder: (_) => const _ServerDialog()),
                child: Text(app.server.isEmpty ? 'Connect to a server' : 'Change server'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ServerDialog extends StatefulWidget {
  const _ServerDialog();
  @override
  State<_ServerDialog> createState() => _ServerDialogState();
}

class _ServerDialogState extends State<_ServerDialog> {
  late final _field = TextEditingController(text: Scope.read(context).server);
  String? _error;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  Future<void> _connect(String to) async {
    try {
      await Scope.read(context).connect(to);
      if (mounted) Navigator.pop(context);
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Theater server'),
    content: SingleChildScrollView(
      child: TextField(
        controller: _field,
        keyboardType: TextInputType.url,
        autocorrect: false,
        decoration: InputDecoration(
          labelText: 'Address',
          hintText: '192.168.1.5:8080',
          helperText: 'The server shows this when it starts.',
          errorText: _error,
        ),
      ),
    ),
    actions: [
      if (Scope.read(context).server.isNotEmpty)
        TextButton(onPressed: () => _connect(''), child: const Text('Use demo')),
      TextButton(
        onPressed: () => _field.text.trim().isEmpty
            ? setState(() => _error = 'Type the server’s address.')
            : _connect(_field.text),
        child: const Text('Connect'),
      ),
    ],
  );
}

class _Shell extends StatelessWidget {
  const _Shell({required this.title, required this.child, this.stock = false, this.bar});
  final String title;
  final Widget child;
  final bool stock;
  final Widget? bar;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(title),
      actions: [
        if (stock)
          TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const StockPage()),
            ),
            child: Text('Sold out', textScaler: headScale(context)),
          ),
        const DimButton(),
        IconButton(
          tooltip: 'Sign out',
          icon: const Icon(Icons.logout_rounded),
          onPressed: () async {
            final app = Scope.read(context);
            if (await confirm(
              context,
              'Sign out?',
              'This phone will stop showing and sounding new orders.',
              'Sign out',
              'Stay signed in',
            )) {
              await app.logout();
            }
          },
        ),
        const SizedBox(width: 8),
      ],
    ),
    bottomNavigationBar: bar,
    body: Column(
      children: [
        const OfflineBar(),
        Expanded(child: child),
      ],
    ),
  );
}

class _ManagerHome extends StatefulWidget {
  const _ManagerHome();
  @override
  State<_ManagerHome> createState() => _ManagerHomeState();
}

class _ManagerHomeState extends State<_ManagerHome> {
  int _tab = 0;
  @override
  Widget build(BuildContext context) => _Shell(
    title: const ['Today', 'Kitchen', 'Deliver', 'Menu', 'Setup'][_tab],
    stock: _tab == 1,
    bar: NavigationBar(
      selectedIndex: _tab,
      onDestinationSelected: (i) => setState(() => _tab = i),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.bar_chart_rounded), label: 'Today'),
        NavigationDestination(icon: Icon(Icons.soup_kitchen_outlined), label: 'Kitchen'),
        NavigationDestination(icon: Icon(Icons.directions_walk_rounded), label: 'Deliver'),
        NavigationDestination(icon: Icon(Icons.restaurant_menu_rounded), label: 'Menu'),
        NavigationDestination(icon: Icon(Icons.tune_rounded), label: 'Setup'),
      ],
    ),
    child: const [ReportView(), KitchenView(), RunnerView(), MenuEditor(), SetupView()][_tab],
  );
}

class KitchenView extends StatefulWidget {
  const KitchenView({super.key});
  @override
  State<KitchenView> createState() => _KitchenViewState();
}

class _KitchenViewState extends State<KitchenView> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final q = Scope.of(context).queue;
    final groups = [
      ('New', 'New orders appear here with a sound.', [
        for (final o in q) if (o.status == Status.placed && !o.atInterval) o,
      ]),
      ('Interval', 'Orders booked for the interval wait here.', [
        for (final o in q) if (o.status == Status.placed && o.atInterval) o,
      ]),
      ('Making', 'Start an order and it moves here.', [
        for (final o in q) if (o.status == Status.preparing) o,
      ]),
    ];
    Widget list(int i) => groups[i].$3.isEmpty
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Text(groups[i].$2, textAlign: TextAlign.center, style: context.type.bodyLarge),
            ),
          )
        : ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            itemCount: groups[i].$3.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (_, n) => Ticket(groups[i].$3[n], key: ValueKey(groups[i].$3[n].id)),
          );

    return LayoutBuilder(
      builder: (context, box) => box.maxWidth >= 820
          ? Row(
              children: [
                for (var i = 0; i < 3; i++)
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 4, 16, 8),
                          child: Text('${groups[i].$1}, ${groups[i].$3.length}', style: context.type.titleLarge),
                        ),
                        Expanded(child: list(i)),
                      ],
                    ),
                  ),
              ],
            )
          : Column(
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Row(
                    spacing: 8,
                    children: [
                      for (var i = 0; i < 3; i++)
                        Pick(
                          label: '${groups[i].$1} ${groups[i].$3.length}',
                          on: _tab == i,
                          onTap: () => setState(() => _tab = i),
                        ),
                    ],
                  ),
                ),
                Expanded(child: list(_tab)),
              ],
            ),
    );
  }
}

class Ticket extends StatelessWidget {
  const Ticket(this.order, {super.key});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final app = Scope.read(context), h = context.hues, o = order;
    final waited = DateTime.now().millisecondsSinceEpoch - o.times['placed']!;
    final mins = waited ~/ 60000;
    final late = !o.atInterval && mins >= 10;
    final (label, next) = switch (o.status) {
      Status.placed => ('Start making', Status.preparing),
      Status.preparing => ('Ready to deliver', Status.ready),
      _ => ('Delivered', Status.delivered),
    };
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Seat ${o.seat}', style: context.type.headlineMedium, textScaler: headScale(context)),
                    Text('${o.screen}, order ${o.number}', style: context.type.bodyMedium),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                mins < 1 ? 'Just now' : '${late ? 'Late, ' : ''}$mins min',
                style: context.type.labelLarge!.copyWith(color: late ? h.bad : h.soft),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final l in o.lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('${l.qty} × ${l.label}', style: context.type.titleMedium),
            ),
          const SizedBox(height: 12),
          BusyButton(label: label, onPressed: () => attempt(context, () => app.advance(o, next))),
          if (app.role != 'runner')
            TextButton(
              onPressed: () async {
                if (await confirm(
                      context,
                      'Cancel order ${o.number}?',
                      'Seat ${o.seat} will see it’s cancelled, and ₹${o.total} goes on the manager’s refund list.',
                      'Cancel order',
                      'Keep order',
                    ) &&
                    context.mounted) {
                  await attempt(context, () => app.act('cancel', {'id': o.id}));
                }
              },
              child: Text(o.status == Status.ready ? 'Can’t deliver this' : 'Can’t make this', style: TextStyle(color: h.soft)),
            ),
        ],
      ),
    );
  }
}

/// Ready orders in walking order: one screen at a time, row by row.
class RunnerView extends StatelessWidget {
  const RunnerView({super.key});

  @override
  Widget build(BuildContext context) {
    final ready = [for (final o in Scope.of(context).queue) if (o.status == Status.ready) o];
    if (ready.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Text(
            'Nothing to deliver yet. You’ll hear a sound when an order is ready.',
            textAlign: TextAlign.center,
            style: context.type.bodyLarge,
          ),
        ),
      );
    }
    int seatNo(Order o) => int.parse(o.seat.substring(1));
    ready.sort((a, b) {
      final s = a.screen.compareTo(b.screen);
      if (s != 0) return s;
      final r = a.seat[0].compareTo(b.seat[0]);
      return r != 0 ? r : seatNo(a).compareTo(seatNo(b));
    });
    return Narrow(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          for (final (i, o) in ready.indexed) ...[
            if (i == 0 || ready[i - 1].screen != o.screen)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 14, 4, 10),
                child: Semantics(header: true, child: Text(o.screen, style: context.type.titleLarge)),
              ),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Ticket(o, key: ValueKey(o.id)),
            ),
          ],
        ],
      ),
    );
  }
}

class StockPage extends StatelessWidget {
  const StockPage({super.key});
  @override
  Widget build(BuildContext context) {
    final app = Scope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('What’s available')),
      body: Narrow(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
              child: Text('Turn an item off when it runs out. Customers see it as sold out.', style: context.type.bodyMedium),
            ),
            for (final i in app.info?.items ?? const <MenuItem>[])
              SwitchListTile(
                value: i.available,
                onChanged: (v) => attempt(context, () => app.act('available', {'id': i.id, 'available': v})),
                title: Text(i.name, style: context.type.titleMedium),
                subtitle: i.available ? null : Text('Sold out', style: context.type.bodyMedium),
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              ),
          ],
        ),
      ),
    );
  }
}
