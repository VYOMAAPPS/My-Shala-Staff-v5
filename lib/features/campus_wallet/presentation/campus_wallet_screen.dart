import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../../../shared/widgets/api_error_widget.dart';
import '../../../shared/widgets/main_scaffold.dart';
import '../data/campus_wallet_repository.dart';
import '../domain/campus_wallet_models.dart';
import 'campus_wallet_payment.dart';
import 'campus_wallet_providers.dart';

const _navy = Color(0xFF0B1A3D);
const _title = Color(0xFF1E293B);
const _label = Color(0xFF64748B);
const _orange = Color(0xFFFF8C00);

/// My Campus Wallet — the money a staff member spends at the school canteen with
/// their ID card. Prepaid only. Balance, what was bought, add money, own limits,
/// PIN and freeze. The server decides what may be changed; this screen shows it.
class CampusWalletScreen extends ConsumerStatefulWidget {
  const CampusWalletScreen({super.key});

  @override
  ConsumerState<CampusWalletScreen> createState() => _CampusWalletScreenState();
}

class _CampusWalletScreenState extends ConsumerState<CampusWalletScreen> {
  CampusWalletSummary? _override; // fresh summary after a change, until the next reload
  CampusWalletPayment? _payment;
  bool _busy = false;

  @override
  void dispose() {
    _payment?.dispose();
    super.dispose();
  }

  CampusWalletRepository get _repo => ref.read(campusWalletRepositoryProvider);

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: error ? Colors.red.shade700 : null),
    );
  }

  Future<void> _reload() async {
    _override = null;
    ref.invalidate(campusWalletSummaryProvider);
    ref.invalidate(campusWalletHistoryProvider);
    await ref.read(campusWalletSummaryProvider.future);
  }

  Future<void> _change(Future<(String, CampusWalletSummary)> Function() fn) async {
    setState(() => _busy = true);
    try {
      final (msg, fresh) = await fn();
      setState(() => _override = fresh);
      _snack(msg);
    } catch (e) {
      _snack(ApiException.from(e).message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(campusWalletSummaryProvider);

    return MainScaffold(
      title: 'My Campus Wallet',
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ApiErrorWidget(error: e, onRetry: () => ref.invalidate(campusWalletSummaryProvider)),
        data: (loaded) {
          final s = _override ?? loaded;
          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                _BalanceCard(s: s),
                if (s.isFrozen) ...[
                  const SizedBox(height: 12),
                  _FrozenBanner(s: s, busy: _busy, onUnfreeze: () => _change(_repo.unfreeze)),
                ],
                const SizedBox(height: 16),
                _TopupCard(s: s, busy: _busy, onPay: (amount) => _topup(s, amount)),
                if (s.canChange) ...[const SizedBox(height: 16), _controls(s)],
                const SizedBox(height: 20),
                const Text('What I bought', style: TextStyle(fontWeight: FontWeight.w700, color: _title, fontSize: 16)),
                const SizedBox(height: 8),
                const _History(),
              ],
            ),
          );
        },
      ),
    );
  }

  // ── Top-up ────────────────────────────────────────────────────────────────

  Future<void> _topup(CampusWalletSummary s, double amount) async {
    if (amount < s.minTopup) {
      _snack('The smallest top-up is ${s.money(s.minTopup)}.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final checkout = await _repo.startTopup(amount);
      _payment?.dispose();
      _payment = CampusWalletPayment(onClosed: (_, message) => _afterSheet(checkout, message));
      final opened = _payment!.start(checkout, schoolName: s.schoolName);
      if (!opened) {
        setState(() => _busy = false);
        _snack('This payment method cannot be opened in the app. Please top up at the school office.', error: true);
      }
    } catch (e) {
      setState(() => _busy = false);
      _snack(ApiException.from(e).message, error: true);
    }
  }

  /// Whatever the sheet said, ask the server (it checks with the gateway).
  Future<void> _afterSheet(TopupCheckout c, String? sheetMessage) async {
    if (!mounted) return;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(children: [
          SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
          SizedBox(width: 16),
          Expanded(child: Text('Confirming the payment with the bank…')),
        ]),
      ),
    );
    TopupStatus? last;
    try {
      for (var i = 0; i < 5; i++) {
        last = await _repo.checkTopup(c.topupId);
        if (last.status != 'pending') break;
        await Future<void>.delayed(const Duration(seconds: 3));
      }
    } catch (e) {
      last = TopupStatus('pending', ApiException.from(e).message);
    }
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    setState(() => _busy = false);
    if (last?.isPaid == true) {
      _snack('Money added. Receipt ${c.topupNo}.');
      await _reload();
    } else {
      final msg = (last?.status == 'pending' && sheetMessage != null) ? sheetMessage : (last?.message ?? 'Payment not confirmed.');
      _snack(msg, error: last?.status != 'pending');
      ref.invalidate(campusWalletHistoryProvider);
    }
  }

  // ── Controls ──────────────────────────────────────────────────────────────

  Widget _controls(CampusWalletSummary s) {
    final limits = [
      if (s.dailyLimit != null) '${s.money(s.dailyLimit!)}/day',
      if (s.perBillLimit != null) '${s.money(s.perBillLimit!)}/purchase',
    ].join(' · ');
    return _Card(
      title: 'My controls',
      child: Column(children: [
        _tile(Icons.tune, 'Limits & alerts', limits.isEmpty ? 'School limits only' : limits, _busy ? null : () => _limitsSheet(s)),
        _tile(Icons.lock_outline, 'PIN at the counter',
            switch (s.pinMode) { 'always' => 'Every purchase', 'above_amount' => 'Above ${s.money(s.pinAbove ?? 0)}', _ => 'No PIN' },
            _busy ? null : () => _pinSheet(s)),
        if (s.canFreeze)
          _tile(Icons.ac_unit, 'Lost your ID card? Freeze', 'Nothing can be bought until you unfreeze', _busy ? null : () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Freeze your wallet?'),
                content: const Text('Nothing can be bought from it until you unfreeze it. Money can still be added.'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                  FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Freeze')),
                ],
              ),
            );
            if (ok == true) await _change(_repo.freeze);
          }),
      ]),
    );
  }

  Widget _tile(IconData icon, String title, String sub, VoidCallback? onTap) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: CircleAvatar(backgroundColor: _orange.withAlpha(30), child: Icon(icon, color: _orange, size: 20)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, color: _title)),
        subtitle: Text(sub, style: const TextStyle(color: _label)),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      );

  Future<void> _limitsSheet(CampusWalletSummary s) async {
    final day = TextEditingController(text: s.dailyLimit?.toStringAsFixed(0) ?? '');
    final bill = TextEditingController(text: s.perBillLimit?.toStringAsFixed(0) ?? '');
    final low = TextEditingController(text: s.lowBalanceAlert?.toStringAsFixed(0) ?? '');
    var notify = s.notifyPurchases;
    final save = await _sheet<bool>((ctx, setLocal) => [
          const Text('Limits & alerts', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          _money(day, 'Most per day', s.schoolDaily != null ? 'School limit ${s.money(s.schoolDaily!)}' : 'Empty = no limit of your own'),
          _money(bill, 'Most per purchase', s.schoolPerBill != null ? 'School limit ${s.money(s.schoolPerBill!)}' : 'Empty = no limit of your own'),
          _money(low, 'Tell me when the balance is below', 'Empty = no low-balance alert'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: notify,
            onChanged: (v) => setLocal(() => notify = v),
            title: const Text('Tell me about every purchase'),
          ),
          Text(
            s.alertsOn
                ? 'The school\'s limits always apply too. Yours can only make them tighter.'
                : 'Alerts start when the school switches them on. The school\'s limits always apply too.',
            style: const TextStyle(color: _label, fontSize: 12),
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ]);
    if (save != true) return;
    await _change(() => _repo.saveLimits(
          dailyLimit: double.tryParse(day.text.trim()),
          txnLimit: double.tryParse(bill.text.trim()),
          lowBalanceAlert: double.tryParse(low.text.trim()),
          notifyPurchases: notify,
        ));
  }

  Future<void> _pinSheet(CampusWalletSummary s) async {
    var mode = s.pinMode;
    final pin = TextEditingController();
    final above = TextEditingController(text: s.pinAbove?.toStringAsFixed(0) ?? '');
    final save = await _sheet<bool>((ctx, setLocal) => [
          const Text('PIN at the counter', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          RadioGroup<String>(
            groupValue: mode,
            onChanged: (v) => setLocal(() => mode = v ?? 'off'),
            child: Column(children: [
              for (final m in const [('off', 'No PIN'), ('above_amount', 'PIN above an amount'), ('always', 'PIN for every purchase')])
                RadioListTile<String>(contentPadding: EdgeInsets.zero, value: m.$1, title: Text(m.$2)),
            ]),
          ),
          if (mode != 'off')
            TextField(
              controller: pin,
              keyboardType: TextInputType.number,
              obscureText: true,
              maxLength: 4,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(labelText: s.pinMode == 'off' ? '4-digit PIN' : 'New PIN (leave empty to keep)'),
            ),
          if (mode == 'above_amount') _money(above, 'Ask for the PIN above', ''),
          const Text('Lost your ID card? "PIN for every purchase" stops anyone else using it, and you keep the same card.',
              style: TextStyle(color: _label, fontSize: 12)),
          const SizedBox(height: 12),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ]);
    if (save != true) return;
    await _change(() => _repo.savePin(
          mode: mode,
          pin: pin.text.trim().isEmpty ? null : pin.text.trim(),
          above: double.tryParse(above.text.trim()),
        ));
  }

  Widget _money(TextEditingController c, String label, String helper) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: false),
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(labelText: label, helperText: helper.isEmpty ? null : helper, border: const OutlineInputBorder()),
        ),
      );

  Future<T?> _sheet<T>(List<Widget> Function(BuildContext, StateSetter) build) => showModalBottomSheet<T>(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setLocal) => Padding(
            padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
            child: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: build(ctx, setLocal)),
            ),
          ),
        ),
      );
}

// ── Pieces ──────────────────────────────────────────────────────────────────

class _Card extends StatelessWidget {
  final String title;
  final Widget child;
  const _Card({required this.title, required this.child});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade200, width: 1.5),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700, color: _title, fontSize: 16)),
          const SizedBox(height: 8),
          child,
        ]),
      );
}

class _BalanceCard extends StatelessWidget {
  final CampusWalletSummary s;
  const _BalanceCard({required this.s});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(colors: [_navy, Color(0xFF1E3A8A)]),
        ),
        child: Row(children: [
          CircleAvatar(
            radius: 30,
            backgroundColor: Colors.white,
            backgroundImage: (s.photoUrl ?? '').isNotEmpty ? NetworkImage(s.photoUrl!) : null,
            child: (s.photoUrl ?? '').isEmpty ? const Icon(Icons.person, color: _navy) : null,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text([s.name, s.designation].where((e) => e.isNotEmpty).join(' · '),
                  style: const TextStyle(color: Colors.white70, fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Text(s.money(s.balance), style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(
                'Spent today ${s.money(s.spentToday)}${s.dailyLeft != null ? ' · ${s.money(s.dailyLeft!)} left' : ''}',
                style: const TextStyle(color: Colors.white70, fontSize: 12.5),
              ),
            ]),
          ),
        ]),
      );
}

class _FrozenBanner extends StatelessWidget {
  final CampusWalletSummary s;
  final bool busy;
  final VoidCallback onUnfreeze;
  const _FrozenBanner({required this.s, required this.busy, required this.onUnfreeze});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFFDE68A))),
        child: Row(children: [
          const Icon(Icons.ac_unit, color: Color(0xFF92400E)),
          const SizedBox(width: 10),
          Expanded(
            child: Text('Frozen${s.frozenReason != null ? ': ${s.frozenReason}' : ''}. Nothing can be bought from it.',
                style: const TextStyle(color: Color(0xFF92400E), fontWeight: FontWeight.w600)),
          ),
          if (s.canUnfreeze) TextButton(onPressed: busy ? null : onUnfreeze, child: const Text('Unfreeze')),
        ]),
      );
}

class _TopupCard extends StatefulWidget {
  final CampusWalletSummary s;
  final bool busy;
  final void Function(double) onPay;
  const _TopupCard({required this.s, required this.busy, required this.onPay});

  @override
  State<_TopupCard> createState() => _TopupCardState();
}

class _TopupCardState extends State<_TopupCard> {
  final _amount = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    if (!s.canTopup) {
      return _Card(
        title: 'Add money',
        child: Text(s.topupReason ?? 'Top up at the school office or the canteen counter.', style: const TextStyle(color: _label)),
      );
    }
    return _Card(
      title: 'Add money',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, children: [
          for (final q in s.quickAmounts)
            ActionChip(label: Text(s.money(q)), onPressed: () => setState(() => _amount.text = q.toStringAsFixed(0))),
        ]),
        const SizedBox(height: 8),
        TextField(
          controller: _amount,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(labelText: 'Amount', prefixText: s.currency, border: const OutlineInputBorder()),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: _orange, padding: const EdgeInsets.symmetric(vertical: 14)),
          onPressed: widget.busy ? null : () => widget.onPay(double.tryParse(_amount.text.trim()) ?? 0),
          icon: const Icon(Icons.lock_outline),
          label: Text('Pay with ${s.gateway ?? 'the school gateway'}'),
        ),
        const SizedBox(height: 6),
        Text(
          'Smallest top-up ${s.money(s.minTopup)}${s.maxBalance > 0 ? ' · the wallet can hold up to ${s.money(s.maxBalance)}' : ''}. Paid to the school\'s own account.',
          style: const TextStyle(color: _label, fontSize: 12),
        ),
      ]),
    );
  }
}

class _History extends ConsumerWidget {
  const _History();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(campusWalletHistoryProvider);
    return async.when(
      loading: () => const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
      error: (e, _) => ApiErrorWidget(error: e, onRetry: () => ref.invalidate(campusWalletHistoryProvider)),
      data: (items) {
        if (items.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Column(children: [
              Icon(Icons.receipt_long_outlined, size: 40, color: _label),
              SizedBox(height: 8),
              Text('Nothing yet. Purchases appear here as soon as the counter charges your ID card.',
                  textAlign: TextAlign.center, style: TextStyle(color: _label)),
            ]),
          );
        }
        return Column(children: [
          for (final h in items)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade200, width: 1.5),
              ),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text([h.label, if (h.where != null) h.where!].join(' · '), style: const TextStyle(fontWeight: FontWeight.w600, color: _title)),
                    if (h.items.isNotEmpty) Text(h.items.join(', '), style: const TextStyle(color: _title, fontSize: 13)),
                    Text([h.when, if (h.receipt != null) h.receipt!, if (h.note != null) h.note!].join(' · '),
                        style: const TextStyle(color: _label, fontSize: 12)),
                  ]),
                ),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('${h.isCredit ? '+' : '−'}${h.amount.toStringAsFixed(2)}',
                      style: TextStyle(fontWeight: FontWeight.w700, color: h.isCredit ? Colors.green.shade700 : Colors.red.shade700)),
                  Text(h.balance.toStringAsFixed(2), style: const TextStyle(color: _label, fontSize: 12)),
                ]),
              ]),
            ),
        ]);
      },
    );
  }
}
