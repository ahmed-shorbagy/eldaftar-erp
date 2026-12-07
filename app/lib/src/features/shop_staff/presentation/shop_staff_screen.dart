import '../../../theme/app_confirm.dart';
import 'package:flutter/material.dart';

import '../../../theme/count_input.dart';

import '../../daily_ledger/application/idempotency_key.dart';
import '../../daily_ledger/presentation/ledger_form_fields.dart';
import '../../shop_accounts/domain/shop_account.dart';
import '../application/shop_staff_gateway.dart';

class ShopStaffScreen extends StatefulWidget {
  const ShopStaffScreen({
    super.key,
    required this.gateway,
    required this.userId,
    required this.shopId,
    required this.canWrite,
    this.viewer,
  });

  final ShopStaffGateway gateway;
  final String userId;
  final String shopId;
  final bool Function() canWrite;

  /// Who manages the staff: the owner, or a partner holding
  /// «الموظفون والصلاحيات» (ADR 0056 decision 5). Null is the owner.
  final ShopAccount? viewer;

  @override
  State<ShopStaffScreen> createState() => _ShopStaffScreenState();
}

class _ShopStaffScreenState extends State<ShopStaffScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  String _role = 'employee';
  final _selected = <ShopPermission>{ShopPermission.sale};
  ShopStaffDirectory? _directory;
  bool _loading = true;
  bool _busy = false;
  String? _message;
  bool _error = false;

  static const _labels = {
    ShopPermission.sale: 'البيع',
    ShopPermission.purchase: 'الشراء',
    ShopPermission.inventory: 'الجرد',
    ShopPermission.expense: 'المصروفات',
    ShopPermission.reports: 'التقارير',
    ShopPermission.invoiceSend: 'إرسال الفواتير',
    // A partner's pages, named as the menu names them (ADR 0055).
    ShopPermission.traders: 'الحسابات',
    ShopPermission.customers: 'بيانات العملاء',
    ShopPermission.debts: 'النوتة',
    ShopPermission.repairs: 'المرمات',
    ShopPermission.dailyNotes: 'الملاحظات',
    ShopPermission.auditTrail: 'سجل العمليات',
    // ADR 0056: his words «التعديل أو المسح للعمليات» (C5), and the owner's
    // pages as the app names them.
    ShopPermission.tradeChange: 'تعديل أو مسح العمليات',
    ShopPermission.dayClose: 'تقفيل اليومية وفريق عد التقفيل',
    ShopPermission.staff: 'الموظفون والصلاحيات',
    ShopPermission.shopProfile: 'بيانات المتجر',
    ShopPermission.shopLogo: 'لوجو المحل',
    ShopPermission.paymentMethods: 'وسائل الدفع',
    ShopPermission.invoiceAppearance: 'مظهر الفاتورة',
    ShopPermission.invoiceMessage: 'رسالة الفاتورة',
    ShopPermission.subscription: 'تجديد الاشتراك',
    ShopPermission.broadcasts: 'الرسائل',
    ShopPermission.support: 'تواصل مع الدعم',
  };

  /// The grants listed with the six: «تعديل أو مسح العمليات» follows them.
  static const _grantGroup = {
    ...kLedgerShopPermissions,
    ShopPermission.tradeChange,
  };

  /// The pages: the six of ADR 0055, then the owner's own (ADR 0056).
  static const _pageGroup = {...kShopPagePermissions, ...kOwnerPagePermissions};

  bool get _viewerIsOwner => widget.viewer == null || widget.viewer!.isOwner;

  /// What the viewer may give or take: the owner everything; a partner what he
  /// holds himself, never «الموظفون والصلاحيات» (guards 3 and 4). The server
  /// checks the same.
  bool _mayChange(ShopPermission permission) =>
      _viewerIsOwner ||
      (permission != ShopPermission.staff &&
          widget.viewer!.hasPermission(permission));

  /// A partner never changes himself (guard 2).
  bool _isSelf(ShopStaffMember member) => member.userId == widget.userId;

  /// A partner revokes a member only when he could take every grant that
  /// member holds.
  bool _mayRevoke(ShopStaffMember member) =>
      !_isSelf(member) &&
      member.grants
          .intersection(grantablePermissions(member.role))
          .every(_mayChange);

  /// The grant tiles for [role]: the six grants, then «الصفحات» for a partner.
  List<Widget> _grantTiles({
    required String role,
    required Set<ShopPermission> selected,
    required bool enabled,
    required void Function(ShopPermission, bool) onChanged,
  }) {
    final allowed = grantablePermissions(role);
    Widget tile(ShopPermission permission) => CheckboxListTile(
      key: Key('shop-staff-grant-${shopPermissionToApi(permission)}'),
      value: selected.contains(permission),
      title: Text(_labels[permission]!),
      onChanged: enabled && _mayChange(permission)
          ? (value) => onChanged(permission, value == true)
          : null,
    );
    final pages = [
      for (final permission in ShopPermission.values)
        if (_pageGroup.contains(permission) && allowed.contains(permission))
          tile(permission),
    ];
    return [
      if (!_viewerIsOwner)
        Padding(
          key: const Key('shop-staff-partner-note'),
          padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 16, 4),
          child: Text(
            'الصلاحيات التي ليست عندك، و«الموظفون والصلاحيات»، يغيّرها صاحب المحل فقط.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      for (final permission in ShopPermission.values)
        if (_grantGroup.contains(permission) && allowed.contains(permission))
          tile(permission),
      if (pages.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 4),
          child: Text('الصفحات', style: Theme.of(context).textTheme.titleSmall),
        ),
        ...pages,
      ],
    ];
  }

  String _memberSummary(ShopStaffMember member) {
    final allowed = grantablePermissions(member.role);
    String labels(Set<ShopPermission> group) => [
      for (final permission in ShopPermission.values)
        if (group.contains(permission) &&
            allowed.contains(permission) &&
            member.grants.contains(permission))
          _labels[permission]!,
    ].join('، ');
    final grants = labels(_grantGroup);
    final pages = labels(_pageGroup);
    return pages.isEmpty ? grants : '$grants\nالصفحات: $pages';
  }

  @override
  void initState() {
    super.initState();
    _selected.removeWhere((permission) => !_mayChange(permission));
    _refresh();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    // The last command's message stays while the list reloads; a failed
    // reload replaces it below.
    setState(() => _loading = true);
    try {
      final directory = await widget.gateway.listStaff(
        userId: widget.userId,
        shopId: widget.shopId,
      );
      if (!mounted) return;
      setState(() {
        _directory = directory;
        _loading = false;
      });
    } on ShopStaffException {
      if (!mounted) return;
      setState(() {
        _directory = null;
        _loading = false;
        _error = true;
        _message = 'تعذر تحميل الموظفين. حاول مجددًا.';
      });
    }
  }

  Future<void> _create() async {
    if (_busy || !widget.canWrite()) return;
    final name = _name.text.trim();
    final phone = _phone.text.trim().replaceFirst(RegExp(r'^\+'), '');
    final password = _password.text;
    if (name.isEmpty ||
        phone.isEmpty ||
        password.length < 8 ||
        _selected.intersection(kLedgerShopPermissions).isEmpty) {
      setState(() {
        _error = true;
        _message =
            'أدخل الاسم والهاتف وكلمة مرور لا تقل عن 8 أحرف وصلاحية واحدة.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    final role = _role;
    final selected = Set.of(_selected);
    try {
      final memberUserId = await widget.gateway.createStaff(
        userId: widget.userId,
        key: newIdempotencyKey(),
        name: name,
        phone: phone,
        password: password,
        role: role,
        grants: selected.intersection(kLedgerShopPermissions),
      );
      if (!mounted) return;
      _name.clear();
      _phone.clear();
      _password.clear();
      final pages = selected.intersection(kExtraShopPermissions);
      var pagesSaved = true;
      if (pages.isNotEmpty) {
        try {
          await widget.gateway.setPages(
            userId: widget.userId,
            key: newIdempotencyKey(),
            memberUserId: memberUserId,
            pages: pages,
          );
        } on ShopStaffException {
          pagesSaved = false;
        }
        if (!mounted) return;
      }
      setState(() {
        _busy = false;
        _error = !pagesSaved;
        _message = pagesSaved
            ? (role == 'partner'
                  ? 'تم إنشاء حساب الشريك.'
                  : 'تم إنشاء حساب الموظف.')
            : 'تم إنشاء الحساب، وتعذر حفظ الصفحات. افتح الصلاحيات واحفظها مرة أخرى.';
      });
      await _refresh();
    } on ShopStaffException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = true;
        _message = switch (error.failure) {
          ShopStaffFailure.identifierTaken => 'رقم الهاتف مستخدم مسبقًا.',
          ShopStaffFailure.staffLimit => 'وصلت إلى حد عدد الموظفين.',
          ShopStaffFailure.unauthorized =>
            'انتهى تسجيل الدخول. سجّل الدخول مجددًا.',
          ShopStaffFailure.notHeld => _notHeldMessage,
          _ => 'تعذر إنشاء الموظف. حاول مجددًا.',
        };
      });
    }
  }

  static const _notHeldMessage =
      'لا يمكنك إعطاء أو سحب صلاحية ليست عندك، ولا «الموظفون والصلاحيات».';

  Future<void> _revoke(ShopStaffMember member) async {
    if (_busy || !widget.canWrite() || !_mayRevoke(member)) return;
    final ok = await showAppConfirm(
      context,
      title: 'إيقاف الموظف؟',
      message:
          'سيفقد ${member.displayName} الوصول إلى المتجر فورًا. تبقى عملياته السابقة محفوظة.',
      confirmLabel: 'إيقاف',
      destructive: true,
    );
    if (!ok) return;
    setState(() => _busy = true);
    try {
      await widget.gateway.revokeStaff(
        userId: widget.userId,
        key: newIdempotencyKey(),
        memberUserId: member.userId,
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = false;
        _message = 'تم إيقاف الموظف.';
      });
      await _refresh();
    } on ShopStaffException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = true;
        _message = error.failure == ShopStaffFailure.notHeld
            ? _notHeldMessage
            : 'تعذر إيقاف الموظف.';
      });
    }
  }

  Future<void> _editGrants(ShopStaffMember member) async {
    if (_isSelf(member)) return;
    final draft = member.grants.intersection(grantablePermissions(member.role));
    final saved = await showDialog<Set<ShopPermission>>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text('صلاحيات ${member.displayName}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: _grantTiles(
                role: member.role,
                selected: draft,
                enabled: true,
                onChanged: (permission, value) => setLocal(() {
                  if (value) {
                    draft.add(permission);
                  } else {
                    draft.remove(permission);
                  }
                }),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              key: const Key('shop-staff-grants-save'),
              onPressed: draft.intersection(kLedgerShopPermissions).isEmpty
                  ? null
                  : () => Navigator.pop(dialog, Set.of(draft)),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (saved == null || !widget.canWrite()) return;
    setState(() => _busy = true);
    try {
      await widget.gateway.setGrants(
        userId: widget.userId,
        key: newIdempotencyKey(),
        memberUserId: member.userId,
        grants: saved.intersection(kLedgerShopPermissions),
      );
      final extras = saved.intersection(kExtraShopPermissions);
      if (member.role == 'partner' ||
          !_sameSet(
            extras,
            member.grants.intersection(kExtraShopPermissions),
          )) {
        await widget.gateway.setPages(
          userId: widget.userId,
          key: newIdempotencyKey(),
          memberUserId: member.userId,
          pages: extras,
        );
      }
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = false;
        _message = 'تم تحديث الصلاحيات.';
      });
      await _refresh();
    } on ShopStaffException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = true;
        _message = error.failure == ShopStaffFailure.notHeld
            ? _notHeldMessage
            : 'تعذر تحديث الصلاحيات.';
      });
    }
  }

  static bool _sameSet(Set<ShopPermission> a, Set<ShopPermission> b) =>
      a.length == b.length && a.containsAll(b);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('الموظفون والصلاحيات')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            // Only the first load replaces the page. A reload after a save
            // keeps it, with its scroll and the message under «إنشاء الحساب»;
            // the page jumped to its top on 2026-11-28 and hid the message.
            child: _loading && _directory == null
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Text(
                        'إضافة موظف أو شريك',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _name,
                        enabled: !_busy && widget.canWrite(),
                        decoration: ledgerFieldDecoration(
                          context,
                          label: 'الاسم',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _phone,
                        enabled: !_busy && widget.canWrite(),
                        keyboardType: TextInputType.phone,
                        inputFormatters: const [EnglishDigitsInputFormatter()],
                        textDirection: TextDirection.ltr,
                        decoration: ledgerFieldDecoration(
                          context,
                          label: 'رقم الهاتف',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _password,
                        enabled: !_busy && widget.canWrite(),
                        obscureText: true,
                        decoration: ledgerFieldDecoration(
                          context,
                          label: 'كلمة المرور الابتدائية',
                        ),
                      ),
                      const SizedBox(height: 8),
                      SegmentedButton<String>(
                        key: const Key('shop-staff-role'),
                        segments: const [
                          ButtonSegment(value: 'employee', label: Text('موظف')),
                          ButtonSegment(value: 'partner', label: Text('شريك')),
                        ],
                        selected: {_role},
                        onSelectionChanged: _busy || !widget.canWrite()
                            ? null
                            : (value) => setState(() {
                                _role = value.first;
                                _selected.retainAll(
                                  grantablePermissions(_role),
                                );
                              }),
                      ),
                      const SizedBox(height: 8),
                      ..._grantTiles(
                        role: _role,
                        selected: _selected,
                        enabled: !_busy && widget.canWrite(),
                        onChanged: (permission, value) => setState(() {
                          if (value) {
                            _selected.add(permission);
                          } else {
                            _selected.remove(permission);
                          }
                        }),
                      ),
                      FilledButton(
                        key: const Key('shop-staff-create'),
                        onPressed: _busy || !widget.canWrite() ? null : _create,
                        child: Text(_busy ? 'جارٍ الحفظ…' : 'إنشاء الحساب'),
                      ),
                      if (_message != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _message!,
                          style: TextStyle(
                            color: _error ? scheme.error : scheme.primary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      Text(
                        'الحسابات الحالية',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      if (_directory == null || _directory!.members.isEmpty)
                        const Text('لا يوجد موظفون بعد.')
                      else
                        for (final member in _directory!.members)
                          Card(
                            child: ListTile(
                              title: Text(
                                _isSelf(member)
                                    ? '${member.displayName} (أنت)'
                                    : member.displayName,
                              ),
                              subtitle: Text(
                                '${member.role == 'partner' ? 'شريك' : 'موظف'}'
                                '${member.phone == null ? '' : ' · ${member.phone}'}'
                                '\n${_memberSummary(member)}',
                              ),
                              isThreeLine: true,
                              trailing: Wrap(
                                spacing: 4,
                                children: [
                                  IconButton(
                                    tooltip: 'الصلاحيات',
                                    onPressed:
                                        _busy ||
                                            !widget.canWrite() ||
                                            _isSelf(member)
                                        ? null
                                        : () => _editGrants(member),
                                    icon: const Icon(Icons.tune),
                                  ),
                                  IconButton(
                                    tooltip: 'إيقاف',
                                    onPressed:
                                        _busy ||
                                            !widget.canWrite() ||
                                            !_mayRevoke(member)
                                        ? null
                                        : () => _revoke(member),
                                    icon: const Icon(Icons.person_off_outlined),
                                  ),
                                ],
                              ),
                            ),
                          ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
