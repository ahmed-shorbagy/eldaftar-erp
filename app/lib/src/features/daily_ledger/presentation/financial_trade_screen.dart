import '../../../theme/cash_input.dart';
import '../../../theme/gram_input.dart';
import '../../../theme/keyboard_dismiss.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../application/ledger_home_metrics.dart';

import '../application/financial_gateway.dart';
import '../application/confirmed_operation_pdf.dart';
import '../application/idempotency_key.dart';
import '../application/opening_gateway.dart';
import '../application/pending_financial_command.dart';
import '../data/pending_financial_command.dart';
import '../domain/financial_draft.dart';
import '../domain/jewelry_items.dart';
import '../domain/last_piece_weight.dart';
import '../domain/nominal_weight_suggestions.dart';
import '../domain/opening_catalog.dart';
import '../domain/opening_issue.dart';
import '../domain/payment_method_catalog.dart';
import '../domain/quantities.dart';
import '../domain/invoice_pricing.dart';
import '../../inventory/application/inventory_gateway.dart';
import '../../customers/domain/phone_countries.dart';
import '../../customers/domain/shop_phone_country.dart';
import '../../customers/presentation/customer_phone_field.dart';
import '../../onboarding/application/onboarding_store.dart';
import '../../../theme/amount_format.dart';
import '../../../theme/app_banner.dart';
import '../../../theme/app_outcome.dart';
import '../../../theme/app_tokens.dart';
import '../../../theme/message_tone.dart';
import '../../../theme/whatsapp_icon.dart';
import 'invoice_pdf_share_dialog.dart';
import 'jewelry_icons.dart';
import 'ledger_form_fields.dart';
import '../domain/ledger_compensation.dart';
import 'exchange_effect_review.dart';
import 'opening_copy.dart';
import 'trade_item_picker.dart';
import 'trade_nominal_picker.dart';
import '../../../theme/count_input.dart';

class FinancialTradeScreen extends StatefulWidget {
  const FinancialTradeScreen({
    super.key,
    required this.kind,
    required this.gateway,
    required this.statusGateway,
    required this.userId,
    required this.shopId,
    this.practice = false,
    this.exchangeReturnPayload,
    this.exchangeReturnReview,
    this.onboardingStore,
    this.sheet = false,
    this.catalog,
    this.inventoryPage,
    this.initialPayload,
    this.onDraftReviewed,
    this.canRead,
    this.canWrite,
    this.syncTicks,
    this.defaultPhoneCountry,
    this.canSendInvoice = true,
  });

  /// Offering the invoice after a sale needs the `invoice_send` grant.
  final bool canSendInvoice;
  final FinancialKind kind;
  final FinancialGateway gateway;
  final OpeningGateway statusGateway;
  final String userId;
  final String shopId;
  final bool Function()? canRead, canWrite;
  final Listenable? syncTicks;
  final PhoneCountry? defaultPhoneCountry;
  final bool practice;
  final Map<String, Object?>? exchangeReturnPayload;
  final PartialReturnReview? exchangeReturnReview;
  final OnboardingStore? onboardingStore;
  final bool sheet;
  final InventoryGateway? catalog;
  final WidgetBuilder? inventoryPage;
  final Map<String, Object?>? initialPayload;
  final Future<bool> Function(FinancialDraft draft)? onDraftReviewed;

  @override
  State<FinancialTradeScreen> createState() => _FinancialTradeScreenState();
}

class _ItemEntry {
  _ItemEntry({bool scrap = false})
    : name = TextEditingController(),
      grams = TextEditingController(),
      count = TextEditingController(text: '1'),
      price = TextEditingController(),
      category = scrap ? 'scrap' : 'worked_jewelry',
      karat = 18;

  String category;
  bool customName = false;
  bool countFromPicker = false;

  /// A bought bar or coin booked as scrap: its karat is fixed (24 or 21)
  /// and the form does not let it be changed.
  bool karatForced = false;
  String? originalMilligrams;
  int karat;
  final TextEditingController name;
  final FocusNode priceFocus = FocusNode();
  final TextEditingController grams;
  final TextEditingController count;
  final TextEditingController price;
  final GlobalKey anchor = GlobalKey();

  void dispose() {
    priceFocus.dispose();
    name.dispose();
    grams.dispose();
    count.dispose();
    price.dispose();
  }
}

class _TenderEntry {
  _TenderEntry(this.method) : amount = TextEditingController();
  CashMethod method;
  final TextEditingController amount;
  void dispose() => amount.dispose();
}

class _FinancialTradeScreenState extends State<FinancialTradeScreen> {
  final _items = <_ItemEntry>[];
  // U7: the line the owner is working on; the category grid shows and edits
  // this line, not always the last one.
  _ItemEntry? _activeEntry;
  _ItemEntry get _active {
    final active = _activeEntry;
    return active != null && _items.contains(active) ? active : _items.last;
  }

  final _tenders = <_TenderEntry>[];
  final _description = TextEditingController();
  final _customerName = TextEditingController();
  final _customerPhone = TextEditingController();
  final _phoneField = GlobalKey<CustomerPhoneFieldState>();
  final _note = TextEditingController();
  final _basePrice = TextEditingController();
  final _workmanship = TextEditingController(text: '0');
  final _otherCharges = TextEditingController(text: '0');
  final _otherChargesLabel = TextEditingController();
  final _discount = TextEditingController(text: '0');
  bool _priceDetails = false;
  bool _linePricing = false;
  // U4: the payment amount last filled from the line prices; the owner's own
  // typing (any other text) is never overwritten.
  String? _autoTenderText;
  FinancialDraft? _review;
  String? _error;
  // O1: last-piece weight differences the server will correct.
  List<LastPieceWeightNotice> _lastPieceNotices = const [];
  String? _key;
  bool _busy = false;
  bool _unknown = false;
  bool _committed = false;
  String? _operationId;
  bool _nominalFailed = false;

  /// The shop's bullion and coin items were read: the forms then offer those
  /// items only. A server without them, or a failed read, keeps the old list.
  bool _shopItemsLoaded = false;
  bool _invoiceBusy = false;
  int _catalogGeneration = 0;
  List<CatalogDenomination> _denoms = const [];
  List<CatalogCoin> _coins = const [];
  List<CatalogProduct> _products = const [];
  // Names the owner added or deleted with «إضافة أو حذف صنف».
  ItemNameStates _itemStates = const {};
  String? _productCursor;
  bool _productsFailed = false;
  bool _productsLoading = false;
  int _productGeneration = 0;
  final _otherCatalog = ValueNotifier(const TradeOtherCatalog(choices: []));
  final _pending = const PendingFinancialCommands();
  Map<String, Object?>? _frozenBody;
  final _guideScroll = ScrollController();
  final _gramsFocus = FocusNode();
  final _tenderFocus = FocusNode();
  int _step = 0;
  bool _showOther = false;
  Set<int> _hiddenScrapKarats = const {};

  bool get _fastEntry =>
      widget.exchangeReturnPayload == null &&
      (widget.kind == FinancialKind.sale ||
          widget.kind == FinancialKind.purchase ||
          widget.kind == FinancialKind.customerReturn);

  /// Owner rule 2026-11-06: purchased jewelry is booked as scrap at its karat.
  /// Coins and bars keep their own stock (owner question Q3).
  /// Exchange replacements keep the category the owner chose.
  bool get _purchaseToScrap =>
      widget.kind == FinancialKind.purchase &&
      widget.exchangeReturnPayload == null;

  String _bookedCategory(String category) =>
      _purchaseToScrap && category == 'worked_jewelry' ? 'scrap' : category;

  int _bookedKarat(String category, int karat) =>
      category == 'scrap' && !ScrapKarats.allowed.contains(karat) ? 18 : karat;

  /// Every entry path (page, sheet, edit, return) starts an empty customer
  /// phone on the shop owner's country (ADR 0044 C-D10).
  PhoneCountry get _defaultPhoneCountry =>
      widget.defaultPhoneCountry ??
      ShopPhoneCountryCache.forShop(widget.shopId);

  String get _title => widget.initialPayload != null
      ? 'تعديل العملية'
      : widget.exchangeReturnPayload != null
      ? 'البديل في الاستبدال'
      : switch (widget.kind) {
          FinancialKind.sale => 'إضافة بيع',
          FinancialKind.purchase => 'إضافة شراء',
          FinancialKind.expense => 'إضافة مصروف',
          FinancialKind.scrapSale => 'بيع كسر وإضافة نقد',
          FinancialKind.customerReturn => 'إضافة مرتجع',
        };

  @override
  void initState() {
    super.initState();
    widget.syncTicks?.addListener(_accessChanged);
    unawaited(_loadScrapPreferences());
    unawaited(_loadLinePricing());
    if (widget.kind != FinancialKind.expense) {
      _items.add(_ItemEntry(scrap: widget.kind == FinancialKind.scrapSale));
    }
    _tenders.add(_TenderEntry(CashMethod.cash));
    final initial = widget.initialPayload;
    if (initial != null) _prefill(initial);
    if (widget.kind == FinancialKind.expense) _step = 2;
    if (widget.kind == FinancialKind.scrapSale) {
      _step = 1;
      _items.first.name.text = 'كسر';
    }
    if (widget.catalog != null) unawaited(_loadCatalogPages());
  }

  void _prefill(Map<String, Object?> initial) {
    String pounds(Object? wire) {
      final value = wire is String ? Piastres.parseWire(wire) : null;
      // U7: grouped like the cash field shows while typing («25,000»).
      return value is Accepted<Piastres>
          ? displayPounds(value.value.poundsText)
          : '';
    }

    for (final row in _items) {
      row.dispose();
    }
    _items.clear();
    for (final raw in (initial['items'] as List? ?? const [])) {
      if (raw is! Map) continue;
      final row = _ItemEntry(scrap: raw['category'] == 'scrap');
      row.category = raw['category'] as String;
      row.karat = raw['karat'] as int;
      row.name.text = raw['item_name'] as String? ?? '';
      // U7: a stored line has a known item; like the add form, the grid
      // picks the item and no extra «الفئة» dropdown appears.
      row.customName = false;
      row.originalMilligrams = raw['milligrams'] as String;
      final weight = Milligrams.parseWire(row.originalMilligrams!);
      if (weight is Accepted<Milligrams>) {
        // Two decimals like new entry. A weight left as shown keeps what
        // was recorded (see [FinancialItemInput.recordedMilligrams]).
        row.grams.text = gramFieldText(weight.value.value);
      }
      row.count.text = raw['count'] as String? ?? '1';
      row.price.text = pounds(raw['line_price_piastres']);
      _items.add(row);
    }
    if (_items.isNotEmpty) _activeEntry = _items.first;
    for (final row in _tenders) {
      row.dispose();
    }
    _tenders.clear();
    for (final raw in (initial['tenders'] as List? ?? const [])) {
      if (raw is! Map) continue;
      final method = CashMethod.byCode(raw['method'] as String? ?? '');
      if (method != null) {
        _tenders.add(
          _TenderEntry(method)..amount.text = pounds(raw['piastres']),
        );
      }
    }
    if (_tenders.isEmpty) _tenders.add(_TenderEntry(CashMethod.cash));
    _customerName.text = initial['customer_name'] as String? ?? '';
    _customerPhone.text = initial['customer_phone'] as String? ?? '';
    _note.text = initial['note'] as String? ?? '';
    _description.text = initial['description'] as String? ?? '';
    final pricing = initial['pricing'];
    if (pricing is Map) {
      _priceDetails = true;
      _basePrice.text = pounds(pricing['base_piastres']);
      _workmanship.text = pounds(pricing['workmanship_piastres']);
      _otherCharges.text = pounds(pricing['other_charges_piastres']);
      _discount.text = pounds(pricing['discount_piastres']);
      _otherChargesLabel.text = pricing['other_charges_label'] as String? ?? '';
    }
  }

  Future<void> _reviewEditedDraft(FinancialDraft draft) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final saved = await widget.onDraftReviewed!(draft);
      if (mounted && saved) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool _payloadHasLinePrices(Map<String, Object?>? payload) {
    final items = payload?['items'];
    return items is List &&
        items.any((item) => item is Map && item['line_price_piastres'] != null);
  }

  Future<void> _loadLinePricing() async {
    if (_payloadHasLinePrices(widget.initialPayload)) {
      if (mounted) setState(() => _linePricing = true);
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final on = prefs.getBool('trade_line_pricing_${widget.shopId}') ?? false;
      if (mounted) setState(() => _linePricing = on);
    } catch (_) {
      // A missing preference leaves the switch off.
    }
  }

  Future<void> _setLinePricing(bool on) async {
    setState(() {
      _linePricing = on;
      if (!on) {
        for (final row in _items) {
          row.price.clear();
        }
        if (_tenders.length == 1 &&
            _autoTenderText != null &&
            _tenders.single.amount.text == _autoTenderText) {
          _tenders.single.amount.clear();
        }
        _autoTenderText = null;
      }
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('trade_line_pricing_${widget.shopId}', on);
    } catch (_) {
      // The choice still applies to this screen when saving the preference fails.
    }
  }

  /// U4: with one payment line, its amount follows the line-price total until
  /// the owner types a different amount.
  void _syncTenderFromLinePrices() {
    if (!_linePricing || _tenders.length != 1) return;
    final amount = _tenders.single.amount;
    final current = amount.text;
    if (current.trim().isNotEmpty && current != _autoTenderText) return;
    final sum = _linePriceSum();
    final parsed = Piastres.parseWire(sum.toString());
    final text = sum > BigInt.zero && parsed is Accepted<Piastres>
        ? displayPounds(parsed.value.poundsText)
        : '';
    amount.text = text;
    _autoTenderText = text;
  }

  BigInt _linePriceSum() {
    var sum = BigInt.zero;
    for (final row in _items) {
      final parsed = Piastres.parsePounds(cashInputValue(row.price.text));
      if (parsed is Accepted<Piastres>) sum += parsed.value.value;
    }
    return sum;
  }

  String _signedPounds(BigInt piastres) {
    final negative = piastres < BigInt.zero;
    final magnitude = negative ? -piastres : piastres;
    final parsed = Piastres.parseWire(magnitude.toString());
    if (parsed is! Accepted<Piastres>) return '—';
    final text = parsed.value.poundsText;
    return displayPounds(negative ? '-$text' : text);
  }

  Widget _linePriceSummary(ThemeData theme) {
    final sum = _linePriceSum();
    final compared = Piastres.parsePounds(_totalPounds() ?? '');
    final difference = compared is Accepted<Piastres>
        ? sum - compared.value.value
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'مجموع أسعار الأصناف: ${_signedPounds(sum)}',
          key: const Key('trade-line-price-sum'),
        ),
        if (difference != null && difference != BigInt.zero)
          Text(
            'الفرق عن المدفوع: ${_signedPounds(difference)}',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
      ],
    );
  }

  Future<void> _loadScrapPreferences() async {
    final shop = widget.shopId;
    try {
      final prefs = await SharedPreferences.getInstance();
      final layout = migrateLedgerMetricLayout(
        prefs.getStringList('ledger_layout_$shop'),
      );
      if (mounted && widget.shopId == shop) {
        setState(() => _hiddenScrapKarats = layout.hiddenScrapKarats);
      }
    } catch (_) {
      // Existing measured entries remain available if local preferences fail.
    }
  }

  @override
  void dispose() {
    for (final item in _items) {
      item.dispose();
    }
    for (final tender in _tenders) {
      tender.dispose();
    }
    _description.dispose();
    _customerName.dispose();
    _customerPhone.dispose();
    _note.dispose();
    _basePrice.dispose();
    _workmanship.dispose();
    _otherCharges.dispose();
    _otherChargesLabel.dispose();
    _discount.dispose();
    _guideScroll.dispose();
    widget.syncTicks?.removeListener(_accessChanged);
    _gramsFocus.dispose();
    _tenderFocus.dispose();
    _otherCatalog.dispose();
    super.dispose();
  }

  String? _totalPounds() {
    var sum = BigInt.zero;
    for (final tender in _tenders) {
      final parsed = Piastres.parsePounds(cashInputValue(tender.amount.text));
      if (parsed is! Accepted<Piastres>) return null;
      sum += parsed.value.value;
    }
    final parsed = Piastres.parseWire(sum.toString());
    return parsed is Accepted<Piastres> ? parsed.value.poundsText : null;
  }

  void _accessChanged() {
    if (mounted) setState(() {});
  }

  void _startReview() {
    if (widget.canRead?.call() == false ||
        widget.canWrite?.call() == false ||
        _busy) {
      return;
    }
    final phoneState = _phoneField.currentState;
    final storedPhone = _customerPhone.text.trim();
    if (phoneState != null
        ? !phoneState.validate()
        : storedPhone.isNotEmpty &&
              checkCustomerPhone(egypt, storedPhone) is PhoneRejected) {
      setState(() => _error = 'راجع رقم الهاتف.');
      return;
    }
    if (_fastEntry &&
        _linePricing &&
        _items.any((row) => row.price.text.trim().isEmpty)) {
      setState(() => _error = 'أدخل سعر كل صنف أو أوقف «سعر لكل صنف».');
      return;
    }
    if (widget.kind != FinancialKind.expense) {
      for (final row in _items) {
        final grams = canonicalNumericEntry(
          row.grams.text,
          decimalPlaces: gramDecimalPlaces,
        );
        if (grams == null) {
          setState(() => _error = 'راجع اسم الصنف والعدد والوزن.');
          return;
        }
        row.grams.text = grams;
      }
    }
    InvoicePricing? pricing;
    if (_priceDetails) {
      final result = _composePricing();
      if (result is! Accepted<InvoicePricing>) {
        setState(() {
          _error =
              'راجع السعر الأساسي والمصنعية والرسوم واسمها والخصم. يجب أن يكون الإجمالي أكبر من صفر.';
          _review = null;
        });
        return;
      }
      pricing = result.value;
    }
    final result = FinancialDraft.compose(
      kind: widget.kind,
      pricing: pricing,
      totalPounds: pricing?.total.poundsText ?? _totalPounds() ?? '',
      items: [
        for (final item in _items)
          FinancialItemInput(
            category: item.category,
            karat: item.karat,
            grams: item.grams.text,
            count: item.count.text,
            // Scrap in a sale is printed «كسر عيار 21» (owner note B1 of
            // 2026-12-07, ADR 0058 decision 16).
            name: widget.kind == FinancialKind.sale && item.category == 'scrap'
                ? 'كسر عيار ${item.karat}'
                : item.name.text,
            linePricePounds: cashInputValue(item.price.text),
            recordedMilligrams: item.originalMilligrams,
          ),
      ],
      tenders: [
        for (final tender in _tenders)
          FinancialTenderInput(
            method: tender.method,
            pounds: cashInputValue(tender.amount.text),
          ),
      ],
      description: _description.text,
      customerName: _customerName.text,
      customerPhone: _customerPhone.text,
      note: _note.text,
    );
    if (result.draft != null && widget.onDraftReviewed != null) {
      unawaited(_reviewEditedDraft(result.draft!));
      return;
    }
    setState(() {
      _error = result.issue == null ? null : _issueCopy(result.issue!);
      _review = result.draft;
      _lastPieceNotices = const [];
    });
    final draft = result.draft;
    if (draft != null && widget.kind == FinancialKind.sale) {
      unawaited(_checkLastPieces(draft));
    }
  }

  Future<void> _checkLastPieces(FinancialDraft draft) async {
    final gateway = widget.catalog;
    if (gateway == null) return;
    try {
      final grid = await gateway.itemGrid(callerUserId: widget.userId);
      if (!mounted || !identical(_review, draft)) return;
      setState(
        () => _lastPieceNotices = lastPieceWeightNotices(grid, draft.items),
      );
    } catch (_) {
      // The rule still applies on the server; only the advance notice is lost.
    }
  }

  Widget _lastPieceBanner(LastPieceWeightNotice notice) {
    final difference = notice.differenceMilligrams;
    final abs = difference.isNegative ? -difference : difference;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: AppBanner(
        key: Key('trade-last-piece-${notice.itemName}-${notice.karat}'),
        tone: MessageTone.info,
        title: 'آخر قطعة من «${notice.itemName}» عيار ${notice.karat}',
        message:
            'وزنها المسجّل ${displayGoldEffect(notice.recordedMilligrams)} وسيُخصم كاملًا. '
            'الفرق ${displayGoldEffect(abs)} '
            '${difference.isNegative ? 'زيادة' : 'نقص'} يُسجَّل تسوية مخزون.',
      ),
    );
  }

  DomainResult<InvoicePricing> _composePricing() => InvoicePricing.compose(
    basePounds: cashInputValue(_basePrice.text),
    workmanshipPounds: cashInputValue(_workmanship.text),
    otherChargesPounds: cashInputValue(_otherCharges.text),
    otherChargesLabel: _otherChargesLabel.text,
    discountPounds: cashInputValue(_discount.text),
  );

  Widget _priceField(
    String key,
    String label,
    TextEditingController controller,
  ) => ledgerMoneyField(
    key: Key(key),
    context: context,
    controller: controller,
    label: label,
    textInputAction: TextInputAction.next,
    onChanged: (_) => setState(() {
      if (_fastEntry) _priceDetails = true;
    }),
    onSubmitted: (_) => FocusScope.of(context).nextFocus(),
  );

  List<Widget> _pricingFields(ThemeData theme) {
    final result = _composePricing();
    return [
      _priceField('trade-base-price', 'السعر الأساسي ', _basePrice),
      const SizedBox(height: 12),
      LedgerFieldPair(
        first: _priceField('trade-workmanship', 'المصنعية ', _workmanship),
        second: _priceField('trade-discount', 'الخصم ', _discount),
      ),
      const SizedBox(height: 12),
      LedgerFieldPair(
        first: _priceField('trade-other-charges', 'رسوم أخرى ', _otherCharges),
        second: TextField(
          key: const Key('trade-other-label'),
          controller: _otherChargesLabel,
          maxLength: 120,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() {}),
          // No «0/120» under a short name: the pair's two fields stay level.
          decoration: ledgerFieldDecoration(
            context,
            label: 'اسم الرسوم الأخرى',
          ).copyWith(counterText: ''),
        ),
      ),
      const SizedBox(height: 12),
      Text(
        'الإجمالي بعد التعديلات: ${result is Accepted<InvoicePricing> ? displayPounds(result.value.total.poundsText) : '—'}',
        key: const Key('trade-adjusted-total'),
        style: theme.textTheme.titleMedium,
      ),
      const SizedBox(height: 20),
    ];
  }

  Future<void> _submit() async {
    final draft = _review;
    if (draft == null || _busy) return;
    // Practice is a local draft. This guard precedes keys, persistence and RPCs.
    if (widget.practice) {
      if (mounted) Navigator.pop(context, false);
      return;
    }
    var commandSaved = false;
    setState(() {
      _busy = true;
      _error = null;
      _key ??= newIdempotencyKey();
    });
    try {
      final returnSide = widget.exchangeReturnPayload;
      final exchange = returnSide == null
          ? null
          : <String, Object?>{
              'version': 1,
              'kind': 'exchange',
              'expected_day_id': returnSide['expected_day_id'],
              'expected_day_version': returnSide['expected_day_version'],
              'note': returnSide['note'],
              'return': Map<String, Object?>.from(returnSide)
                ..remove('version')
                ..remove('expected_day_id')
                ..remove('expected_day_version'),
              'replacement': draft.toJson(),
            };
      _frozenBody ??= {
        'p_idempotency_key': _key!,
        'p_payload': exchange ?? draft.toJson(),
      };
      await _pending.save(
        widget.userId,
        widget.shopId,
        PendingFinancialCommand(
          key: _key!,
          kind: exchange != null
              ? 'exchange'
              : widget.kind == FinancialKind.scrapSale
              ? 'scrap_sale'
              : widget.kind == FinancialKind.customerReturn
              ? 'customer_return'
              : widget.kind.name,
          body: _frozenBody!,
        ),
      );
      commandSaved = true;
      final result = widget.kind == FinancialKind.customerReturn
          ? await (widget.gateway as CustomerReturnGateway).postCustomerReturn(
              callerUserId: widget.userId,
              idempotencyKey: _key!,
              payload: Map<String, Object?>.from(
                _frozenBody!['p_payload']! as Map,
              ),
            )
          : exchange != null
          ? await (widget.gateway as ExchangeGateway).postExchange(
              callerUserId: widget.userId,
              idempotencyKey: _key!,
              payload: Map<String, Object?>.from(
                _frozenBody!['p_payload']! as Map,
              ),
            )
          : await widget.gateway.postTrade(
              callerUserId: widget.userId,
              idempotencyKey: _key!,
              draft: draft,
            );
      if (!mounted) return;
      if (result is FinancialCommitted) {
        await _pending.clear(widget.userId, widget.shopId, _key!);
        if (!mounted) return;
        setState(() {
          _committed = true;
          _operationId = result.operationId;
          _unknown = false;
          _error = null;
        });
        return;
      }
      if (result is FinancialRejected) {
        await _pending.clear(widget.userId, widget.shopId, _key!);
        if (!mounted) return;
        setState(() {
          _unknown = false;
          _error =
              widget.kind == FinancialKind.customerReturn &&
                  result.code == 'negative_owned_balance'
              ? 'الرصيد النقدي في وسيلة الدفع لا يكفي لرد المبلغ.'
              : _serverCopy(result.code);
          _key = null;
          _frozenBody = null;
          if (widget.exchangeReturnPayload != null) _review = null;
        });
        return;
      }
      await _reconcile();
    } catch (_) {
      if (mounted) {
        setState(() {
          _unknown = commandSaved;
          if (!commandSaved) {
            _key = null;
            _frozenBody = null;
          }
          _error = commandSaved
              ? 'حالة العملية غير مؤكدة. تحقق من الحالة قبل المتابعة.'
              : 'تعذر حفظ العملية على هذا الجهاز. راجع أي عملية معلقة وحاول مجدداً.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkStatus() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _reconcile();
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'تعذر التحقق من الحالة. حاول مرة أخرى.');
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
      if (!mounted) return;
      setState(() {
        _committed = true;
        _operationId = status.operationId;
        _unknown = false;
        _error = null;
      });
    } else if (status is StatusAbsent) {
      setState(() {
        _unknown = false;
        _error = 'لم نتأكد من حفظ العملية. أعد المحاولة دون تغيير البيانات.';
      });
    } else {
      setState(() {
        _unknown = true;
        _error =
            'حالة العملية غير مؤكدة. تحقق من الاتصال ثم اضغط «التحقق من الحالة».';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (widget.canRead?.call() == false) {
      return Scaffold(
        appBar: AppBar(title: Text(_title)),
        body: const Center(
          child: Text('لم تعد بيانات العملية متاحة لهذا الحساب.'),
        ),
      );
    }
    return PopScope(
      canPop: !_busy && !_unknown,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: !widget.sheet,
          title: Text(widget.practice ? 'تدريب على أول بيع' : _title),
          actions: [
            if (widget.sheet)
              IconButton(
                key: const Key('trade-sheet-close'),
                tooltip: 'إغلاق',
                onPressed: _busy || _unknown
                    ? null
                    : () => Navigator.pop(context, false),
                icon: const Icon(Icons.close),
              ),
          ],
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                children: [
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          _error!,
                          key: const Key('trade-message'),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: ListView(
                      controller: _guideScroll,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                      children: [
                        if (widget.practice) ...[
                          const Text(
                            'تدريب فقط — لن يُحفظ بيع ولن يتغير النقد أو الذهب.',
                            key: Key('practice-draft-label'),
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (_committed)
                          ..._successWidgets(theme)
                        else if (_review == null)
                          ..._stepWidgets(theme)
                        else
                          ..._reviewWidgets(theme),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Align(
            alignment: Alignment.bottomCenter,
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 752),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: _committed
                      ? FilledButton(
                          key: const Key('trade-done'),
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('العودة إلى الدفتر'),
                        )
                      : _unknown
                      ? FilledButton.icon(
                          key: const Key('trade-check-status'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                          ),
                          onPressed: _busy ? null : _checkStatus,
                          icon: const Icon(Icons.sync),
                          label: const Text('التحقق من الحالة'),
                        )
                      : FilledButton(
                          key: Key(
                            _review != null
                                ? 'trade-confirm'
                                : _fastEntry ||
                                      _step == 3 ||
                                      (widget.kind == FinancialKind.scrapSale &&
                                          _step == 2) ||
                                      widget.kind == FinancialKind.expense
                                ? 'trade-review'
                                : 'trade-next',
                          ),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                          ),
                          onPressed: _busy || widget.canWrite?.call() == false
                              ? null
                              : _review == null
                              ? (_fastEntry ? _reviewFast : _nextStep)
                              : _submit,
                          child: Text(
                            _busy
                                ? 'جارٍ حفظ العملية…'
                                : _review == null
                                ? (_fastEntry ||
                                          _step == 3 ||
                                          (widget.kind ==
                                                  FinancialKind.scrapSale &&
                                              _step == 2) ||
                                          widget.kind == FinancialKind.expense
                                      ? 'مراجعة العملية'
                                      : 'التالي')
                                : widget.practice
                                ? 'إنهاء التدريب دون حفظ'
                                : widget.kind == FinancialKind.customerReturn
                                ? 'تأكيد المرتجع'
                                : widget.exchangeReturnPayload != null
                                ? 'تأكيد الاستبدال'
                                : 'تأكيد $_title',
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _reviewFast() {
    FocusScope.of(context).unfocus();
    if (!_itemsReady()) return;
    _startReview();
  }

  bool _itemsReady() {
    for (final row in _items) {
      if (row.customName && row.name.text.trim().isEmpty) {
        row.name.text = 'أخرى';
      }
    }
    if (_items.any((row) => row.name.text.trim().isEmpty)) {
      setState(() => _error = 'اختر الصنف.');
      return false;
    }
    for (final row in _items) {
      final grams = Milligrams.parseGrams(row.grams.text);
      final count = PieceCount.parseWire(row.count.text);
      if (row.name.text.trim().isEmpty ||
          grams is! Accepted<Milligrams> ||
          grams.value.value == BigInt.zero ||
          (row.category != 'scrap' &&
              (count is! Accepted<PieceCount> ||
                  count.value.value == BigInt.zero))) {
        setState(() => _error = 'راجع اسم الصنف والعدد والوزن.');
        return false;
      }
    }
    return true;
  }

  void _nextStep() {
    FocusScope.of(context).unfocus();
    for (final row in _items) {
      if (row.customName && row.name.text.trim().isEmpty) {
        row.name.text = 'أخرى';
      }
    }
    if (_step == 0 && _items.any((row) => row.name.text.trim().isEmpty)) {
      setState(() => _error = 'اختر الصنف.');
      return;
    }
    if (_step == 1) {
      for (final row in _items) {
        final grams = Milligrams.parseGrams(row.grams.text);
        final count = PieceCount.parseWire(row.count.text);
        if (row.name.text.trim().isEmpty ||
            grams is! Accepted<Milligrams> ||
            grams.value.value == BigInt.zero ||
            (row.category != 'scrap' &&
                (count is! Accepted<PieceCount> ||
                    count.value.value == BigInt.zero))) {
          setState(() => _error = 'راجع اسم الصنف والعدد والوزن.');
          return;
        }
      }
    }
    if (_step == 3 ||
        widget.kind == FinancialKind.expense ||
        (widget.kind == FinancialKind.scrapSale && _step == 2)) {
      _startReview();
      return;
    }
    setState(() {
      _step++;
      _error = null;
    });
    _guideScroll.jumpTo(0);
  }

  Widget _progress(ThemeData theme) {
    if (widget.kind == FinancialKind.scrapSale) {
      final active = _review != null
          ? 2
          : _step == 1
          ? 0
          : 1;
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(
          children: [
            for (final entry in const [
              'الوزن والعيار',
              'الدفع',
              'التأكيد',
            ].indexed)
              Expanded(
                child: Semantics(
                  selected: entry.$1 == active,
                  child: Text(
                    entry.$2,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: entry.$1 == active
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(
        children: [
          for (var index = 0; index < 5; index++)
            Expanded(
              child: Semantics(
                selected: (_review == null ? _step : 4) == index,
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 12,
                      backgroundColor: (_review == null ? _step : 4) == index
                          ? theme.colorScheme.primary
                          : theme.colorScheme.surfaceContainerHighest,
                      foregroundColor: (_review == null ? _step : 4) == index
                          ? theme.colorScheme.onPrimary
                          : theme.colorScheme.onSurfaceVariant,
                      child: Text(
                        '${index + 1}',
                        style: theme.textTheme.labelSmall,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      const [
                        'الصنف',
                        'البيانات',
                        'الدفع',
                        'التفاصيل',
                        'تأكيد',
                      ][index],
                      style: theme.textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _stepWidgets(ThemeData theme) {
    if (_fastEntry) return _fastEntryWidgets(theme);
    return [
      if (widget.kind != FinancialKind.expense) _progress(theme),
      if (_step == 0) ...[
        Text('اختر الصنف', style: theme.textTheme.titleLarge),
        const SizedBox(height: 16),
        _categoryChooser(theme),
      ],
      if (_step == 1) ...[
        Text('تفاصيل الأصناف', style: theme.textTheme.titleLarge),
        const SizedBox(height: 12),
        for (var index = 0; index < _items.length; index++) ...[
          _itemCard(index, theme),
          const SizedBox(height: 12),
        ],
        _addItemButton(),
      ],
      if (_step == 2) ...[
        // U5: what the expense is for comes before how it was paid.
        if (widget.kind == FinancialKind.expense) ...[
          TextField(
            key: const Key('trade-description'),
            controller: _description,
            textInputAction: TextInputAction.next,
            decoration: ledgerFieldDecoration(context, label: 'وصف المصروف'),
          ),
          const SizedBox(height: 24),
        ],
        Text('طرق الدفع', style: theme.textTheme.titleLarge),
        const SizedBox(height: 16),
        if (widget.kind == FinancialKind.purchase) ...[
          TextField(
            key: const Key('trade-seller-name'),
            controller: _customerName,
            decoration: ledgerFieldDecoration(
              context,
              label: 'اسم العميل (اختياري)',
            ),
          ),
          const SizedBox(height: 16),
        ],
        for (var index = 0; index < _tenders.length; index++) ...[
          _tenderCard(index),
          const SizedBox(height: 12),
        ],
        if (_tenders.length < 4)
          OutlinedButton.icon(
            key: const Key('trade-add-tender'),
            onPressed: () {
              final used = _tenders.map((r) => r.method).toSet();
              setState(
                () => _tenders.add(
                  _TenderEntry(
                    CashMethod.canonicalOrder.firstWhere(
                      (method) => !used.contains(method),
                    ),
                  ),
                ),
              );
            },
            icon: const Icon(Icons.add),
            label: const Text('إضافة طريقة دفع'),
          ),
        const SizedBox(height: 16),
        Text(
          'الإجمالي: ${displayPounds(_totalPounds() ?? '—')}',
          style: theme.textTheme.titleLarge,
        ),
        if (widget.kind == FinancialKind.sale ||
            widget.kind == FinancialKind.purchase) ...[
          CheckboxListTile(
            key: const Key('trade-price-details'),
            value: _priceDetails,
            title: const Text('تفصيل السعر والمصنعية'),
            contentPadding: EdgeInsets.zero,
            onChanged: (value) =>
                setState(() => _priceDetails = value ?? false),
          ),
          if (_priceDetails) ..._pricingFields(theme),
        ],
        if (widget.kind == FinancialKind.scrapSale)
          TextField(
            key: const Key('trade-note'),
            controller: _note,
            maxLines: 3,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => dismissKeyboard(),
            onTapOutside: dismissKeyboardOnTapOutside,
            decoration: ledgerFieldDecoration(
              context,
              label: 'ملاحظات (اختياري)',
            ),
          ),
      ],
      if (_step == 3) ...[
        Text('تفاصيل إضافية (اختياري)', style: theme.textTheme.titleLarge),
        const SizedBox(height: 16),
        if (widget.kind != FinancialKind.purchase) ...[
          TextField(
            key: const Key('trade-customer-name'),
            controller: _customerName,
            decoration: ledgerFieldDecoration(context, label: 'اسم العميل'),
          ),
          const SizedBox(height: 16),
        ],
        CustomerPhoneField(
          key: _phoneField,
          controller: _customerPhone,
          fieldKey: const Key('trade-customer-phone'),
          label: 'رقم الهاتف',
          defaultCountry: _defaultPhoneCountry,
        ),
        const SizedBox(height: 16),
        TextField(
          key: const Key('trade-note'),
          controller: _note,
          maxLines: 3,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => dismissKeyboard(),
          onTapOutside: dismissKeyboardOnTapOutside,
          decoration: ledgerFieldDecoration(context, label: 'ملاحظات'),
        ),
      ],
      if (_step > (widget.kind == FinancialKind.scrapSale ? 1 : 0) &&
          widget.kind != FinancialKind.expense)
        TextButton.icon(
          key: const Key('trade-back'),
          onPressed: () => setState(() {
            _step--;
            _error = null;
          }),
          icon: const Icon(Icons.arrow_back),
          label: const Text('رجوع'),
        ),
    ];
  }

  List<Widget> _fastEntryWidgets(ThemeData theme) => [
    Text('الصنف والوزن والدفع', style: theme.textTheme.titleLarge),
    const SizedBox(height: 8),
    Text(
      'العميل والتفاصيل اختيارية. راجع الأثر قبل التأكيد.',
      style: theme.textTheme.bodyMedium,
    ),
    const SizedBox(height: 12),
    _categoryChooser(theme),
    const SizedBox(height: 12),
    SwitchListTile(
      key: const Key('trade-line-pricing'),
      contentPadding: EdgeInsets.zero,
      title: const Text('سعر لكل صنف'),
      value: _linePricing,
      onChanged: _busy ? null : _setLinePricing,
    ),
    for (var index = 0; index < _items.length; index++) ...[
      _itemCard(index, theme),
      const SizedBox(height: 12),
    ],
    if (_linePricing) ...[_linePriceSummary(theme), const SizedBox(height: 12)],
    _addItemButton(),
    const SizedBox(height: 16),
    ..._paymentFields(theme),
    if (widget.initialPayload?['pricing'] is Map) ..._pricingFields(theme),
    if (widget.kind == FinancialKind.sale ||
        widget.kind == FinancialKind.purchase ||
        widget.kind == FinancialKind.customerReturn)
      ExpansionTile(
        key: const Key('trade-customer-disclosure'),
        childrenPadding: const EdgeInsetsDirectional.only(top: 12, bottom: 8),
        title: const Text('تفاصيل العميل (اختياري)'),
        children: [
          if (widget.initialPayload != null) ...[
            TextField(
              key: const Key('trade-edit-description'),
              controller: _description,
              decoration: ledgerFieldDecoration(context, label: 'الوصف'),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            key: const Key('trade-customer-name'),
            controller: _customerName,
            onChanged: (_) => setState(() {}),
            decoration: ledgerFieldDecoration(
              context,
              label: 'اسم العميل (اختياري)',
            ),
          ),
          const SizedBox(height: 12),
          CustomerPhoneField(
            key: _phoneField,
            controller: _customerPhone,
            fieldKey: const Key('trade-customer-phone'),
            label: 'رقم الهاتف',
            defaultCountry: _defaultPhoneCountry,
            onChanged: (_) => setState(() {}),
          ),
          if ((widget.kind == FinancialKind.sale ||
                  widget.kind == FinancialKind.purchase) &&
              (_customerName.text.trim().isNotEmpty ||
                  _customerPhone.text.trim().isNotEmpty)) ...[
            const SizedBox(height: 8),
            Text(
              key: const Key('trade-customer-capture-hint'),
              'يُحفظ العميل تلقائيًا في بيانات العملاء بعد تأكيد العملية.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            key: const Key('trade-note'),
            controller: _note,
            maxLines: 3,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => FocusScope.of(context).unfocus(),
            onTapOutside: (_) => FocusScope.of(context).unfocus(),
            decoration: ledgerFieldDecoration(context, label: 'ملاحظات'),
          ),
        ],
      ),
    if (widget.kind != FinancialKind.sale &&
        widget.kind != FinancialKind.purchase &&
        widget.kind != FinancialKind.customerReturn)
      ExpansionTile(
        key: const Key('trade-notes-disclosure'),
        childrenPadding: const EdgeInsetsDirectional.only(top: 12, bottom: 8),
        title: const Text('ملاحظات (اختياري)'),
        children: [
          TextField(
            key: const Key('trade-note'),
            controller: _note,
            maxLines: 3,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => FocusScope.of(context).unfocus(),
            onTapOutside: (_) => FocusScope.of(context).unfocus(),
            decoration: ledgerFieldDecoration(context, label: 'ملاحظات'),
          ),
        ],
      ),
  ];

  List<(String, String)> get _otherChoices {
    // Built-ins (main tiles and «أخرى») first; a stored singular such as
    // «دبلة» joins its built-in «دبل» instead of showing twice (C-D3).
    final seen = {...jewelryBuiltIns};
    return [
      for (final name in tradeOtherJewelryNames)
        if (!itemDeleted(_itemStates, name)) (name, 'worked_jewelry'),
      for (final entry in _itemStates.entries)
        if (entry.value &&
            !isPooledOpeningItem(entry.key) &&
            !reservedItemNames.contains(entry.key) &&
            seen.add(entry.key))
          (entry.key, 'worked_jewelry'),
      for (final product in _products)
        if (product.category == 'worked_jewelry' &&
            !isPooledOpeningItem(product.name) &&
            !itemDeleted(_itemStates, product.name) &&
            seen.add(canonicalJewelryName(product.name)))
          (canonicalJewelryName(product.name), product.category),
    ];
  }

  int _categoryKarat(String name) {
    final wanted = canonicalJewelryName(name);
    for (final product in _products) {
      if (product.category == 'worked_jewelry' &&
          canonicalJewelryName(product.name) == wanted) {
        return product.karat;
      }
    }
    return 18;
  }

  static const _mainNames = {
    'خواتم',
    'حلقان',
    'سلاسل',
    'تعاليق',
    'جنيهات',
    'سبائك',
    'كسر',
    'أخرى',
  };

  List<TradeItemChoice> _mainChoices({required bool includeOther}) => [
    if (widget.kind != FinancialKind.scrapSale) ...[
      // A main tile goes when the owner deleted its item.
      if (!itemDeleted(_itemStates, 'خواتم'))
        const TradeItemChoice(
          'خواتم',
          'worked_jewelry',
          icon: JewelryGlyph(JewelryKind.ring),
        ),
      if (!itemDeleted(_itemStates, 'حلقان'))
        const TradeItemChoice(
          'حلقان',
          'worked_jewelry',
          icon: JewelryGlyph(JewelryKind.earrings),
        ),
      if (!itemDeleted(_itemStates, 'سلاسل'))
        const TradeItemChoice(
          'سلاسل',
          'worked_jewelry',
          icon: JewelryGlyph(JewelryKind.necklace),
        ),
      if (!itemDeleted(_itemStates, 'تعاليق'))
        const TradeItemChoice(
          'تعاليق',
          'worked_jewelry',
          icon: JewelryGlyph(JewelryKind.pendant),
        ),
      const TradeItemChoice(
        'جنيهات',
        'coin',
        icon: JewelryGlyph(JewelryKind.coin),
      ),
      const TradeItemChoice(
        'سبائك',
        'bullion',
        icon: JewelryGlyph(JewelryKind.bullion),
      ),
    ],
    if (widget.kind == FinancialKind.purchase ||
        widget.kind == FinancialKind.sale ||
        widget.kind == FinancialKind.scrapSale)
      const TradeItemChoice(
        'كسر',
        'scrap',
        icon: Icon(Icons.content_cut_outlined),
      ),
    if (includeOther && widget.kind != FinancialKind.scrapSale)
      const TradeItemChoice(
        'أخرى',
        'worked_jewelry',
        icon: Icon(Icons.category_outlined),
      ),
  ];

  void _publishOthers() {
    _otherCatalog.value = TradeOtherCatalog(
      choices: [
        for (final choice in _otherChoices)
          TradeItemChoice(choice.$1, choice.$2),
      ],
      loading: _productsLoading,
      failed: _productsFailed,
      hasMore: _productCursor != null,
    );
  }

  Widget _categoryChooser(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TradeChoiceGrid(
          columns: 4,
          compactColumns: 3,
          children: [
            for (final choice in _mainChoices(includeOther: true))
              TradeChoiceTile(
                key: Key('trade-select-${choice.label}'),
                label: choice.label,
                icon: choice.icon,
                selected: _choiceSelected(choice.label),
                onTap: () => _chooseCategory(choice.label, choice.category),
              ),
          ],
        ),
        if (_showOther) ...[
          const SizedBox(height: AppTokens.spaceMd),
          Row(
            children: [
              Expanded(
                child: Text(
                  'أصناف أخرى',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (_productsLoading)
                const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: AppTokens.spaceSm),
          _otherCategoryGrid(theme),
          if (_productsFailed)
            TextButton.icon(
              onPressed: _productsLoading
                  ? null
                  : () => _loadProducts(reset: true),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('تعذر تحميل أصناف المتجر. إعادة المحاولة'),
            ),
          if (_productCursor != null)
            TextButton.icon(
              onPressed: _productsLoading
                  ? null
                  : () => _loadProducts(reset: false),
              icon: const Icon(Icons.expand_more_rounded),
              label: const Text('عرض المزيد من أصناف المتجر'),
            ),
        ],
      ],
    );
  }

  Widget _otherCategoryGrid(ThemeData theme) {
    return TradeChoiceGrid(
      key: const Key('trade-other-grid'),
      columns: 5,
      compactColumns: 3,
      children: [
        for (final choice in _otherChoices)
          TradeChoiceTile(
            key: Key('trade-select-${choice.$1}'),
            label: choice.$1,
            dense: true,
            selected: _active.name.text == choice.$1,
            onTap: () => setState(() {
              final item = _active;
              item.customName = false;
              item.countFromPicker = false;
              _showOther = true;
              item.name.text = choice.$1;
              final booked = _bookedCategory(choice.$2);
              item.category = booked;
              item.karat = _bookedKarat(booked, _categoryKarat(choice.$1));
            }),
          ),
      ],
    );
  }

  Future<TradeItemChoice?> _openItemPicker({required bool createOnly}) {
    _publishOthers();
    return showTradeItemPicker(
      context,
      title: 'اختر نوع القطعة التالية',
      mainChoices: createOnly ? const [] : _mainChoices(includeOther: false),
      others: _otherCatalog,
      reservedNames: _mainNames,
      onRetry: widget.catalog == null ? null : () => _loadProducts(reset: true),
      onMore: widget.catalog == null ? null : () => _loadProducts(reset: false),
      onCreate: null,
      createOnly: createOnly,
    );
  }

  Widget _addItemButton() => TradeAddItemButton(
    key: const Key('trade-add-item'),
    itemCount: _items.length,
    scrap: widget.kind == FinancialKind.scrapSale,
    onPressed: _busy || _unknown ? null : _addAnotherItem,
  );

  bool _choiceSelected(String label) {
    final item = _active;
    if (label == 'أخرى') return _showOther;
    if (label == 'جنيهات') return item.category == 'coin';
    if (label == 'سبائك') return item.category == 'bullion';
    return item.name.text == label;
  }

  Future<void> _addAnotherItem() async {
    if (_busy || _unknown || widget.canWrite?.call() == false) return;
    if (widget.kind == FinancialKind.scrapSale) {
      final row = _ItemEntry(scrap: true)..name.text = 'كسر';
      setState(() {
        _items.add(row);
        _activeEntry = row;
      });
      _scrollToItem(row);
      return;
    }
    final choice = await _openItemPicker(createOnly: false);
    if (!mounted || choice == null) return;
    await _chooseCategory(choice.label, choice.category, add: true);
  }

  Future<void> _chooseCategory(
    String label,
    String category, {
    _ItemEntry? target,
    bool add = false,
  }) async {
    if (_busy || _unknown || widget.canWrite?.call() == false) return;
    final row = add
        ? _ItemEntry(scrap: category == 'scrap')
        : target ?? _active;
    if (category == 'coin' || category == 'bullion') {
      // With an item reader the picker reads his items itself each time it
      // opens and never offers the ready list (owner note A10, ADR 0058).
      final selected = await showTradeNominalPicker(
        context,
        category: category,
        suggestions: widget.catalog == null
            ? nominalSuggestionsFor(
                category: category,
                catalog: _nominalChoices(category),
              )
            : const [],
        load: widget.catalog == null ? null : () => _readShopNominals(category),
      );
      if (!mounted ||
          selected == null ||
          widget.canRead?.call() == false ||
          widget.canWrite?.call() == false) {
        if (add) row.dispose();
        return;
      }
      if (!add && !_items.contains(row)) return;
      final created = <_ItemEntry>[];
      setState(() {
        if (add) _items.add(row);
        _activeEntry = row;
        final position = _items.indexOf(row);
        for (final entry in selected.indexed) {
          final line = entry.$1 == 0 ? row : _ItemEntry();
          final booked = _bookedCategory(category);
          line.category = booked;
          line.customName = false;
          line.karat = _bookedKarat(booked, category == 'coin' ? 21 : 24);
          line.name.text = entry.$2.suggestion.label;
          line.count.text = entry.$2.count.wire;
          line.countFromPicker = true;
          // Two decimals, as every weight is shown (ADR 0050): «8.00».
          line.grams.text = gramFieldText(entry.$2.milligrams.value);
          if (entry.$1 > 0) _items.insert(position + entry.$1, line);
          created.add(line);
        }
        _showOther = false;
        _error = null;
        if (!_fastEntry) _step = 1;
      });
      if (widget.kind == FinancialKind.purchase &&
          (category == 'coin' || category == 'bullion') &&
          created.isNotEmpty) {
        await _askPurchaseStockOrScrap(created, category);
      }
    } else {
      setState(() {
        if (add) _items.add(row);
        _activeEntry = row;
        row.customName = false;
        row.countFromPicker = false;
        row.name.text = label == 'أخرى' ? '' : label;
        final booked = _bookedCategory(category);
        row.category = booked;
        row.karat = _bookedKarat(booked, _categoryKarat(label));
        _showOther =
            label == 'أخرى' ||
            _otherChoices.any((choice) => choice.$1 == label);
        _error = null;
        if (add && !_fastEntry) _step = 1;
      });
    }
    if (label != 'أخرى') _scrollToItem(row);
  }

  void _scrollToItem(_ItemEntry row) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = row.anchor.currentContext;
      if (!mounted || target == null) return;
      Scrollable.ensureVisible(
        target,
        alignment: .15,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
      );
    });
  }

  String _purchaseEffectLine(Map<String, Object?> item) {
    final karat = item['karat'];
    final weight = displayGoldEffect(
      BigInt.parse(item['milligrams'] as String),
    );
    if (item['category'] == 'scrap') {
      return 'يزيد الكسر عيار $karat: $weight';
    }
    if (item['category'] == 'coin') {
      return 'يزيد مخزون الجنيهات عيار $karat: $weight · ${item['count']} قطعة';
    }
    if (item['category'] == 'bullion') {
      return 'يزيد مخزون السبائك عيار $karat: $weight · ${item['count']} قطعة';
    }
    return 'يزيد مخزون ${item['item_name']} عيار $karat: $weight · ${item['count']} قطعة';
  }

  /// Owner note A9 of 2026-12-07: one sheet for every coin or bar picked
  /// together, a tick per line, all ticked. A ticked line stays in its stock;
  /// an unticked one is booked as scrap at its forced karat (ADR 0057
  /// decision 1). Closing the sheet keeps every line in stock, as «نعم» did.
  Future<void> _askPurchaseStockOrScrap(
    List<_ItemEntry> lines,
    String originalCategory,
  ) async {
    final stockLabel = originalCategory == 'coin' ? 'الجنيهات' : 'السبائك';
    final karat = purchaseScrapKarat(originalCategory);
    final labels = [
      for (final line in lines)
        line.count.text.trim().isEmpty
            ? line.name.text
            : '${line.name.text} × ${line.count.text.trim()}',
    ];
    final kept = await showModalBottomSheet<List<bool>>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _PurchaseStockSheet(
        title: 'إضافة إلى مخزون $stockLabel',
        labels: labels,
        scrapKarat: karat,
      ),
    );
    if (!mounted || kept == null) return;
    setState(() {
      for (final (index, line) in lines.indexed) {
        if (kept[index] || !_items.contains(line)) continue;
        // Owner, 2026-11-30: «السبايك كلها عيار ٢٤» and a coin goes «إجباري في
        // كسر الـ ٢١». The karat is never asked.
        line.category = 'scrap';
        line.karat = karat;
        line.karatForced = true;
        line.name.text = 'كسر';
        line.count.clear();
        line.countFromPicker = false;
        line.customName = false;
      }
    });
  }

  bool get _canSendInvoice =>
      widget.canSendInvoice &&
      widget.kind == FinancialKind.sale &&
      widget.gateway is InvoiceDispatchGateway &&
      _operationId != null &&
      _operationId!.isNotEmpty;

  Future<void> _loadCatalogPages() async {
    final gateway = widget.catalog;
    if (gateway == null) return;
    final generation = ++_catalogGeneration;
    unawaited(_loadProducts(reset: true));
    unawaited(
      readItemNameStates(gateway, widget.userId).then((states) {
        if (!mounted || generation != _catalogGeneration) return;
        setState(() => _itemStates = states);
        _publishOthers();
      }),
    );
    try {
      final denoms = await gateway.denominations(callerUserId: widget.userId);
      final coins = await gateway.coins(callerUserId: widget.userId);
      if (!mounted || generation != _catalogGeneration) return;
      setState(() {
        _nominalFailed = !denoms.available || !coins.available;
        _shopItemsLoaded = !_nominalFailed;
        _rememberDenoms(denoms, reset: true);
        _rememberCoins(coins, reset: true);
      });
    } catch (_) {
      if (!mounted || generation != _catalogGeneration) return;
      setState(() => _nominalFailed = true);
    }
  }

  Future<void> _loadProducts({required bool reset}) async {
    final gateway = widget.catalog;
    if (gateway == null ||
        (_productsLoading && !reset) ||
        widget.canRead?.call() == false) {
      return;
    }
    final generation = ++_productGeneration;
    setState(() => _productsLoading = true);
    _publishOthers();
    try {
      final page = await gateway.products(
        callerUserId: widget.userId,
        cursor: reset ? null : _productCursor,
      );
      if (!mounted ||
          generation != _productGeneration ||
          widget.canRead?.call() == false) {
        return;
      }
      setState(() {
        _productsFailed = !page.available;
        if (page.available) {
          _products = reset
              ? List.of(page.items!)
              : [..._products, ...page.items!];
          _productCursor = page.nextCursor;
        }
      });
    } catch (_) {
      if (mounted && generation == _productGeneration) {
        setState(() => _productsFailed = true);
      }
    } finally {
      if (mounted && generation == _productGeneration) {
        setState(() => _productsLoading = false);
        _publishOthers();
      }
    }
  }

  void _rememberDenoms(
    ReadPage<CatalogDenomination> page, {
    required bool reset,
  }) {
    if (!page.available) {
      _nominalFailed = true;
      return;
    }
    _denoms = reset
        ? List<CatalogDenomination>.of(page.items!)
        : [..._denoms, ...page.items!];
  }

  void _rememberCoins(ReadPage<CatalogCoin> page, {required bool reset}) {
    if (!page.available) {
      _nominalFailed = true;
      return;
    }
    _coins = reset
        ? List<CatalogCoin>.of(page.items!)
        : [..._coins, ...page.items!];
  }

  /// Reads every page of his bars or coins and keeps them for the form.
  /// Throws when a page cannot be read, so the picker shows its retry.
  Future<List<NominalWeightSuggestion>> _readShopNominals(
    String category,
  ) async {
    final gateway = widget.catalog!;
    if (category == 'bullion') {
      final items = <CatalogDenomination>[];
      String? cursor;
      do {
        final page = await gateway.denominations(
          callerUserId: widget.userId,
          cursor: cursor,
        );
        if (!page.available) throw const InventoryReadException();
        items.addAll(page.items!);
        cursor = page.nextCursor;
      } while (cursor != null);
      if (mounted) {
        setState(() {
          _denoms = items;
          _nominalFailed = false;
          _shopItemsLoaded = true;
        });
      }
    } else {
      final items = <CatalogCoin>[];
      String? cursor;
      do {
        final page = await gateway.coins(
          callerUserId: widget.userId,
          cursor: cursor,
        );
        if (!page.available) throw const InventoryReadException();
        items.addAll(page.items!);
        cursor = page.nextCursor;
      } while (cursor != null);
      if (mounted) {
        setState(() {
          _coins = items;
          _nominalFailed = false;
          _shopItemsLoaded = true;
        });
      }
    }
    return nominalSuggestionsFor(
      category: category,
      catalog: _nominalChoices(category),
      shopItemsOnly: true,
    );
  }

  List<CatalogNominalChoice> _nominalChoices(String category) {
    if (category == 'bullion') {
      return [
        for (final item in _denoms)
          CatalogNominalChoice(
            label: item.label,
            grams: _gramsFromMilligrams(item.nominalMilligrams),
            active: item.active,
          ),
      ];
    }
    if (category == 'coin') {
      return [
        for (final item in _coins)
          CatalogNominalChoice(
            label: item.label,
            grams: item.nominalMilligrams == null
                ? null
                : _gramsFromMilligrams(item.nominalMilligrams!),
            active: item.active,
          ),
      ];
    }
    return const [];
  }

  String? _gramsFromMilligrams(BigInt milligrams) {
    final parsed = Milligrams.parseWire(milligrams.toString());
    return parsed is Accepted<Milligrams> ? parsed.value.exactGramsText : null;
  }

  List<Widget> _paymentFields(ThemeData theme) => [
    Text(
      widget.kind == FinancialKind.customerReturn ? 'طريقة رد المبلغ' : 'الدفع',
      style: theme.textTheme.titleLarge,
    ),
    const SizedBox(height: 12),
    for (var index = 0; index < _tenders.length; index++) ...[
      _tenderCard(index),
      const SizedBox(height: 12),
    ],
    if (_tenders.length < 4)
      OutlinedButton.icon(
        key: const Key('trade-add-tender'),
        onPressed: () {
          final used = _tenders.map((row) => row.method).toSet();
          setState(
            () => _tenders.add(
              _TenderEntry(
                CashMethod.canonicalOrder.firstWhere(
                  (method) => !used.contains(method),
                ),
              ),
            ),
          );
        },
        icon: const Icon(Icons.add),
        label: const Text('إضافة طريقة دفع'),
      ),
    const SizedBox(height: 12),
    Text(
      widget.kind == FinancialKind.customerReturn
          ? 'إجمالي المبلغ المرتجع: ${displayPounds(_totalPounds() ?? '—')}'
          : widget.kind == FinancialKind.purchase
          ? 'الإجمالي المدفوع: ${displayPounds(_totalPounds() ?? '—')}'
          : 'الإجمالي: ${displayPounds(_totalPounds() ?? '—')}',
      key: const Key('trade-paid-total'),
      style: theme.textTheme.titleLarge,
    ),
  ];

  // أصناف أخرى keeps Egypt built-ins, fetched shop products, and إضافة صنف.
  List<Widget> _nominalWidgets(_ItemEntry row, int index) {
    if (row.category != 'coin' && row.category != 'bullion') return const [];
    final suggestions = nominalSuggestionsFor(
      category: row.category,
      catalog: _nominalChoices(row.category),
      shopItemsOnly: _shopItemsLoaded,
    );
    return [
      const SizedBox(height: 8),
      Text(
        'الوزن = العدد × وزن الصنف.',
        key: Key('trade-nominal-note-$index'),
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        key: Key('trade-nominals-$index'),
        onPressed: suggestions.isEmpty && widget.catalog == null
            ? null
            : () => _chooseCategory(
                row.category == 'coin' ? 'جنيهات' : 'سبائك',
                row.category,
                target: row,
              ),
        icon: const Icon(Icons.checklist_outlined),
        label: const Text('اختيار الأنواع والأعداد'),
      ),
    ];
  }

  Future<void> _openInvoice() async {
    final operationId = _operationId;
    if (!_canSendInvoice ||
        operationId == null ||
        _invoiceBusy ||
        widget.gateway is! InvoiceDispatchGateway) {
      return;
    }
    setState(() => _invoiceBusy = true);
    try {
      final operation = await widget.gateway.operation(
        callerUserId: widget.userId,
        operationId: operationId,
      );
      if (!mounted) return;
      if (!validConfirmedInvoiceFacts(
        operation,
        operationId: operationId,
        shopId: widget.shopId,
      )) {
        throw const FormatException('invoice');
      }
      await showInvoicePdfShareDialog(
        context: context,
        gateway: widget.gateway,
        userId: widget.userId,
        shopId: widget.shopId,
        operationId: operationId,
        canRead: () => mounted && widget.canRead?.call() != false,
        canWrite: () => mounted && widget.canWrite?.call() != false,
        invalidations: widget.syncTicks,
      );
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'تعذر تحميل الفاتورة المؤكدة.');
      }
    } finally {
      if (mounted) setState(() => _invoiceBusy = false);
    }
  }

  Widget _itemCard(int index, ThemeData theme) {
    final row = _items[index];
    final categories = widget.kind == FinancialKind.scrapSale
        ? <StockCategory>[]
        : [
            for (final category in openingCategoryChoices)
              if (!_purchaseToScrap ||
                  category != StockCategory.workedJewelry ||
                  row.category == 'worked_jewelry')
                category,
          ];
    final categoryCode = row.category;
    final karats = orderedKarats(
      categoryCode == 'scrap'
          ? ScrapKarats.allowed.where(
              (karat) =>
                  !_hiddenScrapKarats.contains(karat) || karat == row.karat,
            )
          : StockCategory.byCode(categoryCode)!.karats,
    );
    final active = _items.length > 1 && identical(row, _active);
    return Listener(
      // U7: touching a line makes it the one the category grid edits.
      onPointerDown: (_) {
        if (!identical(_activeEntry, row)) setState(() => _activeEntry = row);
      },
      child: Card(
        key: row.anchor,
        shape: active
            ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTokens.cardRadius),
                side: BorderSide(color: theme.colorScheme.primary, width: 1.5),
              )
            : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'الصنف ${index + 1}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (_items.length > 1)
                    IconButton(
                      tooltip: 'حذف الصنف ${index + 1}',
                      onPressed: () => setState(() {
                        _items.removeAt(index).dispose();
                        _syncTenderFromLinePrices();
                      }),
                      icon: const Icon(Icons.delete_outline),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (widget.kind == FinancialKind.scrapSale)
                Text('الفئة: كسر', style: theme.textTheme.titleSmall)
              else if (row.customName)
                DropdownButtonFormField<String>(
                  key: Key('trade-category-$index'),
                  initialValue: row.category,
                  isExpanded: true,
                  decoration: ledgerFieldDecoration(context, label: 'الفئة'),
                  items: [
                    for (final category in categories)
                      DropdownMenuItem(
                        value: category.code,
                        child: Text(stockCategoryLabel(category)),
                      ),
                    if (widget.kind == FinancialKind.purchase)
                      const DropdownMenuItem(
                        value: 'scrap',
                        child: Text('كسر'),
                      ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() {
                      row.category = value;
                      row.countFromPicker = false;
                      final allowed = value == 'scrap'
                          ? ScrapKarats.allowed
                          : StockCategory.byCode(value)!.karats;
                      if (!allowed.contains(row.karat)) {
                        row.karat = orderedKarats(allowed).first;
                      }
                    });
                  },
                ),
              // Only under a category line; without one the item name follows
              // the heading directly instead of after an empty band.
              if (widget.kind == FinancialKind.scrapSale || row.customName)
                const SizedBox(height: 12),
              if (row.name.text.isEmpty)
                Text(
                  'لم يُختر الصنف بعد. اختره من الأصناف أعلاه.',
                  key: Key('trade-item-unnamed-$index'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              else
                Text(row.name.text, style: theme.textTheme.titleMedium),
              const SizedBox(height: 12),
              if (categoryCode != 'scrap')
                LedgerFieldPair(
                  breakpoint:
                      _fastEntry &&
                          MediaQuery.textScalerOf(context).scale(1) <= 1.3
                      ? 240
                      : 440,
                  first: TextField(
                    key: Key('trade-count-$index'),
                    controller: row.count,
                    readOnly: row.countFromPicker,
                    onTap: row.countFromPicker
                        ? () => _chooseCategory(
                            row.category == 'coin' ? 'جنيهات' : 'سبائك',
                            row.category,
                            target: row,
                          )
                        : null,
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.right,
                    keyboardType: TextInputType.number,
                    inputFormatters: const [CountInputFormatter()],
                    textInputAction: TextInputAction.next,
                    onSubmitted: (_) => FocusScope.of(context).nextFocus(),
                    decoration: ledgerFieldDecoration(context, label: 'العدد')
                        .copyWith(
                          suffixIcon: row.countFromPicker
                              ? const Icon(Icons.lock_outline, size: 18)
                              : null,
                        ),
                  ),
                  // A bullion or coin item has a known weight: the count
                  // times the item's weight, never typed (owner answer B5 of
                  // 2026-11-25: «مش هتزيد أو هتقل عن كدا»).
                  second: TextField(
                    key: Key('trade-grams-$index'),
                    controller: row.grams,
                    readOnly: row.countFromPicker,
                    onTap: row.countFromPicker
                        ? () => _chooseCategory(
                            row.category == 'coin' ? 'جنيهات' : 'سبائك',
                            row.category,
                            target: row,
                          )
                        : null,
                    inputFormatters: const [GramInputFormatter()],
                    focusNode: index == 0 ? _gramsFocus : null,
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.right,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.next,
                    onSubmitted: (_) => FocusScope.of(context).nextFocus(),
                    decoration:
                        ledgerFieldDecoration(
                          context,
                          label: 'الوزن بالجرام',
                        ).copyWith(
                          suffixIcon: row.countFromPicker
                              ? const Icon(Icons.lock_outline, size: 18)
                              : null,
                        ),
                  ),
                )
              else
                TextField(
                  key: Key('trade-grams-$index'),
                  controller: row.grams,
                  inputFormatters: const [GramInputFormatter()],
                  focusNode: index == 0 ? _gramsFocus : null,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.right,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textInputAction: TextInputAction.next,
                  onSubmitted: (_) => FocusScope.of(context).nextFocus(),
                  decoration: ledgerFieldDecoration(
                    context,
                    label: 'الوزن بالجرام',
                  ),
                ),
              if (_fastEntry && _linePricing) ...[
                const SizedBox(height: 12),
                ledgerMoneyField(
                  key: Key('trade-line-price-$index'),
                  context: context,
                  controller: row.price,
                  label: 'سعر الصنف',
                  onChanged: (_) => setState(_syncTenderFromLinePrices),
                ),
              ],
              ..._nominalWidgets(row, index),
              const SizedBox(height: 12),
              if (_fastEntry)
                DropdownButtonFormField<int>(
                  key: Key('trade-karat-$index-${row.category}-${row.karat}'),
                  initialValue: row.karat,
                  isExpanded: true,
                  decoration: ledgerFieldDecoration(context, label: 'العيار'),
                  items: [
                    for (final karat in karats)
                      DropdownMenuItem(value: karat, child: Text('$karat')),
                  ],
                  onChanged: row.karatForced
                      ? null
                      : (value) =>
                            setState(() => row.karat = value ?? row.karat),
                )
              else
                LedgerFieldPair(
                  first: DropdownButtonFormField<int>(
                    key: Key('trade-karat-$index-${row.category}-${row.karat}'),
                    initialValue: row.karat,
                    isExpanded: true,
                    decoration: ledgerFieldDecoration(context, label: 'العيار'),
                    items: [
                      for (final karat in karats)
                        DropdownMenuItem(value: karat, child: Text('$karat')),
                    ],
                    onChanged: row.karatForced
                        ? null
                        : (value) {
                            setState(() => row.karat = value ?? row.karat);
                            row.priceFocus.requestFocus();
                          },
                  ),
                  second: TextField(
                    key: Key('trade-line-price-$index'),
                    controller: row.price,
                    inputFormatters: const [CashInputFormatter()],
                    focusNode: row.priceFocus,
                    onChanged: (_) => setState(_syncTenderFromLinePrices),
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.right,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.next,
                    onSubmitted: (_) => FocusScope.of(context).nextFocus(),
                    decoration: ledgerFieldDecoration(
                      context,
                      label: _priceDetails
                          ? 'السعر الأساسي للصنف (اختياري)'
                          : 'سعر الصنف (اختياري)',
                      helper: _priceDetails
                          ? 'مجموع أسعار الأصناف يساوي السعر الأساسي'
                          : 'اتركه فارغاً لسعر الفاتورة الكلي',
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tenderCard(int index) {
    final row = _tenders[index];
    return Card(
      child: Padding(
        // The top inset leaves room for the floating «وسيلة الدفع» label, which
        // touched the card border at 8 px. The text side starts at 16 px.
        padding: EdgeInsetsDirectional.fromSTEB(
          16,
          20,
          _tenders.length > 1 ? 4 : 16,
          16,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: LedgerFieldPair(
                first: DropdownButtonFormField<CashMethod>(
                  key: Key('trade-tender-method-$index'),
                  initialValue: row.method,
                  isExpanded: true,
                  decoration: ledgerFieldDecoration(
                    context,
                    label: 'وسيلة الدفع',
                  ),
                  items: [
                    for (final method in PaymentMethodCatalog.entryChoices())
                      DropdownMenuItem(
                        value: method,
                        child: Text(cashMethodLabel(method)),
                      ),
                  ],
                  onChanged: (value) =>
                      setState(() => row.method = value ?? row.method),
                ),
                second: TextField(
                  key: Key('trade-tender-amount-$index'),
                  controller: row.amount,
                  inputFormatters: const [CashInputFormatter()],
                  focusNode: index == 0 ? _tenderFocus : null,
                  onChanged: (_) => setState(() {}),
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.right,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => FocusScope.of(context).unfocus(),
                  decoration: ledgerFieldDecoration(context, label: 'المبلغ'),
                ),
              ),
            ),
            if (_tenders.length > 1)
              IconButton(
                tooltip: 'حذف وسيلة الدفع ${index + 1}',
                onPressed: () =>
                    setState(() => _tenders.removeAt(index).dispose()),
                icon: const Icon(Icons.delete_outline),
              ),
          ],
        ),
      ),
    );
  }

  String get _outcomeTitle => switch (widget.kind) {
    FinancialKind.sale => 'تم حفظ البيع',
    FinancialKind.purchase => 'تم حفظ الشراء',
    FinancialKind.expense => 'تم حفظ المصروف',
    FinancialKind.scrapSale => 'تم حفظ بيع الكسر',
    FinancialKind.customerReturn => 'تم حفظ المرتجع',
  };

  List<Widget> _successWidgets(ThemeData theme) => [
    AppOutcome(
      title: _outcomeTitle,
      titleKey: const Key('trade-success'),
      subtitle: 'تم الحفظ وتحدّثت الأرصدة.',
      figuresKey: const Key('trade-success-weight'),
      figures: [
        OutcomeFigure('الإجمالي', displayPounds(_review!.total.poundsText)),
        for (final item in _review!.items)
          OutcomeFigure(
            '${item['item_name']} · عيار ${item['karat']}',
            displayGoldEffect(BigInt.parse(item['milligrams'] as String)),
          ),
      ],
    ),
    if (_canSendInvoice) ...[
      const SizedBox(height: 16),
      const Text(
        'شارك PDF مع العميل، ثم أكد الإرسال بعد إرساله فعلاً.',
        key: Key('trade-invoice-manual'),
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        key: const Key('trade-send-invoice'),
        onPressed: _invoiceBusy ? null : _openInvoice,
        icon: const WhatsappIcon(),
        label: const Text('إرسال الفاتورة للعميل'),
      ),
    ],
  ];

  List<Widget> _reviewWidgets(ThemeData theme) {
    final draft = _review!;
    final expense = widget.kind == FinancialKind.expense;
    return [
      // U5: an expense is one form, not the five-step sale flow.
      if (!expense) _progress(theme),
      Text('مراجعة العملية', style: theme.textTheme.headlineSmall),
      const SizedBox(height: 12),
      Card(
        key: const Key('trade-review-summary'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'الإجمالي: ${displayPounds(draft.total.poundsText)}',
                style: theme.textTheme.headlineMedium,
              ),
              if (expense && draft.description.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'الوصف: ${isolateText(draft.description.trim())}',
                  key: const Key('trade-review-description'),
                ),
              ],
              if (draft.pricing != null || draft.items.isNotEmpty)
                const Divider(height: 24),
              if (draft.pricing case final pricing?) ...[
                Text(
                  'السعر الأساسي: ${displayPounds(pricing.base.poundsText)}',
                ),
                Text(
                  'المصنعية: ${displayPounds(pricing.workmanship.poundsText)}',
                ),
                Text(
                  'رسوم أخرى${pricing.otherChargesLabel.isEmpty ? '' : ' (${pricing.otherChargesLabel})'}: ${displayPounds(pricing.otherCharges.poundsText)}',
                ),
                Text('الخصم: ${displayPounds(pricing.discount.poundsText)}'),
                Text(
                  'الإجمالي المتفق عليه: ${displayPounds(pricing.total.poundsText)}',
                ),
                const SizedBox(height: 16),
              ],
              if (draft.items.isNotEmpty)
                Text('الأصناف', style: theme.textTheme.titleSmall),
              for (final item in draft.items)
                ListTile(
                  // Level with «الأصناف» / «طريقة الدفع» above it.
                  contentPadding: EdgeInsets.zero,
                  title: Text('${item['item_name']} · عيار ${item['karat']}'),
                  subtitle: Text(
                    [
                      // Jewelry is known by its item name above; only bullion
                      // and coins carry their kind here.
                      item['category'] == 'scrap'
                          ? 'كسر'
                          : item['category'] == 'worked_jewelry'
                          ? '${item['count']} قطعة'
                          : '${stockCategoryLabel(StockCategory.byCode(item['category'] as String)!)} · ${item['count']} قطعة',
                      // U3: per-line price when «سعر لكل صنف» is on.
                      if (item['line_price_piastres'] case final String price)
                        'السعر: ${_poundsText(price)}',
                    ].join(' · '),
                  ),
                  trailing: Text(
                    '${displayGrams(item['milligrams'] as String)} جرام',
                  ),
                ),
              if (draft.tenders.isNotEmpty) ...[
                const Divider(height: 24),
                Text('طريقة الدفع', style: theme.textTheme.titleSmall),
              ],
              for (final tender in draft.tenders)
                ListTile(
                  // Level with «الأصناف» / «طريقة الدفع» above it.
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    cashMethodLabel(
                      CashMethod.canonicalOrder.firstWhere(
                        (method) => method.code == tender['method'],
                      ),
                    ),
                  ),
                  trailing: Text(_poundsText(tender['piastres'] as String)),
                ),
              if (draft.customerName.isNotEmpty)
                Text('العميل: ${isolateText(draft.customerName)}'),
              // U3: the customer phone the invoice and customer file will use.
              if (draft.customerPhone.isNotEmpty)
                Text(
                  'الهاتف: ${isolatePhoneRuns(draft.customerPhone)}',
                  key: const Key('trade-review-phone'),
                ),
              if (draft.note.isNotEmpty) Text('ملاحظة: ${draft.note}'),
            ],
          ),
        ),
      ),
      for (final notice in _lastPieceNotices) _lastPieceBanner(notice),
      const SizedBox(height: 12),
      Card(
        color: theme.colorScheme.primaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.kind == FinancialKind.customerReturn) ...[
                Text(
                  'تنقص النقدية: ${displayPounds(draft.total.poundsText)}',
                  style: theme.textTheme.titleSmall,
                ),
                for (final tender in draft.tenders)
                  Text(
                    '${cashMethodLabel(CashMethod.canonicalOrder.firstWhere((method) => method.code == tender['method']))}: ${_poundsText(tender['piastres'] as String)}',
                  ),
                for (final item in draft.items)
                  Text(
                    'يزيد مخزون ${item['item_name']} عيار ${item['karat']}: '
                    '${displayGoldEffect(BigInt.parse(item['milligrams'] as String))}'
                    ' · ${item['count']} قطعة',
                  ),
              ] else if (widget.kind == FinancialKind.purchase) ...[
                Text(
                  'تنقص النقدية: ${displayPounds(draft.total.poundsText)}',
                  style: theme.textTheme.titleSmall,
                ),
                for (final tender in draft.tenders)
                  Text(
                    '${cashMethodLabel(CashMethod.canonicalOrder.firstWhere((method) => method.code == tender['method']))}: ${_poundsText(tender['piastres'] as String)}',
                  ),
              ] else ...[
                Text(
                  widget.kind == FinancialKind.sale ||
                          widget.kind == FinancialKind.scrapSale
                      ? 'يزيد النقد'
                      : 'ينقص النقد الآن',
                  style: theme.textTheme.titleSmall,
                ),
                Text(
                  displayPounds(draft.cashPaid.poundsText),
                  textDirection: TextDirection.ltr,
                  style: theme.textTheme.headlineSmall,
                ),
              ],
              if (widget.kind != FinancialKind.customerReturn) ...[
                const SizedBox(height: 8),
                Column(
                  key: const Key('trade-review-net'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.kind == FinancialKind.purchase)
                      const Text('تنتقل الملكية إلى المتجر للأصناف المذكورة.'),
                    if (draft.items.isEmpty) const Text('لا يتغير الذهب'),
                    for (final item in draft.items)
                      Text(
                        widget.kind == FinancialKind.purchase
                            ? _purchaseEffectLine(item)
                            : 'ينقص '
                                  '${item['category'] == 'scrap' ? 'كسر' : 'مخزون ${item['item_name']}'} '
                                  'عيار ${item['karat']}: '
                                  '${displayGoldEffect(BigInt.parse(item['milligrams'] as String))}'
                                  '${item['category'] == 'scrap' ? '' : ' · ${item['count']} قطعة'}',
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      if (widget.exchangeReturnReview != null)
        ExchangeEffectReview(
          returnSide: widget.exchangeReturnReview!,
          replacement: draft,
        ),
      const SizedBox(height: 16),
      const SizedBox(height: 8),
      TextButton.icon(
        key: const Key('trade-edit'),
        onPressed: _busy || _key != null
            ? null
            : () => setState(() => _review = null),
        icon: const Icon(Icons.edit_outlined),
        label: const Text('رجوع للتعديل'),
      ),
    ];
  }
}

/// Sale and purchase entry. The sheet stays at most 84% of the space above
/// the keyboard, and barrier or drag dismissal cannot skip a pending result.
Future<bool?> showFinancialTradeSheet({
  required BuildContext context,
  required FinancialKind kind,
  required FinancialGateway gateway,
  required OpeningGateway statusGateway,
  required String userId,
  required String shopId,
  InventoryGateway? catalog,
  WidgetBuilder? inventoryPage,
  bool Function()? canRead,
  bool Function()? canWrite,
  Listenable? syncTicks,
  PhoneCountry? defaultPhoneCountry,
  bool canSendInvoice = true,
}) {
  final phoneCountry =
      defaultPhoneCountry ?? ShopPhoneCountryCache.forShop(shopId);
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    useSafeArea: true,
    showDragHandle: false,
    constraints: const BoxConstraints(maxWidth: AppTokens.contentMaxWidth),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    clipBehavior: Clip.antiAlias,
    builder: (sheetContext) {
      final inset = MediaQuery.viewInsetsOf(sheetContext).bottom;
      return Padding(
        padding: EdgeInsets.only(bottom: inset),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final available = constraints.maxHeight.isFinite
                ? constraints.maxHeight
                : MediaQuery.sizeOf(context).height - inset;
            return Align(
              alignment: Alignment.bottomCenter,
              heightFactor: 1,
              child: RepaintBoundary(
                key: const Key('trade-sheet-body'),
                child: SizedBox(
                  width: constraints.maxWidth,
                  height: available * 0.84,
                  child: MediaQuery.removeViewInsets(
                    context: context,
                    removeBottom: true,
                    child: FinancialTradeScreen(
                      sheet: true,
                      kind: kind,
                      gateway: gateway,
                      statusGateway: statusGateway,
                      userId: userId,
                      shopId: shopId,
                      catalog: catalog,
                      inventoryPage: inventoryPage,
                      canRead: canRead,
                      canWrite: canWrite,
                      syncTicks: syncTicks,
                      defaultPhoneCountry: phoneCountry,
                      canSendInvoice: canSendInvoice,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      );
    },
  );
}

String _issueCopy(FinancialIssue issue) => switch (issue) {
  FinancialIssue.invalidTotal => 'أدخل مبلغاً صحيحاً أكبر من صفر.',
  FinancialIssue.invalidTender =>
    'راجع وسائل الدفع ومبالغها؛ لا تكرر الوسيلة نفسها.',
  FinancialIssue.tenderMismatch => 'مجموع وسائل الدفع لا يساوي المبلغ المطلوب.',
  FinancialIssue.invalidItem => 'راجع الصنف والعيار والعدد والوزن والسعر.',
  FinancialIssue.linePriceMismatch => 'أسعار الأصناف لا تساوي الإجمالي.',
  FinancialIssue.missingDescription => 'أدخل وصفاً للمصروف.',
  FinancialIssue.invalidCustomer => 'راجع بيانات العميل والملاحظة.',
  FinancialIssue.pricingMismatch =>
    'راجع السعر الأساسي والمصنعية والرسوم والخصم وإجمالي الدفع.',
};

String _serverCopy(String code) => switch (code) {
  'negative_owned_balance' || 'insufficient_stock' =>
    'الرصيد أو المخزون غير كافٍ. حدّث الدفتر وراجع العملية.',
  'stock_pair_mismatch' =>
    'العدد والوزن المتبقيان غير متوافقين. راجع أصناف البيع.',
  'day_closed' => 'أُغلق يوم العمل. افتح يوماً جديداً قبل تسجيل عملية.',
  'shop_not_active' || 'forbidden' => 'لا يُسمح بتسجيل العملية لهذا المتجر.',
  'tender_mismatch' => 'المبلغ المدفوع أكبر من السعر أو لا يساوي المطلوب.',
  'purchase_must_be_paid' =>
    'يجب دفع سعر الشراء كاملًا. تأكد أن مجموع طرق الدفع يساوي الإجمالي.',
  'purchase_jewelry_is_scrap' =>
    'الأصناف المشتراة تُسجَّل كسرًا. حدّث التطبيق وأعد المحاولة.',
  'line_price_mismatch' => 'أسعار الأصناف لا تساوي الإجمالي.',
  _ => 'تعذر تأكيد العملية. راجع البيانات والاتصال ثم حاول مرة أخرى.',
};

String _poundsText(String wire) => displayPounds(
  (Piastres.parseWire(wire) as Accepted<Piastres>).value.poundsText,
);

class _PurchaseStockSheet extends StatefulWidget {
  const _PurchaseStockSheet({
    required this.title,
    required this.labels,
    required this.scrapKarat,
  });

  final String title;
  final List<String> labels;
  final int scrapKarat;

  @override
  State<_PurchaseStockSheet> createState() => _PurchaseStockSheetState();
}

class _PurchaseStockSheetState extends State<_PurchaseStockSheet> {
  late final List<bool> _kept = List<bool>.filled(widget.labels.length, true);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.spaceMd),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.title,
                key: const Key('purchase-stock-question'),
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppTokens.spaceSm),
              Text(
                'ما لا تضع عليه علامة يُحسب كسر عيار ${widget.scrapKarat}.',
                key: const Key('purchase-stock-scrap-note'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppTokens.spaceSm),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final (index, label) in widget.labels.indexed)
                      CheckboxListTile(
                        key: Key('purchase-stock-line-$index'),
                        value: _kept[index],
                        title: Text(label),
                        subtitle: _kept[index]
                            ? null
                            : Text('كسر عيار ${widget.scrapKarat}'),
                        controlAffinity: ListTileControlAffinity.leading,
                        onChanged: (value) =>
                            setState(() => _kept[index] = value ?? false),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppTokens.spaceMd),
              FilledButton(
                key: const Key('purchase-stock-confirm'),
                onPressed: () => Navigator.pop(context, List.of(_kept)),
                child: const Text('تأكيد'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
