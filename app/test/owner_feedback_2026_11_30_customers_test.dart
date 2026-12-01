// Owner voice notes of 2026-11-30, «بيانات العملاء»:
//
// «اسم العميل مش بيبان فوق الرقم، يعني هو أول سطر المفروض يبان اسم العميل
// وتاني سطر الرقم بتاعه». The sale had the name «Nour»; a name with no Arabic
// letter was replaced by «عميل» and the phone number.
//
// «تم تسجيله في جروب الواتساب ولم يتم تسجيله في جروب الواتساب … بدل ما يخش
// جوه كارت العميل … أدوس عليه بس يغير اللون وخلاص», like the old app's
// «تم التصليح / لم يتم التصليح», and the customer is then listed under
// «جروب الواتساب».
import 'package:eldafttar/src/features/customers/data/customer_codec.dart';
import 'package:eldafttar/src/features/customers/domain/customer_rules.dart';
import 'package:eldafttar/src/features/customers/presentation/customer_list_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'customer_fixtures.dart';
import 'customer_saved_number_test.dart' show savedPhones;
import 'customer_statistics_fixtures.dart';
import 'customer_widget_test.dart' show customerHost, customerScreen, size;
import 'repair_command_flow_test.dart' show MemoryLocker;

FakeCustomers _fake({String name = 'Nour', bool inGroup = false}) {
  final g = FakeCustomers();
  g.row = {
    ...statisticsCustomerJson(),
    'display_name': name,
    'in_whatsapp_group': inGroup,
    'phones': savedPhones('saved'),
  };
  return g;
}

OutlinedButton _pill(WidgetTester t) => t.widget<OutlinedButton>(
  find.byKey(const Key('customer-whatsapp-group-$customerId')),
);

Color? _pillColor(WidgetTester t) =>
    _pill(t).style?.foregroundColor?.resolve(const <WidgetState>{});

void main() {
  group('a customer name', () {
    test('may be written in Latin letters', () {
      expect(validCustomerName('Nour'), isTrue);
      expect(validCustomerName('Mona Ali'), isTrue);
      expect(validCustomerName('منى'), isTrue);
      expect(validCustomerName('منى Mona'), isTrue);
    });

    test('still needs a letter and no stray spaces', () {
      expect(validCustomerName('+201012345678'), isFalse);
      expect(validCustomerName('123'), isFalse);
      expect(validCustomerName(' Nour'), isFalse);
      expect(validCustomerName(''), isFalse);
    });

    test('a Latin name from the server is read as it is', () {
      final customer = parseCustomer({
        ...statisticsCustomerJson(),
        'display_name': 'Nour',
      });
      expect(customer.name, 'Nour');
    });
  });

  testWidgets('the card shows the name on the first line, the number below', (
    t,
  ) async {
    size(t);
    await t.pumpWidget(customerHost(customerScreen(_fake(), MemoryLocker())));
    await t.pumpAndSettle();
    final name = find.byKey(const Key('customer-$customerId'));
    expect(t.widget<Text>(name).data, 'Nour');
    final number = find.descendant(
      of: find.byKey(const Key('customer-card-$customerId')),
      matching: find.textContaining('+20'),
    );
    expect(number, findsOneWidget);
    expect(t.getRect(name).bottom <= t.getRect(number).top, isTrue);
    expect(find.textContaining('عميل +'), findsNothing);
  });

  testWidgets('one tap on the card registers the customer in the group', (
    t,
  ) async {
    size(t);
    final g = _fake();
    await t.pumpWidget(customerHost(customerScreen(g, MemoryLocker())));
    await t.pumpAndSettle();
    final scheme = Theme.of(
      t.element(find.byKey(const Key('customer-card-$customerId'))),
    ).colorScheme;
    expect(find.text('لم يتم تسجيله في جروب الواتساب'), findsOneWidget);
    expect(_pillColor(t), scheme.error);

    await t.tap(find.byKey(const Key('customer-whatsapp-group-$customerId')));
    await t.pumpAndSettle();

    // Saved by the server at once: no page inside the card, no review step.
    expect(g.sent.single.kind, 'customer_status');
    final payload = g.sent.single.body['p_payload']! as Map;
    expect(payload['in_whatsapp_group'], isTrue);
    expect(payload['is_vip'], g.row['is_vip']);
    expect(payload['has_open_request'], g.row['has_open_request']);
    expect(find.byKey(const Key('customer-card-$customerId')), findsOneWidget);
    expect(find.byKey(const Key('customer-detail-header')), findsNothing);
    expect(find.text('حفظ الحالة'), findsNothing);
    expect(find.text('تم تسجيله في جروب الواتساب'), findsOneWidget);
    expect(_pillColor(t), scheme.tertiary);

    // A second tap takes him out again.
    await t.tap(find.byKey(const Key('customer-whatsapp-group-$customerId')));
    await t.pumpAndSettle();
    expect(
      (g.sent.last.body['p_payload']! as Map)['in_whatsapp_group'],
      isFalse,
    );
    expect(find.text('لم يتم تسجيله في جروب الواتساب'), findsOneWidget);
    expect(_pillColor(t), scheme.error);
    expect(t.takeException(), isNull);
  });

  testWidgets('the colour changes only after the server saved it', (t) async {
    size(t);
    final g = _fake()..rejected = 'stale_customer';
    await t.pumpWidget(customerHost(customerScreen(g, MemoryLocker())));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('customer-whatsapp-group-$customerId')));
    await t.pumpAndSettle();
    expect(g.sent, hasLength(1));
    expect(find.text('لم يتم تسجيله في جروب الواتساب'), findsOneWidget);
    expect(find.text('تم تسجيله في جروب الواتساب'), findsNothing);
    expect(
      find.text('تغيّر ملف العميل. ارجع إلى التفاصيل وأعد المراجعة.'),
      findsOneWidget,
    );
    await t.pump(const Duration(seconds: 8));
    await t.pumpAndSettle();
  });

  testWidgets('a reader sees the state and cannot change it', (t) async {
    size(t);
    final g = _fake(inGroup: true);
    await t.pumpWidget(
      customerHost(customerScreen(g, MemoryLocker(), readOnly: true)),
    );
    await t.pumpAndSettle();
    expect(find.text('تم تسجيله في جروب الواتساب'), findsOneWidget);
    expect(_pill(t).onPressed, isNull);
  });

  for (final dark in [false, true]) {
    for (final width in [320.0, 390.0, 1440.0]) {
      for (final scale in [1.0, 1.3]) {
        testWidgets(
          'the pill fits the card: ${dark ? 'dark' : 'light'} $width x$scale',
          (t) async {
            size(t, width: width);
            await t.pumpWidget(
              customerHost(
                customerScreen(_fake(), MemoryLocker()),
                brightness: dark ? Brightness.dark : Brightness.light,
                scale: scale,
              ),
            );
            await t.pumpAndSettle();
            final card = t.getRect(
              find.byKey(const Key('customer-card-$customerId')),
            );
            final pill = t.getRect(find.byType(CustomerWhatsappGroupPill));
            expect(pill.left >= card.left && pill.right <= card.right, isTrue);
            expect(t.takeException(), isNull);
          },
        );
      }
    }
  }
}
