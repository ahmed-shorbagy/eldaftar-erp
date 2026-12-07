import 'dart:async';

import '../../../theme/keyboard_dismiss.dart';
import '../../../theme/app_banner.dart';
import '../../../theme/app_confirm.dart';
import '../../../theme/cash_input.dart';
import '../../../theme/message_tone.dart';
import 'package:flutter/material.dart';
import '../../../theme/gram_input.dart';
import '../../../theme/count_input.dart';

import '../application/close_count_drafts.dart';
import '../application/financial_gateway.dart';
import '../application/idempotency_key.dart';
import '../application/opening_gateway.dart';
import '../application/pending_financial_command.dart';
import '../data/pending_financial_command.dart';
import '../data/shared_preferences_close_drafts.dart';
import '../domain/opening_catalog.dart';
import '../domain/opening_issue.dart';
import '../domain/quantities.dart';
import '../domain/closing_below_zero.dart';
import '../domain/closing_book.dart';
import '../domain/closing_item_grid.dart';
import '../domain/member_count.dart';
import '../domain/jewelry_items.dart';
import '../../inventory/application/inventory_gateway.dart';
import 'closing_below_zero_dialog.dart';
import 'closing_item_grid_view.dart';
import 'ledger_form_fields.dart';
import 'opening_copy.dart';
import 'ledger_correction_screen.dart';
import 'member_count_panel.dart';
import 'trade_item_picker.dart';

class DailyCloseScreen extends StatefulWidget {
  const DailyCloseScreen({
    super.key,
    required this.gateway,
    required this.statusGateway,
    required this.userId,
    required this.shopId,
    required this.day,
    this.drafts = const SharedPreferencesCloseCountDrafts(),
  });

  final FinancialGateway gateway;
  final CloseCountDrafts drafts;
  final OpeningGateway statusGateway;
  final String userId;
  final String shopId;
  final FinancialDayState day;

  @override
  State<DailyCloseScreen> createState() => _DailyCloseScreenState();
}

class _DailyCloseScreenState extends State<DailyCloseScreen> {
  final _cash = <String, TextEditingController>{};
  final _stock = <String, List<TextEditingController>>{};
  final _scrap = <int, TextEditingController>{};
  ClosingItemGrid _grid = const ClosingItemGrid(jewelryKarats: [], rows: []);
  final _cellCounts = <String, TextEditingController>{};
  final _cellGrams = <String, TextEditingController>{};
  final _extraNames = <({String name, String category, int karat})>[];
  bool _showWeights = false;
  List<CatalogProduct> _products = const [];
  ItemNameStates _itemStates = const {};

  /// The items on the «الجرد الفوري» table. Null until read, or when the read
  /// fails: every name the shop used is then listed, as before.
  Set<String>? _tableNames;
  bool get _namedCounts => widget.gateway is ClosingObservationGateway;

  /// The close of the owner's notes of 2026-12-07 (ADR 0058; plan M3).
  bool get _v4 => widget.gateway is ClosingV4Gateway;

  /// The bars and coins to count and the book by item. Null until read: the
  /// count waits for it, and a failed read says so with a retry.
  ClosingBook? _book;
  bool _bookFailed = false;

  /// Owner note A5: «يوجد عيار 14 و22» shows the second table.
  bool _secondTable = false;
  ClosingItemGrid _second = const ClosingItemGrid(jewelryKarats: [], rows: []);

  /// The weights the scale tolerance accepted, shown in the review.
  List<ClosingAcceptedDifference> _accepted = const [];

  /// The list below zero the review was made with; it goes with the close.
  ClosingBelowZero _reviewBelow = ClosingBelowZero.none;

  /// An employee's count shown for review (owner note A7), and his name.
  String? _taskId;
  String? _taskName;

  /// The balances below zero on this day. Empty until read, and when the
  /// server cannot say: the close then refuses any difference, as before.
  ClosingBelowZero _below = ClosingBelowZero.none;

  /// The list he pressed «تخطي» on, for the count now in review.
  ClosingBelowZero? _skipped;
  Map<String, Object?>? _review;
  Map<String, Object?>? _discrepancy;
  String? _error;
  String? _key;
  bool _busy = false;
  bool _checking = false;
  bool _unknown = false;
  final _pending = const PendingFinancialCommands();

  // The review and the error sit at the end of the count, while «مراجعة العد»
  // is pinned below it: a new one is scrolled into view, or pressing the
  // button from the top of the page would seem to do nothing.
  final _reviewKey = GlobalKey();
  final _errorKey = GlobalKey();
  final _scroll = ScrollController();

  @override
  void setState(VoidCallback fn) {
    final review = _review;
    final error = _error;
    super.setState(fn);
    if (_error != null && _error != error) {
      _reveal(_errorKey, 1);
    } else if (_review != null && !identical(_review, review)) {
      _reveal(_reviewKey, 0);
    }
  }

  void _reveal(GlobalKey key, double alignment, {bool retried = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = key.currentContext;
      if (target == null) {
        // Far down a long count the list has not built it yet: it is at the
        // end, so go there and place it on the next frame.
        if (retried || !_scroll.hasClients) return;
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
        _reveal(key, alignment, retried: true);
        return;
      }
      Scrollable.ensureVisible(
        target,
        alignment: alignment,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
      );
    });
  }

  // U1: counts survive Back and app restarts as a device-local draft.
  Map<String, String> _draft = const {};
  bool _draftRestored = false;
  Timer? _draftTimer;
  bool _leaving = false;

  DraftScope? get _draftScope {
    final dayId = widget.day.dayId;
    final version = widget.day.dayVersion;
    if (dayId == null || version == null) return null;
    return DraftScope(
      userId: widget.userId,
      shopId: widget.shopId,
      dayId: dayId,
      dayVersion: version,
    );
  }

  TextEditingController _field(String draftKey) {
    final controller = TextEditingController(text: _draft[draftKey]);
    controller.addListener(_scheduleDraft);
    _draftKeys[controller] = draftKey;
    return controller;
  }

  final _draftKeys = <TextEditingController, String>{};

  Iterable<TextEditingController> get _allFields => _draftKeys.keys;

  bool get _hasEntries =>
      _allFields.any((field) => field.text.trim().isNotEmpty) ||
      _extraNames.isNotEmpty;

  Map<String, String> get _draftFields => {
    for (final entry in _draftKeys.entries)
      if (entry.key.text.trim().isNotEmpty) entry.value: entry.key.text,
    for (final extra in _extraNames) 'extra:${extra.name}': '${extra.karat}',
    if (_secondTable) 'switch:second': '1',
  };

  void _scheduleDraft() {
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 400), _saveDraft);
  }

  Future<void> _saveDraft() async {
    final scope = _draftScope;
    if (scope == null || _leaving) return;
    await widget.drafts.write(scope, _draftFields);
  }

  Future<void> _clearDraft() async {
    _draftTimer?.cancel();
    final scope = _draftScope;
    if (scope != null) await widget.drafts.clear(scope);
  }

  void _applyDraft(Map<String, String> draft) {
    _draft = draft;
    for (final entry in _draftKeys.entries) {
      final text = draft[entry.value];
      if (text != null && entry.key.text.isEmpty) entry.key.text = text;
    }
    for (final entry in draft.entries) {
      if (!entry.key.startsWith('extra:')) continue;
      final name = entry.key.substring(6);
      final karat = int.tryParse(entry.value);
      if (karat == null || _extraNames.any((e) => e.name == name)) continue;
      _extraNames.add((name: name, category: 'worked_jewelry', karat: karat));
    }
    if (draft['switch:second'] == '1') _secondTable = true;
    if (_namedCounts) _rebuildGrid();
  }

  Future<void> _restoreDraft() async {
    final scope = _draftScope;
    if (scope == null) return;
    final draft = await widget.drafts.read(scope);
    if (!mounted || draft == null || draft.isEmpty) return;
    setState(() {
      _applyDraft(draft);
      _draftRestored = true;
    });
  }

  Future<void> _discardDraft() async {
    await _clearDraft();
    if (!mounted) return;
    setState(() {
      for (final field in _allFields) {
        field.clear();
      }
      _extraNames.clear();
      _secondTable = false;
      _taskId = null;
      _taskName = null;
      if (_namedCounts) _rebuildGrid();
      _draft = const {};
      _draftRestored = false;
      _review = null;
      _skipped = null;
      _error = null;
    });
  }

  /// Back with counts asks first. Leaving keeps the draft on this device; the
  /// restored-draft banner offers «مسح المسودة».
  Future<void> _handleBack() async {
    if (_busy || _unknown) return;
    if (!_hasEntries) {
      _leave();
      return;
    }
    final leave = await showAppConfirm(
      context,
      title: 'الخروج من التقفيل؟',
      message:
          'تبقى الأعداد المدخلة محفوظة على هذا الجهاز وتعود عند فتح التقفيل مرة أخرى. لم يُقفل اليوم.',
      confirmLabel: 'خروج',
      cancelLabel: 'متابعة العدّ',
      confirmKey: const Key('close-leave-confirm'),
      cancelKey: const Key('close-leave-cancel'),
    );
    if (!mounted || !leave) return;
    _draftTimer?.cancel();
    await _saveDraft();
    if (mounted) _leave();
  }

  void _leave([bool? result]) {
    _leaving = true;
    _draftTimer?.cancel();
    Navigator.pop(context, result);
  }

  @override
  void initState() {
    super.initState();
    final counts = widget.day.counts!;
    final cash = counts['cash'] as Map;
    for (final method in cash.keys) {
      _cash[method as String] = _field('cash:$method');
    }
    for (final row in counts['stock'] as List) {
      final item = row as Map;
      final key = '${item['category']}:${item['karat']}';
      _stock[key] = [_field('stock:$key:count'), _field('stock:$key:grams')];
    }
    if (_namedCounts) _rebuildGrid();
    for (final row in counts['scrap'] as List) {
      final karat = (row as Map)['karat'] as int;
      _scrap[karat] = _field('scrap:$karat');
    }
    if (_namedCounts) _loadNames();
    if (_v4) _loadBook();
    _loadBelowZero();
    _restoreDraft();
  }

  Future<void> _loadBook() async {
    setState(() => _bookFailed = false);
    try {
      final book = await (widget.gateway as ClosingV4Gateway).closingBook(
        callerUserId: widget.userId,
      );
      if (!mounted) return;
      setState(() {
        _book = book;
        _rebuildGrid();
      });
    } catch (_) {
      if (mounted) setState(() => _bookFailed = true);
    }
  }

  /// Reads what is below zero. A failed read leaves the last list.
  Future<ClosingBelowZero> _loadBelowZero() async {
    final gateway = widget.gateway;
    if (!_namedCounts || gateway is! ClosingBelowZeroGateway) return _below;
    final below = await (gateway as ClosingBelowZeroGateway).closingBelowZero(
      callerUserId: widget.userId,
    );
    if (below == null || !mounted) return _below;
    setState(() {
      _below = below;
      _rebuildGrid();
    });
    return below;
  }

  Future<void> _loadNames() async {
    final gateway = widget.gateway;
    if (gateway is! InventoryGateway) return;
    // The name typed for a weight received from a trader is not an item:
    // only names on the shop's own table are counted.
    unawaited(() async {
      try {
        final grid = await (gateway as InventoryGateway).itemGrid(
          callerUserId: widget.userId,
        );
        if (!mounted) return;
        setState(() {
          _tableNames = {
            for (final row in grid.rows) canonicalJewelryName(row.itemName),
          };
          _rebuildGrid();
        });
      } catch (_) {
        /* The fuller list stays. */
      }
    }());
    unawaited(
      readItemNameStates(gateway, widget.userId).then((states) {
        if (!mounted || states.isEmpty) return;
        setState(() {
          _itemStates = states;
          _rebuildGrid();
        });
      }),
    );
    try {
      final page = await (gateway as InventoryGateway).products(
        callerUserId: widget.userId,
      );
      if (mounted && page.available) {
        setState(() {
          _products = page.items!;
          _rebuildGrid();
        });
      }
    } catch (_) {
      /* Built-in names remain available; no financial read is invented. */
    }
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    _scroll.dispose();
    for (final field in _cellCounts.values) {
      field.dispose();
    }
    for (final field in _cellGrams.values) {
      field.dispose();
    }
    for (final field in _cash.values) {
      field.dispose();
    }
    for (final fields in _stock.values) {
      for (final field in fields) {
        field.dispose();
      }
    }
    for (final field in _scrap.values) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _checkCounts() async {
    if (_busy || _checking) return;
    setState(() => _checking = true);
    try {
      // The list is read again here, so «تخطي» is for what is below zero now.
      await _reviewCounts(await _loadBelowZero());
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _reviewCounts(ClosingBelowZero below) async {
    if (!mounted) return;
    final expected = widget.day.counts!;
    final expectedCash = expected['cash'] as Map;
    final cash = <String, String>{};
    for (final entry in expectedCash.entries) {
      final parsed = Piastres.parsePounds(
        cashInputValue(_cash[entry.key]!.text),
      );
      if (parsed is Accepted<Piastres>) {
        cash[entry.key as String] = parsed.value.wire;
      } else if (below.skipsCash(entry.key as String)) {
        // A balance below zero cannot be counted; its field may stay empty.
        cash[entry.key as String] = '0';
      } else {
        setState(() => _error = 'أدخل النقد الفعلي لكل وسيلة.');
        return;
      }
    }
    final stock = <Map<String, Object?>>[];
    if (_namedCounts) {
      final cells = <(String, int), (String, String)>{};
      for (final row in _grid.rows) {
        for (final karat in row.karats) {
          final key = ClosingItemGridView.cellKey(row.name, karat);
          // ASCII digits and no trailing point; an unreadable entry stays as
          // typed so the domain reports it instead of silently dropping it.
          String normalized(String text, int places) =>
              canonicalNumericEntry(text, decimalPlaces: places) ?? text;
          cells[(row.name, karat)] = (
            normalized(_cellCounts[key]?.text ?? '', 0),
            _showWeights
                ? normalized(_cellGrams[key]?.text ?? '', gramDecimalPlaces)
                : '',
          );
        }
      }
      if (_v4) {
        for (final row in _second.rows) {
          for (final karat in row.karats) {
            final key = ClosingItemGridView.cellKey(row.name, karat);
            String normalized(String text, int places) =>
                canonicalNumericEntry(text, decimalPlaces: places) ?? text;
            cells[(row.name, karat)] = (
              normalized(_cellCounts[key]?.text ?? '', 0),
              _showWeights
                  ? normalized(_cellGrams[key]?.text ?? '', gramDecimalPlaces)
                  : '',
            );
          }
        }
      }
      final draft = _v4 ? _countDraft(cells) : _grid.toObservations(cells);
      if (draft is ClosingGridRejected) {
        setState(
          () => _error = draft.issue == ClosingGridIssue.weightWithoutCount
              ? 'اكتب العدد قبل الوزن.'
              : 'أدخل عدداً صحيحاً لكل خانة.',
        );
        return;
      }
      stock.addAll((draft as ClosingGridReady).stock);
    } else {
      for (final row in expected['stock'] as List) {
        final item = row as Map;
        final fields = _stock['${item['category']}:${item['karat']}']!;
        final countText = canonicalNumericEntry(
          fields[1].text,
          decimalPlaces: 0,
        );
        // Typing the book weight as it is shown counts as that weight.
        final grams = readGramField(
          fields[0].text,
          recorded: BigInt.tryParse('${item['milligrams']}'),
        );
        final count = countText == null || countText.isEmpty
            ? null
            : PieceCount.parseWire(countText);
        if (grams is! Accepted<Milligrams> || count is! Accepted<PieceCount>) {
          setState(() => _error = 'أدخل الوزن والعدد الفعليين لكل صنف.');
          return;
        }
        stock.add({
          'category': item['category'],
          'karat': item['karat'],
          'milligrams': grams.value.wire,
          'count': count.value.wire,
        });
      }
    }
    final scrap = <Map<String, Object?>>[];
    for (final row in expected['scrap'] as List) {
      final item = row as Map;
      final grams = readGramField(
        _scrap[item['karat']]!.text,
        recorded: BigInt.tryParse('${item['milligrams']}'),
      );
      if (grams is Accepted<Milligrams>) {
        scrap.add({'karat': item['karat'], 'milligrams': grams.value.wire});
      } else if (below.skipsScrap(item['karat'] as int)) {
        scrap.add({'karat': item['karat'], 'milligrams': '0'});
      } else {
        setState(() => _error = 'أدخل وزن الكسر الفعلي لكل عيار.');
        return;
      }
    }
    final counted = <String, Object?>{
      if (_namedCounts && !_v4) 'version': 2,
      'cash': cash,
      'stock': stock,
      'scrap': scrap,
    };
    // Owner answer of 2026-11-27: a message names what is below zero.
    // «إلغاء» leaves him on the count; «تخطي» goes on with those balances
    // left as they are.
    if (!below.isEmpty) {
      final skip = await showBelowZeroDialog(context, below);
      if (!mounted || !skip) return;
    }
    if (_v4) {
      _reviewV4(counted, below);
      return;
    }
    if (!(_namedCounts
        ? closingObservationsMatchSkipping(counted, expected, below)
        : _sameCounts(counted, expected))) {
      setState(() {
        _review = null;
        _skipped = null;
        _discrepancy = _namedCounts ? null : counted;
        _error = below.isEmpty
            ? 'يوجد فرق بين العد الفعلي والأرصدة المسجلة. صحح الفرق أو اطلب تسوية مدققة قبل التقفيل.'
            : 'يوجد فرق بين العد الفعلي والأرصدة المسجلة في غير الأرصدة التي بالسالب. صحح الفرق قبل التقفيل.';
      });
      return;
    }
    setState(() {
      _review = counted;
      _skipped = below.isEmpty ? null : below;
      _error = null;
    });
  }

  /// The stock rows of both tables; the second only while it is shown.
  ClosingGridDraft _countDraft(Map<(String, int), (String, String)> cells) {
    final main = _grid.toObservations(cells);
    if (main is! ClosingGridReady || !_secondTable) return main;
    final second = _second.toObservations(cells);
    if (second is! ClosingGridReady) return second;
    return ClosingGridReady([...main.stock, ...second.stock]);
  }

  void _reviewV4(Map<String, Object?> counted, ClosingBelowZero below) {
    final check = closingCountsMatchV4(
      counts: counted,
      book: widget.day.counts!,
      closing: _book!,
      below: below,
    );
    switch (check) {
      case ClosingCountMatches(:final differences):
        setState(() {
          _review = counted;
          _accepted = differences;
          _reviewBelow = below;
          _skipped = below.isEmpty ? null : below;
          _error = null;
        });
      case ClosingCountDiffers(:final missingKarats):
        setState(() {
          _review = null;
          _skipped = null;
          _error = missingKarats.isNotEmpty && !_secondTable
              ? 'الدفتر فيه ذهب عيار ${missingKarats.join(' و')}. شغّل «يوجد عيار 14 و22» واكتب عدده.'
              : below.isEmpty
              ? 'يوجد فرق بين العد الفعلي والأرصدة المسجلة. الوزن يُقبل بفرق 0.05 جرام فوق أو تحت، والعدد والنقدية بلا فرق.'
              : 'يوجد فرق بين العد الفعلي والأرصدة المسجلة في غير الأرصدة التي بالسالب. صحح الفرق قبل التقفيل.';
        });
      case ClosingCountInvalid():
        setState(() {
          _review = null;
          _skipped = null;
          _error = 'تعذر قراءة العد. راجع الخانات ثم أعد المراجعة.';
        });
    }
  }

  void _rebuildGrid() {
    if (_v4) {
      _rebuildCountGrids();
      return;
    }
    // Without the lines below zero, so a category and karat that holds
    // nothing else is sent as a count of zero.
    final stock =
        stockWithoutBelowZero(widget.day.counts!['stock'] as List, _below) ??
        [
          for (final row in widget.day.counts!['stock'] as List)
            Map<String, Object?>.from(row as Map),
        ];
    _grid = ClosingItemGrid.build(
      bookStock: stock,
      shopNames: [
        for (final product in _products)
          (
            name: product.name,
            category: product.category,
            karat: product.karat,
          ),
        ..._extraNames,
      ],
      states: _itemStates,
      // A name he adds while counting is kept, table or not.
      tableNames: _tableNames == null
          ? null
          : {
              ..._tableNames!,
              for (final extra in _extraNames) canonicalJewelryName(extra.name),
            },
    );
    for (final row in _grid.rows) {
      for (final karat in row.karats) {
        final key = ClosingItemGridView.cellKey(row.name, karat);
        _cellCounts.putIfAbsent(key, () => _field('cell:$key'));
        _cellGrams.putIfAbsent(key, () => _field('gram:$key'));
      }
    }
  }

  /// The jewelry items to count: the shop's names he did not delete, the
  /// items on «الجرد الفوري», the ones he adds while counting, and every
  /// item the book holds, so nothing with stock is left out.
  void _rebuildCountGrids() {
    final names = shopJewelryItems(
      _itemStates,
      alsoKnown: [
        for (final product in _products)
          if (product.category == 'worked_jewelry' &&
              (_tableNames?.contains(canonicalJewelryName(product.name)) ??
                  true))
            product.name,
        for (final extra in _extraNames) extra.name,
        for (final item in _book?.items ?? const <ClosingBookItem>[])
          item.itemName,
      ],
    );
    _grid = ClosingItemGrid.forCount(
      karats: ClosingItemGrid.mainKarats,
      jewelryNames: names,
      pieces: [for (final piece in _book?.pieces ?? const []) piece.row],
    );
    _second = ClosingItemGrid.forCount(
      karats: ClosingItemGrid.secondKarats,
      jewelryNames: names,
    );
    for (final grid in [_grid, _second]) {
      for (final row in grid.rows) {
        for (final karat in row.karats) {
          final key = ClosingItemGridView.cellKey(row.name, karat);
          _cellCounts.putIfAbsent(key, () => _field('cell:$key'));
          _cellGrams.putIfAbsent(key, () => _field('gram:$key'));
        }
      }
    }
  }

  /// Owner note A7: an employee's count that did not match is put in the
  /// form. He adds the cash, reviews it and closes; the close names the task.
  void _reviewMemberCount(MemberCountEntry member) {
    final observations = member.task?.observations;
    if (observations == null || _busy || _key != null) return;
    setState(() {
      for (final field in _cellCounts.values) {
        field.clear();
      }
      for (final field in _cellGrams.values) {
        field.clear();
      }
      for (final field in _scrap.values) {
        field.clear();
      }
      var weights = false;
      final stock = observations['stock'];
      if (stock is List) {
        for (final row in stock.whereType<Map>()) {
          final name = row['item_name'];
          final karat = row['karat'];
          if (name is! String || karat is! int) continue;
          if (ClosingItemGrid.secondKarats.contains(karat)) _secondTable = true;
          if (row['category'] == 'worked_jewelry' &&
              !_grid.rows.any((candidate) => candidate.name == name)) {
            _extraNames.add((
              name: name,
              category: 'worked_jewelry',
              karat: karat,
            ));
          }
        }
        _rebuildGrid();
        for (final row in stock.whereType<Map>()) {
          final key = ClosingItemGridView.cellKey(
            '${row['item_name']}',
            row['karat'] is int ? row['karat'] as int : 0,
          );
          _cellCounts[key]?.text = '${row['count'] ?? ''}';
          final milligrams = BigInt.tryParse('${row['milligrams']}');
          if (milligrams != null) {
            weights = true;
            _cellGrams[key]?.text = twoDecimalGrams(milligrams);
          }
        }
      }
      final scrap = observations['scrap'];
      if (scrap is List) {
        for (final row in scrap.whereType<Map>()) {
          final milligrams = BigInt.tryParse('${row['milligrams']}');
          final field = _scrap[row['karat']];
          if (milligrams != null && field != null) {
            field.text = twoDecimalGrams(milligrams);
          }
        }
      }
      if (weights) _showWeights = true;
      _taskId = member.task!.taskId;
      _taskName = member.displayName;
      _review = null;
      _skipped = null;
      _error = null;
    });
  }

  Future<void> _skip() async {
    if (_busy || _unknown || _key != null) return;
    final skip = await showAppConfirm(
      context,
      title: 'تقفيل اليوم بدون عدّ؟',
      message: 'تبقى الأرصدة كما هي.',
      confirmLabel: 'تقفيل اليوم',
      confirmKey: const Key('close-skip-confirm'),
      cancelKey: const Key('close-skip-cancel'),
    );
    if (!mounted || !skip) return;
    await _submit(
      skipCount: const {
        'mode': 'skip',
        'counts': null,
        'below_zero': null,
        'task_id': null,
      },
    );
  }

  Future<void> _addClosingItem() async {
    if (_grid.jewelryKarats.isEmpty) return;
    final choice = await showTradeItemPicker(
      context,
      title: 'إضافة صنف',
      mainChoices: const [],
      others: ValueNotifier(
        TradeOtherCatalog(
          choices: [
            for (final name in tradeOtherJewelryNames)
              TradeItemChoice(name, 'worked_jewelry'),
            for (final product in _products)
              if (product.category == 'worked_jewelry' &&
                  !isPooledOpeningItem(product.name))
                TradeItemChoice(product.name, product.category),
          ],
        ),
      ),
      reservedNames: {for (final row in _grid.rows) row.name},
    );
    if (!mounted || choice == null) return;
    if (_grid.rows.any((row) => row.name == choice.label)) return;
    setState(() {
      _extraNames.add((
        name: choice.label,
        category: 'worked_jewelry',
        karat: _grid.jewelryKarats.first,
      ));
      _rebuildGrid();
    });
  }

  Future<void> _correct() async {
    if (_busy ||
        _unknown ||
        _key != null ||
        _discrepancy == null ||
        widget.gateway is! LedgerCorrectionGateway) {
      return;
    }
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => LedgerCorrectionScreen(
          gateway: widget.gateway as LedgerCorrectionGateway,
          statusGateway: widget.statusGateway,
          dayGateway: widget.gateway,
          userId: widget.userId,
          shopId: widget.shopId,
          book: widget.day.counts!,
          counted: _discrepancy!,
        ),
      ),
    );
    // Returning closes this stale count. Opening close-day again obtains a fresh
    // version and blank physical-count fields; a correction never closes the day.
    if (mounted && saved == true) {
      await _clearDraft();
      if (mounted) _leave(true);
    }
  }

  bool _sameCounts(
    Map<String, Object?> counted,
    Map<String, Object?> expected,
  ) {
    final cash = counted['cash'] as Map;
    final expectedCash = expected['cash'] as Map;
    for (final key in cash.keys) {
      if (cash[key] != expectedCash[key]) return false;
    }
    for (final section in ['stock', 'scrap']) {
      final actualRows = counted[section] as List;
      final expectedRows = expected[section] as List;
      if (actualRows.length != expectedRows.length) return false;
      for (var index = 0; index < actualRows.length; index++) {
        final actual = actualRows[index] as Map;
        final wanted = expectedRows[index] as Map;
        for (final key in wanted.keys) {
          if (actual[key] != wanted[key]) return false;
        }
      }
    }
    return true;
  }

  Future<void> _submit({Map<String, Object?>? skipCount}) async {
    if (_busy || (_review == null && skipCount == null)) return;
    setState(() {
      _busy = true;
      _key ??= newIdempotencyKey();
    });
    try {
      final close =
          skipCount ??
          <String, Object?>{
            'mode': 'count',
            'counts': _review,
            'below_zero': _reviewBelow.wire,
            'task_id': _taskId,
          };
      await _pending.save(
        widget.userId,
        widget.shopId,
        PendingFinancialCommand(
          key: _key!,
          kind: 'close_day',
          body: _v4
              ? {
                  'p_idempotency_key': _key!,
                  'p_day_id': widget.day.dayId,
                  'p_expected_version': widget.day.dayVersion,
                  'p_close': close,
                }
              : {
                  'p_idempotency_key': _key!,
                  'p_day_id': widget.day.dayId,
                  'p_expected_version': widget.day.dayVersion,
                  'p_counts': _review!,
                  if (_skipped != null) 'p_below_zero': _skipped!.wire,
                },
        ),
      );
      final gateway = widget.gateway;
      final result = _v4
          ? await (gateway as ClosingV4Gateway).closeDayV4(
              callerUserId: widget.userId,
              idempotencyKey: _key!,
              expected: widget.day,
              close: close,
            )
          : _skipped != null && gateway is ClosingBelowZeroGateway
          ? await (gateway as ClosingBelowZeroGateway).closeDaySkipping(
              callerUserId: widget.userId,
              idempotencyKey: _key!,
              expected: widget.day,
              counted: _review!,
              belowZero: _skipped!.wire,
            )
          : await widget.gateway.closeDay(
              callerUserId: widget.userId,
              idempotencyKey: _key!,
              expected: widget.day,
              counted: _review!,
            );
      if (!mounted) return;
      if (result is FinancialCommitted) {
        await _pending.clear(widget.userId, widget.shopId, _key!);
        await _clearDraft();
        if (!mounted) return;
        _leave(true);
      } else if (result is FinancialCountMismatch) {
        await _pending.clear(widget.userId, widget.shopId, _key!);
        if (!mounted) return;
        setState(() {
          _review = null;
          _skipped = null;
          _error = 'تغيّر الرصيد المسجل. حدّث الدفتر ثم أعد العد قبل التقفيل.';
          _key = null;
        });
      } else if (result is FinancialRejected) {
        await _pending.clear(widget.userId, widget.shopId, _key!);
        if (!mounted) return;
        final changed = result.code == 'below_zero_changed';
        setState(() {
          if (changed) {
            _review = null;
            _skipped = null;
          }
          if (result.code == 'task_unavailable') {
            _taskId = null;
            _taskName = null;
          }
          _error = changed
              ? 'تغيّرت الأرصدة التي بالسالب. اضغط «مراجعة العد» لعرضها من جديد. لم تُقفل اليومية.'
              : result.code == 'stale_day' || result.code == 'day_closed'
              ? 'تغير يوم العمل. حدّث الدفتر ثم أعد العد.'
              : result.code == 'task_unavailable'
              ? 'لم يعد عدّ الموظف متاحاً للمراجعة. العدّ في النموذج باقٍ؛ راجعه ثم أكّد. لم تُقفل اليومية.'
              : 'تعذر تقفيل اليومية. تحقق من الأرصدة والصلاحية.';
          _key = null;
        });
      } else {
        await _reconcile();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _unknown = true;
          _error = 'تعذر حفظ التقفيل أو تأكيده. تحقق من الحالة.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reconcile() async {
    final key = _key;
    if (key == null) return;
    final status = await widget.statusGateway.status(
      callerUserId: widget.userId,
      idempotencyKey: key,
    );
    if (!mounted) return;
    if (status is StatusCompleted) {
      await _pending.clear(widget.userId, widget.shopId, key);
      await _clearDraft();
      if (!mounted) return;
      _leave(true);
    } else if (status is StatusAbsent) {
      setState(() {
        _unknown = false;
        _error = 'لم نتأكد من تقفيل اليومية. أعد المحاولة دون تغيير البيانات.';
      });
    } else {
      setState(() {
        _unknown = true;
        _error = 'حالة التقفيل غير مؤكدة. تحقق من الاتصال ثم راجع الحالة.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final counts = widget.day.counts!;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('تقفيل اليومية')),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                controller: _scroll,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.all(16),
                children: [
                  Text('عدّ يوم العمل', style: theme.textTheme.headlineSmall),
                  if (_draftRestored) ...[
                    const SizedBox(height: 8),
                    AppBanner(
                      key: const Key('close-draft-restored'),
                      tone: MessageTone.info,
                      title: 'استُعيدت الأعداد المحفوظة على هذا الجهاز',
                      message: 'راجع الأعداد قبل المراجعة.',
                      actionLabel: 'مسح الأعداد',
                      actionKey: const Key('close-draft-discard'),
                      onAction: _busy || _key != null ? null : _discardDraft,
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    _v4
                        ? 'أدخل ما عُدّ فعلياً. الوزن يُقبل بفرق 0.05 جرام فوق أو تحت ولا يتغير الجرد؛ العدد والنقدية بلا فرق.'
                        : 'أدخل ما عُدّ فعلياً. يمنع أي فرق التقفيل حتى تتم تسويته.',
                  ),
                  if (_v4 && widget.gateway is MemberCountGateway) ...[
                    const SizedBox(height: 16),
                    MemberCountPanel(
                      gateway: widget.gateway as MemberCountGateway,
                      userId: widget.userId,
                      reviewingTaskId: _taskId,
                      locked: _busy || _unknown || _key != null,
                      onReview: _reviewMemberCount,
                    ),
                    const SizedBox(height: 8),
                    const Divider(),
                  ],
                  if (_taskName != null) ...[
                    const SizedBox(height: 8),
                    AppBanner(
                      key: const Key('close-member-review'),
                      tone: MessageTone.info,
                      title: 'معروض عدّ $_taskName',
                      message:
                          'اكتب النقدية وصحح ما يلزم ثم «مراجعة العد». يُسجَّل أنه عدّ وأنك أكدت التقفيل.',
                      actionLabel: 'إلغاء',
                      actionKey: const Key('close-member-review-cancel'),
                      onAction: _busy || _key != null
                          ? null
                          : () => setState(() {
                              _taskId = null;
                              _taskName = null;
                              _review = null;
                            }),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Text('النقدية', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  for (final method in CashMethod.canonicalOrder) ...[
                    TextField(
                      key: Key('close-cash-${method.code}'),
                      controller: _cash[method.code],
                      inputFormatters: const [CashInputFormatter()],
                      readOnly: _review != null,
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.right,
                      autocorrect: false,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => dismissKeyboard(),
                      onTapOutside: dismissKeyboardOnTapOutside,
                      enableSuggestions: false,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: ledgerFieldDecoration(
                        context,
                        label: '${cashMethodLabel(method)} ',
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_v4) ...[
                    const SizedBox(height: 12),
                    Text('المخزون', style: theme.textTheme.titleMedium),
                    if (_book == null && _bookFailed)
                      AppBanner(
                        key: const Key('close-book-failed'),
                        tone: MessageTone.warning,
                        title: 'تعذر تحميل أصناف التقفيل',
                        message: 'لا تُراجَع الأعداد قبل تحميلها.',
                        actionLabel: 'إعادة المحاولة',
                        actionKey: const Key('close-book-retry'),
                        onAction: _loadBook,
                      )
                    else if (_book == null)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Center(
                          child: CircularProgressIndicator(
                            key: Key('close-book-loading'),
                          ),
                        ),
                      )
                    else ...[
                      ClosingItemGridView(
                        grid: _grid,
                        counts: _cellCounts,
                        weights: _cellGrams,
                        showWeights: _showWeights,
                        readOnly: _busy || _unknown || _review != null,
                        onShowWeights: (value) =>
                            setState(() => _showWeights = value),
                        onAddItem: _addClosingItem,
                      ),
                      SwitchListTile(
                        key: const Key('close-second-table'),
                        contentPadding: EdgeInsets.zero,
                        title: const Text('يوجد عيار 14 و22'),
                        value: _secondTable,
                        onChanged: _busy || _unknown || _review != null
                            ? null
                            : (value) => setState(() {
                                _secondTable = value;
                                _scheduleDraft();
                              }),
                      ),
                      if (_secondTable)
                        ClosingItemGridView(
                          key: const Key('close-second-grid'),
                          grid: _second,
                          counts: _cellCounts,
                          weights: _cellGrams,
                          showWeights: _showWeights,
                          readOnly: _busy || _unknown || _review != null,
                          onShowWeights: (value) =>
                              setState(() => _showWeights = value),
                          controls: false,
                        ),
                    ],
                  ],
                  if (!_v4 && (counts['stock'] as List).isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text('المخزون', style: theme.textTheme.titleMedium),
                    if (_namedCounts)
                      ClosingItemGridView(
                        grid: _grid,
                        counts: _cellCounts,
                        weights: _cellGrams,
                        showWeights: _showWeights,
                        readOnly: _busy || _unknown || _review != null,
                        onShowWeights: (value) =>
                            setState(() => _showWeights = value),
                        onAddItem: _grid.jewelryKarats.isEmpty
                            ? null
                            : _addClosingItem,
                      ),
                    if (!_namedCounts)
                      for (final row in counts['stock'] as List) ...[
                        const SizedBox(height: 8),
                        Text(
                          karatRowLabel(
                            stockCategoryLabel(
                              StockCategory.byCode(
                                (row as Map)['category'] as String,
                              )!,
                            ),
                            row['category'],
                            row['karat'],
                            separator: ' · ',
                          ),
                        ),
                        const SizedBox(height: 12),
                        LedgerFieldPair(
                          first: TextField(
                            controller:
                                _stock['${row['category']}:${row['karat']}']![0],
                            readOnly: _review != null,
                            textDirection: TextDirection.ltr,
                            textAlign: TextAlign.right,
                            autocorrect: false,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => dismissKeyboard(),
                            onTapOutside: dismissKeyboardOnTapOutside,
                            enableSuggestions: false,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            inputFormatters: const [GramInputFormatter()],
                            decoration: ledgerFieldDecoration(
                              context,
                              label: 'الوزن بالجرام',
                            ),
                          ),
                          second: TextField(
                            controller:
                                _stock['${row['category']}:${row['karat']}']![1],
                            readOnly: _review != null,
                            textDirection: TextDirection.ltr,
                            textAlign: TextAlign.right,
                            autocorrect: false,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => dismissKeyboard(),
                            onTapOutside: dismissKeyboardOnTapOutside,
                            enableSuggestions: false,
                            keyboardType: TextInputType.number,
                            inputFormatters: const [CountInputFormatter()],
                            decoration: ledgerFieldDecoration(
                              context,
                              label: 'العدد',
                            ),
                          ),
                        ),
                      ],
                  ],
                  if ((counts['scrap'] as List).isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text('الكسر', style: theme.textTheme.titleMedium),
                    for (final karat in orderedKarats([
                      for (final row in counts['scrap'] as List)
                        (row as Map)['karat'] as int,
                    ])) ...[
                      const SizedBox(height: 8),
                      Text('عيار $karat'),
                      const SizedBox(height: 8),
                      TextField(
                        key: Key('close-scrap-$karat'),
                        controller: _scrap[karat],
                        readOnly: _review != null,
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.right,
                        autocorrect: false,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => dismissKeyboard(),
                        onTapOutside: dismissKeyboardOnTapOutside,
                        enableSuggestions: false,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: const [GramInputFormatter()],
                        decoration: ledgerFieldDecoration(
                          context,
                          label: 'الوزن بالجرام',
                        ),
                      ),
                    ],
                  ],
                  if (_review != null) ...[
                    const SizedBox(height: 16),
                    Card(
                      key: _reviewKey,
                      color: theme.colorScheme.primaryContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'الأعداد والنقد والكسر والأوزان المدخلة تطابق الدفتر. وزن المخزون الفارغ لم يُقَس. سيُغلق يوم العمل بعد التأكيد؛ لن تتغير الأرصدة.',
                            ),
                            if (_accepted.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              const Text(
                                'فرق ميزان مقبول، يُسجَّل ولا يتغير الجرد:',
                                key: Key('close-accepted-differences'),
                              ),
                              for (final difference in _accepted)
                                Text(
                                  '${difference.itemName ?? 'كسر'} عيار ${difference.karat}: كتبت ${twoDecimalGrams(difference.typed)} والدفتر ${twoDecimalGrams(difference.book)} جرام',
                                ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (_skipped != null) ...[
                      const SizedBox(height: 8),
                      AppBanner(
                        key: const Key('close-below-zero-review'),
                        tone: MessageTone.warning,
                        title: 'أرصدة بالسالب تبقى كما هي لليوم التالي',
                        message: belowZeroLines(_skipped!).join('\n'),
                      ),
                    ],
                    TextButton(
                      onPressed: _busy || _key != null
                          ? null
                          : () => setState(() {
                              _review = null;
                              _skipped = null;
                            }),
                      child: const Text('رجوع للتعديل'),
                    ),
                  ],
                  if (_discrepancy != null &&
                      widget.gateway is LedgerCorrectionGateway)
                    OutlinedButton(
                      key: const Key('close-correct'),
                      onPressed: _busy || _unknown || _key != null
                          ? null
                          : _correct,
                      child: const Text('مراجعة تسوية فرق الجرد'),
                    ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    AppBanner(
                      key: _errorKey,
                      tone: _unknown ? MessageTone.warning : MessageTone.error,
                      title: _error!,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton(
                    key: Key(
                      _unknown
                          ? 'close-check-status'
                          : _review == null
                          ? 'close-review'
                          : 'close-confirm',
                    ),
                    onPressed:
                        _busy ||
                            _checking ||
                            (_v4 && _book == null && !_unknown)
                        ? null
                        : _unknown
                        ? _reconcile
                        : _review == null
                        ? _checkCounts
                        : _submit,
                    child: Text(
                      _busy
                          ? 'بانتظار تأكيد الحفظ'
                          : _unknown
                          ? 'التحقق من الحالة'
                          : _review == null
                          ? 'مراجعة العد'
                          : 'تأكيد تقفيل اليومية',
                    ),
                  ),
                ),
                // Owner note B7 of 2026-12-07: «يدوس تخطي ومع قفل اليوم».
                if (_v4 && _review == null && !_unknown) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('close-skip'),
                      onPressed: _busy || _checking || _key != null
                          ? null
                          : _skip,
                      child: const Text(
                        'تخطي وتقفيل اليوم',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
