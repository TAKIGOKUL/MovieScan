import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../app_state.dart';
import '../core/models.dart';
import 'art.dart';
import 'menu.dart';
import 'order.dart';
import 'parts.dart';
import 'staff.dart';
import 'theme.dart';

void push(BuildContext c, Widget page) =>
    Navigator.push(c, MaterialPageRoute<void>(builder: (_) => page));

class StartPage extends StatelessWidget {
  const StartPage({super.key});

  Future<void> _take(BuildContext context, Future<Seat?> finding) async {
    final app = Scope.read(context);
    final nav = Navigator.of(context);
    final seat = await finding;
    if (seat == null || !context.mounted) return;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ConfirmSeat(seat),
    );
    if (ok != true) return;
    app.sit(seat);
    await nav.push(MaterialPageRoute<void>(builder: (_) => const MenuPage()));
  }

  @override
  Widget build(BuildContext context) {
    final app = Scope.of(context), info = app.info;
    return Scaffold(
      appBar: AppBar(
        actions: [
          if (app.myOrders.isNotEmpty)
            TextButton(
              onPressed: () => push(context, const MyOrdersPage()),
              child: const Text('My orders'),
            ),
          const DimButton(),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            const OfflineBar(),
            Expanded(
              child: info == null
                  ? Center(
                      child: app.offline
                          ? Padding(
                              padding: const EdgeInsets.all(32),
                              child: Text(
                                'Check your Wi-Fi or mobile data. The menu opens as soon as you’re connected.',
                                textAlign: TextAlign.center,
                                style: context.type.bodyLarge,
                              ),
                            )
                          : const CircularProgressIndicator(semanticsLabel: 'Loading'),
                    )
                  : LayoutBuilder(
                      builder: (context, box) => SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minHeight: box.maxHeight),
                          child: Narrow(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  HallView(screen: info.screens.first, seat: _middle(info.screens.first)),
                                  const SizedBox(height: 32),
                                  if (app.places.length > 1)
                                    Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        Text(info.name, style: context.type.titleMedium),
                                        TextButton(
                                          onPressed: () => showModalBottomSheet<void>(
                                            context: context,
                                            isScrollControlled: true,
                                            useSafeArea: true,
                                            builder: (_) => const _ChooseTheater(),
                                          ),
                                          child: const Text('Change theater'),
                                        ),
                                      ],
                                    )
                                  else
                                    Text(info.name, style: context.type.titleMedium),
                                  const SizedBox(height: 6),
                                  Semantics(
                                    header: true,
                                    child: Text(
                                      'Snacks, brought to your seat',
                                      style: context.type.displaySmall,
                                      textScaler: headScale(context),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    'Scan the code on the back of the seat ahead of you.',
                                    style: context.type.bodyLarge!.copyWith(color: context.hues.soft),
                                  ),
                                  const SizedBox(height: 28),
                                  FilledButton.icon(
                                    onPressed: () => _take(
                                      context,
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute<Seat>(builder: (_) => const ScanPage()),
                                      ),
                                    ),
                                    icon: const Icon(Icons.qr_code_scanner_rounded),
                                    label: const Text('Scan seat code'),
                                  ),
                                  const SizedBox(height: 12),
                                  OutlinedButton(
                                    onPressed: () => _take(
                                      context,
                                      showModalBottomSheet<Seat>(
                                        context: context,
                                        isScrollControlled: true,
                                        useSafeArea: true,
                                        builder: (_) => const _TypeSeat(),
                                      ),
                                    ),
                                    child: const Text('Type seat number', textAlign: TextAlign.center),
                                  ),
                                  const SizedBox(height: 20),
                                  TextButton(
                                    onPressed: () => openStaff(context),
                                    child: Text(
                                      app.session == null ? 'Staff sign in' : 'Open staff screen',
                                      style: TextStyle(color: context.hues.soft),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  static String _middle(Screen s) => '${Screen.rowName(s.rows * 2 ~/ 3)}${(s.perRow / 3).ceil()}';
}

class _ConfirmSeat extends StatelessWidget {
  const _ConfirmSeat(this.seat);
  final Seat seat;
  @override
  Widget build(BuildContext context) {
    final info = Scope.of(context).info;
    final screen = info?.screens.where((s) => s.name == seat.screen).firstOrNull;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
        child: Narrow(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Are you in seat ${seat.seat}?', style: context.type.headlineMedium, textScaler: headScale(context)),
              const SizedBox(height: 4),
              Text(
                '${info == null ? '' : '${info.name}, '}${seat.screen}. We bring your order here.',
                style: context.type.bodyLarge!.copyWith(color: context.hues.soft),
              ),
              if (screen != null) ...[
                const SizedBox(height: 24),
                HallView(screen: screen, seat: seat.seat),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Yes, show the menu', textAlign: TextAlign.center),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('No, change seat'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChooseTheater extends StatelessWidget {
  const _ChooseTheater();
  @override
  Widget build(BuildContext context) {
    final app = Scope.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
        child: Narrow(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Which theater are you in?', style: context.type.headlineMedium, textScaler: headScale(context)),
              if (app.session != null) ...[
                const SizedBox(height: 4),
                Text(
                  'Changing theater signs this phone out of the staff screen.',
                  style: context.type.bodyLarge!.copyWith(color: context.hues.soft),
                ),
              ],
              const SizedBox(height: 18),
              for (final p in app.places)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Pick(
                    label: p.area.isEmpty ? p.name : '${p.name}, ${p.area}',
                    on: p.id == app.theater,
                    onTap: () => attempt(context, () async {
                      final nav = Navigator.of(context);
                      await app.chooseTheater(p.id);
                      if (context.mounted) nav.pop();
                    }),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TypeSeat extends StatefulWidget {
  const _TypeSeat();
  @override
  State<_TypeSeat> createState() => _TypeSeatState();
}

class _TypeSeatState extends State<_TypeSeat> {
  final _field = TextEditingController();
  String? _screen, _error;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    final app = Scope.read(context);
    try {
      final s = await app.findSeat(_screen ?? app.info!.screens.first.name, _field.text);
      if (mounted) Navigator.pop(context, s);
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screens = Scope.of(context).info!.screens;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(24, 28, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Narrow(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Where are you sitting?', style: context.type.headlineMedium, textScaler: headScale(context)),
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in screens)
                  Pick(
                    label: s.name,
                    on: (_screen ?? screens.first.name) == s.name,
                    onTap: () => setState(() => _screen = s.name),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _field,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              style: context.type.titleLarge,
              decoration: InputDecoration(
                labelText: 'Seat number',
                helperText: 'It’s on your ticket. For example, F12.',
                errorText: _error,
              ),
              onChanged: (_) => _error == null ? null : setState(() => _error = null),
              onSubmitted: (_) => _find(),
            ),
            const SizedBox(height: 18),
            BusyButton(label: 'Find my seat', onPressed: _find),
          ],
        ),
      ),
    );
  }
}

/// One choice out of several. Selected shows a tick, not just a colour.
class Pick extends StatelessWidget {
  const Pick({super.key, required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final h = context.hues;
    return Semantics(
      selected: on,
      button: true,
      child: Material(
        color: on ? h.accent : h.surface,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (on) ...[const Icon(Icons.check_rounded, size: 19, color: ink), const SizedBox(width: 6)],
                Flexible(
                  child: Text(label, style: context.type.labelLarge!.copyWith(color: on ? ink : h.text)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ScanPage extends StatefulWidget {
  const ScanPage({super.key});
  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  bool _busy = false;
  String _message = 'Point at the code on the seat ahead';
  String? _failed;

  Future<void> _read(BarcodeCapture c) async {
    final code = c.barcodes.isEmpty ? null : c.barcodes.first.rawValue;
    if (_busy || code == null || code == _failed) return;
    _busy = true;
    try {
      final seat = await Scope.read(context).findSeatByCode(code);
      if (mounted) Navigator.pop(context, seat);
    } on ApiError catch (e) {
      // Lost connections are worth retrying. A wrong code isn't.
      _failed = e is OfflineError ? null : code;
      if (mounted) setState(() => _message = e.message);
      await Future<void>.delayed(const Duration(seconds: 1));
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Scan seat code')),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: MobileScanner(
                  onDetect: _read,
                  errorBuilder: (context, error) => Container(
                    color: context.hues.surface,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(28),
                    child: Text(
                      error.errorCode == MobileScannerErrorCode.permissionDenied
                          ? 'Interval needs the camera to scan. Allow it in your phone’s settings, or go back and type your seat number.'
                          : 'The camera didn’t start. Go back and type your seat number instead.',
                      textAlign: TextAlign.center,
                      style: context.type.bodyLarge,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Semantics(
              liveRegion: true,
              child: Text(_message, textAlign: TextAlign.center, style: context.type.titleMedium),
            ),
          ),
        ],
      ),
    ),
  );
}
