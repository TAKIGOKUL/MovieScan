import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../core/models.dart';
import 'art.dart';
import 'order.dart';
import 'parts.dart';
import 'start.dart';
import 'theme.dart';

class MenuPage extends StatefulWidget {
  const MenuPage({super.key});
  @override
  State<MenuPage> createState() => _MenuPageState();
}

class _MenuPageState extends State<MenuPage> {
  String? _section;
  bool _vegOnly = false;

  @override
  Widget build(BuildContext context) {
    final app = Scope.of(context), info = app.info, seat = app.seat;
    if (info == null || seat == null) return const Scaffold();
    final all = [for (final i in info.items) if (!_vegOnly || i.veg) i];
    final sections = {for (final i in all) i.category}.toList();
    final section = sections.contains(_section) ? _section : null;
    final live = app.myOrders.where((o) => o.active).firstOrNull;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Text('Seat ${seat.seat}', semanticsLabel: 'Menu for seat ${seat.seat}, ${seat.screen}'),
        actions: [
          IconButton(
            onPressed: () => push(context, const MyOrdersPage()),
            tooltip: 'My orders',
            icon: const Icon(Icons.receipt_long_outlined),
          ),
          const DimButton(),
          const SizedBox(width: 8),
        ],
      ),
      bottomNavigationBar: app.cart.isEmpty ? null : const _CartBar(),
      body: Column(
        children: [
          const OfflineBar(),
          if (info.paused)
            Semantics(
              liveRegion: true,
              child: Container(
                width: double.infinity,
                color: context.hues.accent,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: Text(
                  'The kitchen has paused orders. You can still choose, then order when it reopens.',
                  style: context.type.labelLarge!.copyWith(color: ink),
                ),
              ),
            ),
          Expanded(
            child: Narrow(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                children: [
                  if (live != null) ...[_LiveOrder(live), const SizedBox(height: 14)],
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    clipBehavior: Clip.none,
                    child: Row(
                      spacing: 8,
                      children: [
                        Pick(label: 'Everything', on: section == null, onTap: () => setState(() => _section = null)),
                        for (final s in sections)
                          Pick(label: s, on: section == s, onTap: () => setState(() => _section = s)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  SwitchListTile(
                    value: _vegOnly,
                    onChanged: (v) => setState(() => _vegOnly = v),
                    title: Text('Vegetarian only', style: context.type.bodyLarge),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  ),
                  if (all.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Text(
                        _vegOnly
                            ? 'Nothing vegetarian on the menu today. Turn the filter off to see everything.'
                            : 'The menu is empty right now. Ask at the counter.',
                        style: context.type.bodyLarge,
                      ),
                    ),
                  for (final s in section == null ? sections : [section]) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 18, bottom: 4),
                      child: Semantics(header: true, child: Text(s, style: context.type.titleLarge)),
                    ),
                    for (final i in all)
                      if (i.category == s) _ItemRow(i),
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

class _LiveOrder extends StatelessWidget {
  const _LiveOrder(this.order);
  final Order order;
  @override
  Widget build(BuildContext context) => Panel(
    padding: EdgeInsets.zero,
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      onTap: () => push(context, StatusPage(order.id)),
      title: Text(headline(order), style: context.type.titleMedium),
      subtitle: Text('Order ${order.number}', style: context.type.bodyMedium),
      trailing: const Icon(Icons.chevron_right_rounded),
    ),
  );
}

class _ItemRow extends StatelessWidget {
  const _ItemRow(this.item);
  final MenuItem item;

  @override
  Widget build(BuildContext context) {
    final app = Scope.of(context), h = context.hues;
    final many = item.sizes.length > 1;
    final price = many ? 'From ₹${item.sizes.first.price}' : '₹${item.sizes.first.price}';
    final large = MediaQuery.textScalerOf(context).scale(16) > 22;

    final control = !item.available
        ? Text('Sold out', style: context.type.labelLarge!.copyWith(color: h.soft))
        : many
        ? _SizeButton(item)
        : Stepper2(
            name: item.name,
            qty: app.qtyOf(item.id),
            onChange: (by) => app.change(item.id, 0, by),
          );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          FoodArt(item.art, faded: !item.available, size: large ? 56 : 76),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: context.type.titleMedium!.copyWith(color: item.available ? h.text : h.soft),
                      ),
                      if (item.note.isNotEmpty) Text(item.note, style: context.type.bodyMedium),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          VegMark(item.veg),
                          const SizedBox(width: 8),
                          Flexible(child: Text(price, style: context.type.labelLarge)),
                        ],
                      ),
                    ],
                  ),
                ),
                // Large text needs the full width, so the button moves below.
                if (large) Padding(padding: const EdgeInsets.only(top: 8), child: control),
              ],
            ),
          ),
          if (!large) ...[const SizedBox(width: 10), control],
        ],
      ),
    );
  }
}

class _SizeButton extends StatelessWidget {
  const _SizeButton(this.item);
  final MenuItem item;
  @override
  Widget build(BuildContext context) {
    final n = Scope.of(context).qtyOf(item.id);
    void open() => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _SizeSheet(item.id),
    );
    return n == 0
        ? IconButton.filled(
            onPressed: open,
            icon: const Icon(Icons.add_rounded),
            tooltip: 'Choose a size of ${item.name}',
            constraints: const BoxConstraints.tightFor(width: 48, height: 48),
          )
        : FilledButton(
            onPressed: open,
            style: const ButtonStyle(
              minimumSize: WidgetStatePropertyAll(Size(48, 48)),
              padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16)),
            ),
            child: Text('$n added', semanticsLabel: '$n ${item.name} added. Change'),
          );
  }
}

class _SizeSheet extends StatelessWidget {
  const _SizeSheet(this.id);
  final String id;
  @override
  Widget build(BuildContext context) {
    final app = Scope.of(context);
    final item = app.info?.items.where((i) => i.id == id).firstOrNull;
    if (item == null) return const SizedBox(height: 80);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
        child: Narrow(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(item.name, style: context.type.headlineMedium, textScaler: headScale(context)),
              const SizedBox(height: 12),
              for (final (i, s) in item.sizes.indexed)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.name, style: context.type.titleMedium),
                            Text('₹${s.price}', style: context.type.bodyMedium),
                          ],
                        ),
                      ),
                      Stepper2(
                        name: '${s.name} ${item.name}',
                        qty: app.qtyOf(id, i),
                        onChange: (by) => app.change(id, i, by),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
            ],
          ),
        ),
      ),
    );
  }
}

class _CartBar extends StatelessWidget {
  const _CartBar();
  @override
  Widget build(BuildContext context) {
    final app = Scope.of(context), q = app.quote, n = app.cartCount;
    final nudge = app.quoteError ?? (q == null ? '' : q.hint.isNotEmpty ? q.hint : q.offer);
    return Material(
      color: context.hues.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Narrow1(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (nudge.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(nudge, textAlign: TextAlign.center, style: context.type.labelLarge),
                    ),
                  ),
                FilledButton(
                  onPressed: () => push(context, const CartPage()),
                  child: Text('View order, $n ${n == 1 ? 'item' : 'items'}${q == null ? '' : ', ₹${q.total}'}', textAlign: TextAlign.center),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// [Narrow] for bars, which must not stretch to fill the height.
class Narrow1 extends StatelessWidget {
  const Narrow1({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Center(
    heightFactor: 1,
    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 600), child: child),
  );
}
