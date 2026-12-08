import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../core/models.dart';
import 'theme.dart';

void say(BuildContext context, String message) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(message)));

/// Headings are large already, so they grow less than body text. Otherwise
/// words split in half on small phones with the biggest text setting.
TextScaler headScale(BuildContext c) => MediaQuery.textScalerOf(c).clamp(maxScaleFactor: 1.35);

/// Runs [work] and shows any problem in plain words. True when it worked.
Future<bool> attempt(BuildContext context, Future<void> Function() work) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await work();
    return true;
  } on ApiError catch (e) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(e.message)));
    return false;
  }
}

/// A button that shows it's working and can't be tapped twice.
class BusyButton extends StatefulWidget {
  const BusyButton({super.key, required this.label, required this.onPressed, this.outlined = false});
  final String label;
  final Future<void> Function()? onPressed;
  final bool outlined;
  @override
  State<BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<BusyButton> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final child = _busy
        ? const SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5, semanticsLabel: 'Working'),
          )
        : Text(widget.label, textAlign: TextAlign.center);
    final tap = _busy || widget.onPressed == null ? null : _run;
    return widget.outlined
        ? OutlinedButton(onPressed: tap, child: child)
        : FilledButton(onPressed: tap, child: child);
  }
}

class Stepper2 extends StatelessWidget {
  const Stepper2({super.key, required this.name, required this.qty, required this.onChange});
  final String name;
  final int qty;
  final void Function(int by) onChange;

  @override
  Widget build(BuildContext context) {
    final h = context.hues;
    Widget b(IconData i, String tip, int by) => IconButton(
      onPressed: qty + by > 20 ? null : () => onChange(by),
      icon: Icon(i),
      tooltip: tip,
      color: h.text,
      constraints: const BoxConstraints.tightFor(width: 48, height: 48),
    );
    if (qty == 0) {
      return IconButton.filled(
        onPressed: () => onChange(1),
        icon: const Icon(Icons.add_rounded),
        tooltip: 'Add $name',
        constraints: const BoxConstraints.tightFor(width: 48, height: 48),
      );
    }
    return DecoratedBox(
      decoration: ShapeDecoration(color: h.raised, shape: const StadiumBorder()),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          b(Icons.remove_rounded, 'Remove one $name', -1),
          Semantics(
            liveRegion: true,
            label: '$qty $name in your order',
            excludeSemantics: true,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 22),
              child: Text('$qty', style: context.type.titleMedium, textAlign: TextAlign.center),
            ),
          ),
          b(Icons.add_rounded, 'Add one $name', 1),
        ],
      ),
    );
  }
}

/// India's veg and non-veg marks. Shape differs as well as colour.
class VegMark extends StatelessWidget {
  const VegMark(this.veg, {super.key});
  final bool veg;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = veg
        ? (dark ? const Color(0xFF8ED9A3) : const Color(0xFF23763B))
        : (dark ? const Color(0xFFFFA59D) : const Color(0xFFA83A2C));
    return Semantics(
      label: veg ? 'Vegetarian' : 'Not vegetarian',
      child: Container(
        width: 17,
        height: 17,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border.all(color: c, width: 1.6),
          borderRadius: BorderRadius.circular(4),
        ),
        child: veg
            ? Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: c, shape: BoxShape.circle),
              )
            : CustomPaint(size: const Size(9, 8), painter: _Triangle(c)),
      ),
    );
  }
}

class _Triangle extends CustomPainter {
  _Triangle(this.color);
  final Color color;
  @override
  void paint(Canvas c, Size s) => c.drawPath(
    Path()..addPolygon([Offset(s.width / 2, 0), Offset(s.width, s.height), Offset(0, s.height)], true),
    Paint()..color = color,
  );
  @override
  bool shouldRepaint(_Triangle old) => old.color != color;
}

class DimButton extends StatelessWidget {
  const DimButton({super.key});
  @override
  Widget build(BuildContext context) {
    final app = Scope.of(context);
    return IconButton(
      onPressed: app.toggleDim,
      tooltip: app.isDim ? 'Use light colours' : 'Use dark colours',
      icon: Icon(app.isDim ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
    );
  }
}

class OfflineBar extends StatelessWidget {
  const OfflineBar({super.key});
  @override
  Widget build(BuildContext context) {
    if (!Scope.of(context).offline) return const SizedBox.shrink();
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        color: context.hues.raised,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Text('No connection to the theater. Trying again…', style: context.type.labelLarge),
      ),
    );
  }
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(18)});
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Material(
    color: context.hues.surface,
    borderRadius: BorderRadius.circular(22),
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: padding, child: child),
  );
}

class AmountRow extends StatelessWidget {
  const AmountRow(this.label, this.amount, {super.key, this.strong = false});
  final String label, amount;
  final bool strong;
  @override
  Widget build(BuildContext context) {
    final s = strong ? context.type.titleLarge : context.type.bodyLarge;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: s)),
          const SizedBox(width: 12),
          Text(amount, style: s),
        ],
      ),
    );
  }
}

/// Keeps text comfortable to read on tablets.
class Narrow extends StatelessWidget {
  const Narrow({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 600), child: child),
  );
}

Future<bool> confirm(BuildContext context, String title, String body, String yes, String no) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(no)),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(yes)),
        ],
      ),
    ) ??
    false;

String clock(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${'${d.minute}'.padLeft(2, '0')} ${d.hour < 12 ? 'am' : 'pm'}';
}
