import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../daily_ledger/application/daily_ledger_view.dart';
import '../../daily_ledger/application/financial_gateway.dart';
import '../../daily_ledger/application/idempotency_key.dart';
import '../../daily_ledger/application/opening_gateway.dart';
import '../../daily_ledger/application/pending_financial_command.dart';
import '../../daily_ledger/data/pending_financial_command.dart';
import '../../daily_ledger/domain/jewelry_items.dart';
import '../../daily_ledger/domain/quantities.dart';
import '../../onboarding/application/onboarding_store.dart';
import '../../../theme/app_tokens.dart';
import '../../../theme/detail_surface.dart';
import '../../daily_ledger/presentation/ledger_balance_sections.dart';
import '../application/inventory_command_flow.dart';
import '../application/inventory_contract.dart';
import '../application/inventory_gateway.dart';
import '../domain/inventory_models.dart';
import 'inventory_copy.dart';
import 'inventory_figures.dart';
import 'inventory_forms.dart';
import 'inventory_item_grid_view.dart';
import 'inventory_quick_forms.dart';
import 'inventory_widgets.dart';

/// «الجرد الفوري» as the owner reviewed it on 2026-11-24: the cards, the three
/// buttons, the item table and «تنبيهات». Nothing else sits under the table.
class InventoryScreen extends StatefulWidget {
  const InventoryScreen({
    super.key,
    required this.gateway,
    required this.statusGateway,
    required this.userId,
    required this.shopId,
    required this.shopName,
    required this.readOnly,
    this.dayGateway,
    this.onboardingStore,
    this.store = const PendingFinancialCommands(),
    this.refreshGeneration = 0,
    this.syncTicks,
    this.traderBuilder,
  });

  final InventoryGateway gateway;
  final OpeningGateway statusGateway;
  final FinancialGateway? dayGateway;
  final String userId;
  final String shopId;
  final String shopName;
  final bool readOnly;
  final OnboardingStore? onboardingStore;
  final FinancialCommandLocker store;
  final int refreshGeneration;
  final Listenable? syncTicks;

  /// Builds «الحسابات» on one trader's account. «تنبيهات» is shown only to
  /// who may open that page; each alert opens its trader.
  final Widget Function(BuildContext context, String traderId)? traderBuilder;

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  late final InventoryCommandFlow _flow = InventoryCommandFlow(
    gateway: widget.gateway,
    statusGateway: widget.statusGateway,
    store: widget.store,
  );
  int _generation = 0;
  bool _reloadInFlight = false;
  bool _reloadPending = false;
  bool _loading = true;
  bool _otherPending = false;
  bool _inventoryPending = false;
  String? _message;
  bool _messageError = false;
  DayAnchor? _day;
  InventoryTotals? _totals;
  List<CatalogDenomination> _denoms = const [];
  List<CatalogCoin> _coins = const [];
  Map<String, BigInt> _cash = const {};
  InventoryItemGrid? _grid;
  bool _gridFailed = false;
  ItemNameStates _itemStates = const {};
  List<TraderSummary>? _alerts;
  List<int> _karatOrder = List<int>.from(inventoryDefaultKaratOrder);
  bool _karatExpanded = false;
  List<String> _figureOrder = List<String>.from(inventoryDefaultFigureOrder);
  DailyLedgerView? _ledgerView;
  final _scroll = ScrollController();
  Timer? _reveal;

  /// The three buttons are not locked on a closed day (the developer's
  /// decision of 2026-11-28, owner note C2): a change confirmed then opens a
  /// new day and is saved on it.
  bool get _canOpenDay =>
      !widget.readOnly && widget.dayGateway is InventoryDayOpener;

  bool get _writesEnabled =>
      !widget.readOnly &&
      (_day != null || _canOpenDay) &&
      !_otherPending &&
      !_inventoryPending;

  @override
  void initState() {
    super.initState();
    widget.syncTicks?.addListener(_onSync);
    unawaited(_loadKaratPreferences());
    _load();
  }

  String get _orderKey => 'inventory_karat_order_${widget.shopId}';
  String get _expandedKey => 'inventory_karat_expanded_${widget.shopId}';

  Future<void> _loadKaratPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final order = parseInventoryKaratOrder(prefs.getStringList(_orderKey));
      final expanded = prefs.getBool(_expandedKey) ?? false;
      final figureOrder = parseInventoryFigureOrder(
        prefs.getStringList(_figureOrderKey),
      );
      if (!mounted) return;
      setState(() {
        _karatOrder = order;
        _karatExpanded = expanded;
        _figureOrder = figureOrder;
      });
    } catch (_) {
      // A device preference failure keeps the default order.
    }
  }

  Future<void> _saveKaratPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_orderKey, [
        for (final karat in _karatOrder) '$karat',
      ]);
      await prefs.setBool(_expandedKey, _karatExpanded);
    } catch (_) {
      // Not saved on this device; the screen keeps the choice for now.
    }
  }

  Future<void> _chooseKaratOrder() async {
    final next = await showInventoryKaratOrder(context, _karatOrder);
    if (next == null || !mounted) return;
    setState(
      () => _karatOrder = parseInventoryKaratOrder([
        for (final karat in next) '$karat',
      ]),
    );
    unawaited(_saveKaratPreferences());
  }

  String get _figureOrderKey => 'inventory_figure_order_${widget.shopId}';

  List<InventoryFigure>? get _figures {
    final totals = _totals;
    if (totals == null) return null;
    return orderInventoryFigures(
      inventoryFigures(
        [
          for (final bucket in totals.buckets)
            (
              category: bucket.category,
              karat: bucket.karat,
              milligrams: bucket.quantities.availableMilligrams,
              count: bucket.quantities.availableCount,
            ),
        ],
        _cash,
        // What was taken from traders and not paid back (owner answer of
        // 2026-11-27: paying a trader back takes it down).
        traderWeights: totals.traderCardWeights,
      ),
      _figureOrder,
    );
  }

  Future<void> _chooseFigureOrder() async {
    final figures = _figures;
    if (figures == null) return;
    final next = await showInventoryFigureOrder(context, [
      for (final figure in figures) (id: figure.id, label: figure.label),
    ]);
    if (next == null || !mounted) return;
    setState(() => _figureOrder = parseInventoryFigureOrder(next));
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_figureOrderKey, _figureOrder);
    } catch (_) {
      // Not saved on this device; the screen keeps the order for now.
    }
  }

  /// The breakdown behind a detail card, as on the daily ledger's cash card.
  void _showFigureDetail(String id) {
    final totals = _totals;
    if (id == 'cash') {
      final view = _ledgerView;
      showDetailSurface(
        context,
        title: 'وسائل الدفع',
        builder: (_) => view == null
            ? const Text('تعذر تحميل تفاصيل النقدية. حدّث الصفحة.')
            : LedgerCashBreakdown(view: view, showTitle: false),
      );
      return;
    }
    if (totals == null) return;
    final bullion = id.startsWith('bullion');
    final rows = <InventoryPieceRow>[
      if (bullion)
        for (final row in totals.denominationRows)
          (
            label: row.denominationId == null ? 'سبائك بدون صنف' : row.label,
            milligrams: row.milligrams,
            count: row.count,
          )
      else
        for (final row in totals.coinRows)
          (
            label: row.coinTypeId == null ? 'جنيهات بدون صنف' : row.label,
            milligrams: row.milligrams,
            count: row.count,
          ),
    ];
    showDetailSurface(
      context,
      title: switch (id) {
        'bullion_count' => 'عدد السبائك',
        'bullion_weight' => 'وزن السبائك',
        'coin_count' => 'عدد الجنيهات',
        _ => 'وزن الجنيهات',
      },
      builder: (_) => InventoryPieceBreakdown(
        rows: rows,
        weights: id.endsWith('weight'),
        emptyText: bullion ? 'لا توجد سبائك.' : 'لا توجد جنيهات.',
      ),
    );
  }

  @override
  void didUpdateWidget(covariant InventoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.syncTicks != widget.syncTicks) {
      oldWidget.syncTicks?.removeListener(_onSync);
      widget.syncTicks?.addListener(_onSync);
    }
    if (oldWidget.userId != widget.userId ||
        oldWidget.shopId != widget.shopId ||
        (widget.syncTicks == null &&
            oldWidget.refreshGeneration != widget.refreshGeneration)) {
      _load();
    }
  }

  void _onSync() {
    if (mounted) _load();
  }

  @override
  void dispose() {
    widget.syncTicks?.removeListener(_onSync);
    _reveal?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  /// «تنبيهات» is the last thing on the page: once it has opened, scroll to
  /// the end so its lines are not left under the edge of the screen.
  void _revealAlerts() {
    _reveal?.cancel();
    var ticks = 0;
    // The section grows while it opens, so look again until the end stops
    // moving (three looks at most).
    _reveal = Timer.periodic(const Duration(milliseconds: 250), (timer) {
      ticks++;
      if (!mounted || !_scroll.hasClients || ticks > 3) {
        timer.cancel();
        return;
      }
      final end = _scroll.position.maxScrollExtent;
      if ((end - _scroll.offset).abs() < 1) {
        if (ticks > 1) timer.cancel();
        return;
      }
      _scroll.animateTo(
        end,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  Future<DayAnchor?> _readDay() async {
    final gateway = widget.dayGateway;
    if (gateway == null) return null;
    final state = await gateway.dayState(callerUserId: widget.userId);
    final id = state.dayId;
    final version = state.dayVersion;
    if (!state.isOpen || id == null || version == null || version < 1) {
      return null;
    }
    final parsed = DayAnchor.tryCreate(id, '$version');
    return parsed is InventoryAccepted<DayAnchor> ? parsed.value : null;
  }

  bool _same(int generation, String userId, String shopId) =>
      mounted &&
      generation == _generation &&
      widget.userId == userId &&
      widget.shopId == shopId;

  /// Every trader whose weight was not added to stock, across all pages.
  Future<List<TraderSummary>> _readAlerts(String userId) async {
    final pending = <TraderSummary>[];
    String? cursor;
    for (var page = 0; page < 40; page++) {
      final traders = await widget.gateway.traders(
        callerUserId: userId,
        cursor: cursor,
      );
      pending.addAll(
        traders.items.where(
          (trader) => trader.pendingReceiptCount > BigInt.zero,
        ),
      );
      cursor = traders.nextCursor;
      if (cursor == null) break;
    }
    return pending;
  }

  Future<void> _load() async {
    if (_reloadInFlight) {
      _reloadPending = true;
      return;
    }
    _reloadInFlight = true;
    try {
      final generation = ++_generation;
      final userId = widget.userId;
      final shopId = widget.shopId;
      setState(() {
        _loading = true;
        _message = null;
      });
      DayAnchor? day;
      InventoryTotals? totals;
      ReadPage<CatalogDenomination>? denoms;
      ReadPage<CatalogCoin>? coins;
      var cash = <String, BigInt>{};
      DailyLedgerView? ledgerView;
      String? message;
      var otherPending = false;
      var inventoryPending = false;
      try {
        day = await _readDay();
      } catch (_) {
        message = 'تعذر قراءة يوم العمل. لم يُرسل شيء.';
      }
      try {
        final pending = await widget.store.read(userId, shopId);
        if (!_same(generation, userId, shopId)) return;
        if (pending != null &&
            ownsInventoryCommand(pending.key, pending.kind, pending.body)) {
          inventoryPending = true;
          final result = await _flow.reconcile(
            userId: userId,
            shopId: shopId,
            command: pending,
            retry: false,
          );
          if (result is InventorySaved) {
            inventoryPending = false;
            message = 'تم تأكيد العملية المعلّقة.';
          } else if (result is InventoryFailed) {
            inventoryPending = false;
            message = inventoryFailureCopy(result.code);
          } else if (result is InventoryUnconfirmed) {
            message = result.statusUnknown
                ? 'لم يتأكد الحفظ. العملية محفوظة على هذا الجهاز ولم تُحتسب في الأرصدة.'
                : 'لم نتأكد من حفظ العملية. أعد المحاولة دون تغيير البيانات أو بدء عملية جديدة.';
          }
        } else if (pending != null) {
          otherPending = true;
          message =
              'توجد عملية مالية معلّقة من الدفتر. أكملها من الدفتر قبل أي عملية مخزون.';
        }
      } catch (_) {
        message ??= inventoryFailureCopy('storage');
      }
      try {
        totals = await widget.gateway.totals(callerUserId: userId);
        if (!_same(generation, userId, shopId)) return;
        denoms = await widget.gateway.denominations(callerUserId: userId);
        if (!_same(generation, userId, shopId)) return;
        coins = await widget.gateway.coins(callerUserId: userId);
      } on InventoryReadException catch (error) {
        if (!_same(generation, userId, shopId)) return;
        if (error.code == 'discarded') {
          setState(() {
            _loading = false;
            _message = inventoryFailureCopy('discarded');
            _messageError = true;
          });
          return;
        }
        message ??= inventoryFailureCopy(error.code ?? 'unavailable');
      } catch (_) {
        if (!_same(generation, userId, shopId)) return;
        message ??= 'تعذر تحميل المخزون. الأرصدة المعروضة لم تتأكد.';
      }
      try {
        final view = await widget.statusGateway.ledger(callerUserId: userId);
        if (_same(generation, userId, shopId)) {
          cash = _cashMap(view);
          ledgerView = view;
        }
      } catch (_) {
        if (!_same(generation, userId, shopId)) return;
      }
      InventoryItemGrid? grid;
      var gridFailed = false;
      try {
        grid = await widget.gateway.itemGrid(callerUserId: userId);
      } catch (_) {
        gridFailed = true;
      }
      if (!_same(generation, userId, shopId)) return;
      final itemStates = await readItemNameStates(widget.gateway, userId);
      if (!_same(generation, userId, shopId)) return;
      List<TraderSummary>? alerts;
      if (widget.traderBuilder != null) {
        try {
          alerts = await _readAlerts(userId);
        } catch (_) {
          alerts = null;
        }
        if (!_same(generation, userId, shopId)) return;
      }
      setState(() {
        _loading = false;
        _day = day;
        if (totals != null) _totals = totals;
        if (grid != null) _grid = grid;
        _gridFailed = gridFailed;
        _itemStates = itemStates;
        _alerts = alerts;
        if (denoms != null) _denoms = denoms.items ?? _denoms;
        if (coins != null) _coins = coins.items ?? _coins;
        _cash = cash;
        _ledgerView = ledgerView;
        _otherPending = otherPending;
        _inventoryPending = inventoryPending;
        _message = message ?? _closedCopy(day);
        _messageError = message != null || (day == null && !_canOpenDay);
      });
    } finally {
      _reloadInFlight = false;
      final reload = _reloadPending;
      _reloadPending = false;
      if (reload && mounted) unawaited(_load());
    }
  }

  String? _closedCopy(DayAnchor? day) {
    if (widget.readOnly) {
      return 'الاشتراك منتهٍ. المخزون للعرض فقط ولم يُرسل شيء.';
    }
    if (day == null && _canOpenDay) {
      return 'اليوم مغلق. أي تعديل من هنا يفتح يوم عمل جديدًا ويُسجَّل عليه.';
    }
    if (day == null && widget.dayGateway != null) {
      return 'اليوم مغلق. افتح اليوم من الدفتر قبل أي تعديل.';
    }
    if (day == null) return 'لا يوجد يوم عمل مفتوح.';
    return null;
  }

  Map<String, BigInt> _cashMap(DailyLedgerView view) {
    final map = <String, BigInt>{};
    for (final line in view.cash) {
      final parsed = parseSignedBalance(line.piastres);
      if (parsed != null) map[line.method] = parsed;
    }
    return map;
  }

  Future<DayAnchor?> _reloadDay() async {
    try {
      final day = await _readDay();
      if (mounted) setState(() => _day = day);
      return day;
    } catch (_) {
      return _day;
    }
  }

  /// Opens a new business day for a change confirmed while the day is closed
  /// and returns it; null when no day is open afterwards. The day is read
  /// after the request whatever its answer, so a lost answer is not guessed.
  Future<DayAnchor?> _openDayForChange() async {
    final Object? opener = widget.dayGateway;
    if (opener is! InventoryDayOpener) return null;
    try {
      await opener.openDayForInventory(
        callerUserId: widget.userId,
        idempotencyKey: newIdempotencyKey(),
      );
    } catch (_) {
      // The read below tells whether a day is open.
    }
    return _reloadDay();
  }

  /// Names on the table that still hold weight or pieces.
  Set<String> get _stockedNames => {
    for (final row in _grid?.rows ?? const <InventoryGridRow>[])
      if (row.cells.values.any(
        (cell) => cell.milligrams != BigInt.zero || cell.count != BigInt.zero,
      ))
        row.itemName,
  };

  InventoryFormScope get _scope => InventoryFormScope(
    flow: _flow,
    gateway: widget.gateway,
    userId: widget.userId,
    shopId: widget.shopId,
    readOnly: widget.readOnly || _otherPending,
    day: _day,
    reloadDay: _reloadDay,
    onConfirmed: _load,
    openDay: _canOpenDay ? _openDayForChange : null,
  );

  Future<void> _open(Widget page) async {
    final saved = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => page));
    if (saved == true) await _load();
  }

  Future<void> _openTrader(String traderId) async {
    final builder = widget.traderBuilder;
    if (builder == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (context) => builder(context, traderId)),
    );
    if (mounted) await _load();
  }

  Future<void> _retryPending() async {
    final pending = await widget.store.read(widget.userId, widget.shopId);
    if (pending == null ||
        !ownsInventoryCommand(pending.key, pending.kind, pending.body)) {
      return;
    }
    final result = await _flow.reconcile(
      userId: widget.userId,
      shopId: widget.shopId,
      command: pending,
      retry: true,
    );
    if (!mounted) return;
    if (result is InventorySaved) {
      setState(() {
        _inventoryPending = false;
        _message = result.replayed
            ? 'تم حفظ هذه العملية سابقًا، ولم تتكرر.'
            : 'تم حفظ العملية بنجاح.';
        _messageError = false;
      });
      await _load();
      return;
    }
    setState(() {
      _inventoryPending = result is InventoryUnconfirmed;
      _message = result is InventoryFailed
          ? inventoryFailureCopy(result.code)
          : result is InventoryUnconfirmed
          ? 'لم نتأكد من الحفظ بعد. العملية ما زالت معلّقة.'
          : inventoryFailureCopy('unavailable');
      _messageError = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final figures = _figures;
    final grid = _grid;
    return InventoryPage(
      title: 'الجرد الفوري',
      scrollController: _scroll,
      children: [
        if (_loading) const LinearProgressIndicator(),
        if (_message != null) ...[
          InventoryNotice(message: _message!, error: _messageError),
          const SizedBox(height: 12),
        ],
        if (_inventoryPending)
          OutlinedButton(
            key: const Key('inventory-retry'),
            onPressed: _retryPending,
            child: const Text('التحقق من العملية المعلّقة'),
          ),
        if (figures != null) ...[
          InventoryFigureCarousel(
            figures: figures,
            onDetail: _showFigureDetail,
            onReorder: _chooseFigureOrder,
          ),
          const SizedBox(height: 16),
        ],
        // The owner's three buttons above the table (feedback of 2026-11-24).
        Row(
          key: const Key('inventory-quick-actions'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _quickAction(
                'إضافة أو تعديل وزنة',
                const Key('inventory-weight'),
                () => _open(
                  WeightAdjustForm(
                    scope: _scope,
                    itemNames: _stockedNames.toList(),
                    itemStates: _itemStates,
                    denominations: _denoms,
                    coins: _coins,
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppTokens.spaceSm),
            Expanded(
              child: _quickAction(
                'إضافة أو حذف صنف',
                const Key('inventory-item-edit'),
                () => _open(
                  ItemEditForm(
                    scope: _scope,
                    itemNames: _stockedNames.toList(),
                    itemStates: _itemStates,
                    stockedNames: _stockedNames,
                    denominations: _denoms,
                    coins: _coins,
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppTokens.spaceSm),
            Expanded(
              child: _quickAction(
                'إضافة أو تعديل نقدية',
                const Key('inventory-cash-adjust'),
                () => _open(CashAdjustForm(scope: _scope)),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppTokens.spaceMd),
        InventoryItemGridView(
          grid: grid == null ? null : applyItemNameStates(grid, _itemStates),
          order: _karatOrder,
          expanded: _karatExpanded,
          loading: _loading,
          failed: _gridFailed,
          onRetry: _load,
          onExpanded: (value) {
            setState(() => _karatExpanded = value);
            unawaited(_saveKaratPreferences());
          },
          onOrder: _chooseKaratOrder,
        ),
        if (widget.traderBuilder != null) ...[
          const SizedBox(height: AppTokens.spaceMd),
          InventoryAlerts(
            traders: _alerts,
            onOpen: _openTrader,
            onOpened: _revealAlerts,
          ),
        ],
      ],
    );
  }

  Widget _quickAction(String label, Key key, VoidCallback onPressed) {
    return FilledButton(
      key: key,
      onPressed: _writesEnabled ? onPressed : null,
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
      ),
      child: Text(label, textAlign: TextAlign.center),
    );
  }
}

/// «تنبيهات» under the table: closed until tapped, with a red count, and one
/// line for each trader whose weight was not added to stock. A line opens
/// «الحسابات». [traders] is null when the list could not be read.
class InventoryAlerts extends StatelessWidget {
  const InventoryAlerts({
    super.key,
    required this.traders,
    required this.onOpen,
    this.onOpened,
  });

  final List<TraderSummary>? traders;

  /// Opens the account of the trader the alert names.
  final ValueChanged<String> onOpen;

  /// Called when the section opens, so the page can bring it into view.
  final VoidCallback? onOpened;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final list = traders;
    final count = list?.length;
    final attention = count != null && count > 0;
    return Material(
      key: const Key('inventory-alerts'),
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: const Key('inventory-alerts-tile'),
        shape: const Border(),
        collapsedShape: const Border(),
        onExpansionChanged: (open) {
          if (open) onOpened?.call();
        },
        title: const Text('تنبيهات'),
        leading: Semantics(
          label: count == null ? 'العدد غير متاح' : '$count',
          child: Container(
            key: const Key('inventory-alerts-count'),
            constraints: const BoxConstraints(minWidth: 36),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: attention
                  ? scheme.errorContainer
                  : scheme.primaryContainer,
              borderRadius: BorderRadius.circular(20),
            ),
            child: ExcludeSemantics(
              child: Text(
                count?.toString() ?? '—',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: attention
                      ? scheme.onErrorContainer
                      : scheme.onPrimaryContainer,
                ),
              ),
            ),
          ),
        ),
        children: [
          if (list == null)
            const ListTile(title: Text('تعذر تحميل التنبيهات. حدّث الصفحة.'))
          else if (list.isEmpty)
            const ListTile(
              key: Key('inventory-alerts-empty'),
              title: Text('لا توجد تنبيهات.'),
            )
          else
            for (final trader in list)
              ListTile(
                key: Key('inventory-alert-${trader.id}'),
                // His wording (2026-11-25): «وزنة <التاجر> لم تضاف إلى المخزون».
                title: Text('وزنة ${trader.displayName} لم تضاف إلى المخزون'),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => onOpen(trader.id),
              ),
        ],
      ),
    );
  }
}
