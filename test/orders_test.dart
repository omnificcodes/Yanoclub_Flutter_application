import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:yanoclub_flutter/core/network/api_client.dart';
import 'package:yanoclub_flutter/core/network/api_exception.dart';
import 'package:yanoclub_flutter/core/theme/app_theme.dart';
import 'package:yanoclub_flutter/features/auth/session_controller.dart';
import 'package:yanoclub_flutter/features/customer/my_orders_screen.dart';
import 'package:yanoclub_flutter/features/discovery/discovery_providers.dart';
import 'package:yanoclub_flutter/features/discovery/shop_detail_screen.dart';
import 'package:yanoclub_flutter/features/merchant/merchant_screens.dart' show MerchantShell;
import 'package:yanoclub_flutter/features/merchant/order_alerts.dart';
import 'package:yanoclub_flutter/features/merchant/order_settings_screen.dart';
import 'package:yanoclub_flutter/features/merchant/orders_screen.dart';
import 'package:yanoclub_flutter/features/shell/customer_shell.dart';
import 'package:yanoclub_flutter/shared/models/session.dart';
import 'package:yanoclub_flutter/shared/models/shop.dart';
import 'package:yanoclub_flutter/shared/models/shop_order.dart';
import 'package:yanoclub_flutter/shared/repositories/merchant_repository.dart';

import 'api_client_test.dart' show FakeTokens;

/// Online orders in the app: the merchant's Orders tab, its settings, the new-order
/// alert (sound + banner + badge) and what customers see.

Map<String, dynamic> _order({int id = 11, String status = 'pending', String kind = 'booking', bool isNew = true, List<String>? actions, Map<String, dynamic> more = const {}}) => {
      'id': id,
      'order_no': 'YC$id',
      'kind': kind,
      'order_type': kind == 'booking' ? 'appointment' : 'purchase',
      'type_label': kind == 'booking' ? 'Appointment' : 'Order',
      'status': status,
      'status_label': {'pending': 'New', 'confirmed': 'Confirmed', 'completed': 'Completed', 'cancelled': 'Cancelled'}[status],
      'is_new': isNew,
      'payment_method': 'at_shop',
      'payment_status': 'unpaid',
      'currency': '₹',
      'subtotal': 500,
      'delivery_fee': 0,
      'total': 500,
      'amount_paid': 0,
      'balance_due': 500,
      'customer': {'id': null, 'name': 'Ravi Kumar', 'phone': '9876543210', 'phone_digits': '919876543210', 'email': null},
      'items': [
        {'name': 'Foam Car Wash', 'type': 'service', 'qty': 1, 'units': 1, 'unit_price': 500, 'line_total': 500},
      ],
      'items_text': 'Foam Car Wash',
      'when_text': kind == 'booking' ? 'Mon 10 Nov, 10:30 AM' : null,
      'guests': null,
      'fulfilment': kind == 'booking' ? null : 'pickup',
      'answers': [
        {'q': 'Vehicle model', 'a': 'Swift'},
      ],
      'actions': actions ?? (status == 'pending' ? ['confirm', 'cancel'] : status == 'confirmed' ? ['complete', 'cancel'] : <String>[]),
      'created_at': '2026-11-06T04:30:00.000000Z',
      'created_text': '6 Nov, 10:00 AM',
      ...more,
    };

Map<String, dynamic> _page(List<Map<String, dynamic>> rows, {Map<String, int>? counts, bool enabled = true, bool canManage = true}) => {
      'status': true,
      'data': rows,
      'meta': {
        'tab': 'new',
        'counts': counts ?? {'new': rows.length, 'upcoming': 0, 'completed': 0, 'cancelled': 0, 'unpaid': 0},
        'current_page': 1,
        'last_page': 1,
        'total': rows.length,
        'currency': '₹',
        'ordering': {'enabled': enabled, 'tab_label': 'Services', 'page_url': 'https://yanoclub.com/profile/cash-wa#tab-contact', 'can_manage': canManage},
      },
    };

Map<String, dynamic> _settings({bool enabled = false, String? tabLabel, bool canManage = true, bool online = true}) => {
      'enabled': enabled,
      'tab_label': tabLabel,
      'auto_tab_label': 'Services',
      'suggestions': ['Shop', 'Services', 'Menu', 'Rooms', 'Classes'],
      'pay_online': false,
      'pay_at_shop': true,
      'online_available': online,
      'gateway_mode': online ? 'platform' : null,
      'advance_percent': 100,
      'pickup_enabled': true,
      'delivery_enabled': false,
      'delivery_fee': 0,
      'min_order_amount': 0,
      'auto_confirm': false,
      'checkout_note': null,
      'currency': '₹',
      'items_total': 3,
      'items_orderable': 2,
      'page_url': 'https://yanoclub.com/profile/cash-wa#tab-contact',
      'can_manage': canManage,
    };

class _Repo extends MerchantRepository {
  _Repo() : super(ApiClient(FakeTokens('t')), 'KEY12345');

  Map<String, dynamic> page = _page([_order()]);
  OrderPulse pulse = OrderPulse.empty;
  Map<String, dynamic> cfg = _settings();
  String? failAction;
  final List<String> calls = [];
  final List<Map<String, dynamic>> saved = [];

  @override
  Future<OrdersPage> orders({OrderTab tab = OrderTab.fresh, int page = 1, String? q}) async {
    calls.add('orders:${tab.key}:${q ?? ''}');
    return OrdersPage.fromJson(this.page);
  }

  @override
  Future<OrderPulse> orderPulse() async {
    calls.add('pulse');
    return pulse;
  }

  @override
  Future<({ShopOrder order, String message})> orderAction(int id, String action, {String? reason}) async {
    calls.add('action:$id:$action:${reason ?? ''}');
    if (failAction != null) throw ApiException(failAction!, statusCode: 422);
    final next = {'confirm': 'confirmed', 'complete': 'completed', 'cancel': 'cancelled'}[action] ?? 'confirmed';
    page = _page([_order(id: id, status: next, isNew: false)], counts: {'new': 0, 'upcoming': next == 'confirmed' ? 1 : 0, 'completed': 0, 'cancelled': next == 'cancelled' ? 1 : 0});
    return (order: ShopOrder.fromJson(_order(id: id, status: next, isNew: false)), message: action == 'confirm' ? 'Order confirmed.' : 'Order cancelled.');
  }

  @override
  Future<OrderSettings> orderSettings() async => OrderSettings.fromJson(cfg);

  @override
  Future<OrderSettings> saveOrderSettings(Map<String, dynamic> changes) async {
    saved.add(changes);
    cfg = {...cfg, ...changes, if (changes['tab_label'] == '') 'tab_label': null};
    return OrderSettings.fromJson(cfg);
  }
}

class _Player implements OrderAlertPlayer {
  int plays = 0;
  @override
  Future<void> play() async => plays++;
}

class _FixedSession extends SessionController {
  _FixedSession(this._s);
  final AppSession? _s;
  @override
  Future<AppSession?> build() async => _s;
}

AppSession _merchant({bool owner = true}) => AppSession.fromJson({
      'user': {'id': 1, 'name': 'T'},
      'role': 'merchant',
      'is_merchant': true,
      'is_customer': false,
      'merchant': {'business_id': 1, 'business_key': 'KEY12345', 'business_name': 'Cash-Wa', 'currency': '₹', 'value_per_point': 1, 'staff_role': owner ? 'owner' : 'staff', 'permissions': []},
    });

Widget _app(_Repo repo, Widget home, {_Player? player, bool owner = true}) => ProviderScope(
      key: UniqueKey(), // a fresh scope (and screen state) every time a test pumps another app
      overrides: [
        merchantRepositoryProvider.overrideWithValue(repo),
        orderAlertPlayerProvider.overrideWithValue(player ?? _Player()),
        orderPulseIntervalProvider.overrideWithValue(const Duration(hours: 1)),
        sessionProvider.overrideWith(() => _FixedSession(_merchant(owner: owner))),
      ],
      child: MaterialApp(theme: AppTheme.light(), home: home),
    );

void _phone(WidgetTester tester, {Size size = const Size(400, 1600)}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  group('models', () {
    test('an order parses with its customer, items, answers and allowed actions', () {
      final o = ShopOrder.fromJson(_order());
      expect([o.id, o.orderNo, o.kind, o.status, o.isNew], [11, 'YC11', 'booking', 'pending', true]);
      expect([o.customerName, o.customerPhoneDigits, o.customerId], ['Ravi Kumar', '919876543210', null]);
      expect(o.items.single.name, 'Foam Car Wash');
      expect([o.answers.single.label, o.answers.single.value], ['Vehicle model', 'Swift']);
      expect(o.whenText, 'Mon 10 Nov, 10:30 AM');
      expect([o.can('confirm'), o.can('complete'), o.isBooking, o.isPending], [true, false, true, true]);
      expect(o.paymentText(), 'Pay at shop');
    });

    test('payment wording covers every state', () {
      String text(Map<String, dynamic> more) => ShopOrder.fromJson(_order(more: more)).paymentText();
      expect(text({'payment_status': 'paid', 'payment_method': 'online'}), 'Paid online');
      expect(text({'payment_status': 'partial', 'amount_paid': 150, 'balance_due': 350}), '₹150 paid · ₹350 due');
      expect(text({'payment_status': 'refund_due', 'amount_paid': 500}), 'Refund ₹500 to customer');
      expect(text({'payment_status': 'refunded'}), 'Refunded');
      expect(text({'payment_method': 'none', 'total': 0}), 'No payment');
    });

    test('a page carries tab counts and whether ordering is on; a bare payload is safe', () {
      final p = OrdersPage.fromJson(_page([_order()], counts: {'new': 3, 'upcoming': 2, 'completed': 9, 'cancelled': 1}));
      expect([p.count(OrderTab.fresh), p.count(OrderTab.upcoming), p.count(OrderTab.completed), p.count(OrderTab.cancelled)], [3, 2, 9, 1]);
      expect([p.ordering.enabled, p.ordering.tabLabel, p.ordering.canManage, p.hasMore], [true, 'Services', true, false]);

      final bare = OrdersPage.fromJson({'data': []});
      expect([bare.items, bare.count(OrderTab.fresh), bare.currency], [isEmpty, 0, '₹']);
      expect(OrderPulse.fromJson({}).pending, 0);
      expect(ShopOrder.fromJson({}).customerName, 'Customer');
    });

    test('the shop page model reads the tab title and what can be ordered; older servers send none', () {
      final d = ShopDetail.fromJson({
        'id': 7,
        'name': 'Near Cafe',
        'currency': '₹',
        'shop_tab_label': 'Menu',
        'ordering': {'enabled': true, 'button': 'Order online', 'url': 'https://yanoclub.com/profile/near-cafe#tab-contact'},
        'rewards_catalog': [
          {'id': 1, 'name': 'Filter Coffee', 'type': 'product', 'required_points': 0, 'required_visits': 0, 'price': 40, 'order_button': 'Add to basket'},
          {'id': 2, 'name': 'Free Coffee', 'type': 'product', 'required_points': 200, 'required_visits': 0, 'price': 0, 'order_button': null},
        ],
      });
      expect([d.shopTabLabel, d.canOrder, d.orderButton], ['Menu', true, 'Order online']);
      expect(d.orderableItems.map((c) => c.name), ['Filter Coffee']);
      expect([d.catalog[0].price, d.catalog[0].redeemable, d.catalog[1].orderable, d.catalog[1].redeemable], [40, false, false, true]);

      final old = ShopDetail.fromJson({'id': 1, 'name': 'Old', 'currency': '₹', 'rewards_catalog': [{'id': 1, 'name': 'Tea', 'required_points': 50}]});
      expect([old.canOrder, old.shopTabLabel, old.orderableItems], [false, null, isEmpty]);
    });
  });

  group('new-order alert', () {
    test('chimes once for each new order, never for the ones already waiting at start', () async {
      final repo = _Repo()..pulse = const OrderPulse(pending: 2, open: 3, latestId: 40);
      final player = _Player();
      final c = ProviderContainer(overrides: [
        merchantRepositoryProvider.overrideWithValue(repo),
        orderAlertPlayerProvider.overrideWithValue(player),
        orderPulseIntervalProvider.overrideWithValue(const Duration(hours: 1)),
      ]);
      addTearDown(c.dispose);
      final sub = c.listen(orderPulseProvider, (_, __) {});
      final ctl = c.read(orderPulseProvider.notifier);

      await ctl.check();                                             // baseline: badge, no sound
      expect([sub.read().pending, sub.read().alert, player.plays, sub.read().changes], [2, isNull, 0, 0]);

      await ctl.check();                                             // nothing changed
      expect([player.plays, sub.read().changes], [0, 0]);

      repo.pulse = const OrderPulse(pending: 3, open: 4, latestId: 41, latestOrderNo: 'YC41', latestTitle: 'Ravi Kumar', latestText: 'Foam Car Wash');
      await ctl.check();
      expect([sub.read().pending, sub.read().alert?.latestTitle, player.plays, sub.read().changes], [3, 'Ravi Kumar', 1, 1]);

      await ctl.check();                                             // same order again: silent
      expect(player.plays, 1);

      // The shop accepts one elsewhere: the list should refresh, without a sound.
      repo.pulse = const OrderPulse(pending: 2, open: 4, latestId: 41);
      await ctl.check();
      expect([sub.read().pending, player.plays, sub.read().changes], [2, 1, 2]);

      ctl.dismissAlert();
      expect(sub.read().alert, isNull);

      // An unpaid online checkout raises the id but is not pending: no alert.
      repo.pulse = const OrderPulse(pending: 0, open: 2, latestId: 42);
      await ctl.check();
      expect([player.plays, sub.read().alert], [1, isNull]);

      // Background: no calls; back in front: checks straight away.
      ctl.setPaused(true);
      final before = repo.calls.length;
      await ctl.check();
      expect(repo.calls.length, before);
      repo.pulse = const OrderPulse(pending: 1, open: 3, latestId: 43, latestTitle: 'Anu');
      ctl.setPaused(false);
      await Future<void>.delayed(Duration.zero);
      expect([player.plays, sub.read().alert?.latestTitle], [2, 'Anu']);
    });

    test('a failing server never breaks the app or plays a sound', () async {
      final player = _Player();
      final c = ProviderContainer(overrides: [
        merchantRepositoryProvider.overrideWithValue(_ThrowingRepo()),
        orderAlertPlayerProvider.overrideWithValue(player),
        orderPulseIntervalProvider.overrideWithValue(const Duration(hours: 1)),
      ]);
      addTearDown(c.dispose);
      final sub = c.listen(orderPulseProvider, (_, __) {});
      await c.read(orderPulseProvider.notifier).check();
      expect([sub.read().pending, player.plays], [0, 0]);
    });

    testWidgets('banner announces the order and opens the Orders tab', (tester) async {
      _phone(tester, size: const Size(400, 800));
      final repo = _Repo()..pulse = const OrderPulse(pending: 0, open: 0, latestId: 5);
      final player = _Player();
      var opened = 0;
      await tester.pumpWidget(_app(repo, Scaffold(body: Stack(children: [const Center(child: Text('POS')), NewOrderBanner(onOpen: () => opened++)])), player: player));
      await tester.pump();
      final c = ProviderScope.containerOf(tester.element(find.byType(NewOrderBanner)));
      await tester.pump(const Duration(milliseconds: 50));

      repo.pulse = const OrderPulse(pending: 1, open: 1, latestId: 6, latestTitle: 'Ravi Kumar', latestText: 'Foam Car Wash · Mon 10 Nov, 10:30 AM');
      await c.read(orderPulseProvider.notifier).check();
      await tester.pumpAndSettle();
      expect(player.plays, 1);
      expect(find.text('New order'), findsOneWidget);
      expect(find.text('Ravi Kumar'), findsOneWidget);
      expect(find.textContaining('Foam Car Wash'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('View'));
      await tester.pumpAndSettle();
      expect(opened, 1);
      expect(c.read(orderPulseProvider).alert, isNull);
    });

    test('the bar has four tabs; Orders and Rewards light up Shop', () {
      expect(MerchantShell.barBranches, [0, 2, 4, 5]);
      expect([for (var b = 0; b < 6; b++) MerchantShell.barIndexFor(b)], [0, 3, 1, 3, 2, 3], reason: 'POS, Orders→Shop, Customers, Rewards→Shop, Sales, Shop');
      expect(MerchantShell.barBranches[MerchantShell.barIndexFor(MerchantShell.ordersTab)], MerchantShell.shopTab);
    });

    testWidgets('the merchant bar with a new-orders badge on Shop fits a narrow phone at 1.3x text', (tester) async {
      _phone(tester, size: const Size(320, 700));
      await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(size: Size(320, 700), textScaler: TextScaler.linear(1.3)),
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            bottomNavigationBar: FloatingNavBar(dark: true, index: 3, onTap: (_) {}, items: const [
              NavItem(LucideIcons.layoutGrid, 'POS'),
              NavItem(LucideIcons.users, 'Customers'),
              NavItem(LucideIcons.receipt, 'Sales'),
              NavItem(LucideIcons.store, 'Shop', badge: 12),
            ]),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('Customers'), findsOneWidget);
      expect(find.bySemanticsLabel('Shop, 12 new'), findsOneWidget);
      expect(find.text('Orders'), findsNothing);
    });
  });

  group('Orders tab', () {
    testWidgets('lists new orders with counts and accepts one', (tester) async {
      _phone(tester);
      final repo = _Repo();
      await tester.pumpWidget(_app(repo, const MerchantOrdersScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Ravi Kumar'), findsOneWidget);
      expect(find.textContaining('#YC11'), findsOneWidget);
      expect(find.text('Foam Car Wash'), findsOneWidget);
      expect(find.text('Mon 10 Nov, 10:30 AM'), findsOneWidget);
      expect(find.text('₹500'), findsOneWidget);
      expect(find.text('Pay at shop'), findsOneWidget);
      expect(find.bySemanticsLabel('New, 1'), findsOneWidget);
      expect(find.text('Accept'), findsOneWidget);
      expect(find.text('Decline'), findsOneWidget);

      await tester.tap(find.text('Accept'));
      await tester.pumpAndSettle();
      expect(repo.calls, contains('action:11:confirm:'));
      expect(find.text('Order confirmed.'), findsOneWidget);
      // The list reloaded from the server: the order is confirmed and offers the next step.
      expect(find.text('Confirmed'), findsOneWidget);
      expect(find.text('Mark done'), findsOneWidget);
      expect(find.bySemanticsLabel('Upcoming, 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('declining asks for a reason and sends it', (tester) async {
      _phone(tester);
      final repo = _Repo();
      await tester.pumpWidget(_app(repo, const MerchantOrdersScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Decline'));
      await tester.pumpAndSettle();
      expect(find.text('Decline this booking?'), findsOneWidget);
      await tester.tap(find.text('Keep it'));
      await tester.pumpAndSettle();
      expect(repo.calls.where((c) => c.startsWith('action')), isEmpty);

      await tester.tap(find.text('Decline'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Fully booked');
      await tester.tap(find.widgetWithText(FilledButton, 'Decline'));
      await tester.pumpAndSettle();
      expect(repo.calls, contains('action:11:cancel:Fully booked'));
      expect(find.text('Order cancelled.'), findsOneWidget);
    });

    testWidgets('the detail sheet shows everything and a refused action reports the server message', (tester) async {
      _phone(tester, size: const Size(400, 2000));
      final repo = _Repo()..failAction = 'This order was already cancelled by the customer.';
      await tester.pumpWidget(_app(repo, const MerchantOrdersScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ravi Kumar'));
      await tester.pumpAndSettle();
      expect(find.text('Appointment #YC11'), findsOneWidget);
      expect(find.text('Vehicle model'), findsOneWidget);
      expect(find.text('Swift'), findsOneWidget);
      expect(find.textContaining('Guest'), findsOneWidget);
      expect(find.byTooltip('Call'), findsOneWidget);
      expect(find.byTooltip('WhatsApp'), findsOneWidget);
      expect(find.text('Total'), findsOneWidget);

      await tester.tap(find.widgetWithText(InkWell, 'Accept').last);
      await tester.pumpAndSettle();
      expect(repo.calls, contains('action:11:confirm:'));
      expect(find.text('This order was already cancelled by the customer.'), findsOneWidget);
    });

    testWidgets('a shop that never switched ordering on sees how to start; staff are told to ask the owner', (tester) async {
      _phone(tester);
      final repo = _Repo()..page = _page([], enabled: false);
      await tester.pumpWidget(_app(repo, const MerchantOrdersScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Take orders and bookings online'), findsOneWidget);
      expect(find.text('Set up online orders'), findsOneWidget);
      expect(find.byTooltip('Order settings'), findsOneWidget);

      await tester.pumpWidget(_app(_Repo()..page = _page([], enabled: false, canManage: false), const MerchantOrdersScreen(), owner: false));
      await tester.pumpAndSettle();
      expect(find.text('Ask the shop owner to switch on online orders.'), findsOneWidget);
      expect(find.text('Set up online orders'), findsNothing);
      expect(find.byTooltip('Order settings'), findsNothing);
    });

    testWidgets('searching looks across all tabs and an empty result says so', (tester) async {
      _phone(tester);
      final repo = _Repo();
      await tester.pumpWidget(_app(repo, const MerchantOrdersScreen()));
      await tester.pumpAndSettle();

      repo.page = _page([], counts: {'new': 1, 'upcoming': 0, 'completed': 0, 'cancelled': 0});
      await tester.enterText(find.byType(TextField).first, 'nobody');
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(repo.calls.last, 'orders:new:nobody');
      expect(find.text('No orders found'), findsOneWidget);
    });
  });

  group('order settings', () {
    testWidgets('owner switches ordering on and names the tab; only the changes are sent', (tester) async {
      _phone(tester, size: const Size(400, 2400));
      final repo = _Repo();
      await tester.pumpWidget(_app(repo, const OrderSettingsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('2 of 3 items can be ordered from your page'), findsOneWidget);
      expect(find.text('Automatic: Services'), findsOneWidget);

      await tester.tap(find.widgetWithText(SwitchListTile, 'Take orders online'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Rooms'));
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(repo.saved.single, {'enabled': true, 'tab_label': 'Rooms'});
    });

    testWidgets('paying at the shop cannot be switched off while online payment is off; staff cannot edit', (tester) async {
      _phone(tester, size: const Size(400, 2400));
      final repo = _Repo()..cfg = _settings(enabled: true, online: false);
      await tester.pumpWidget(_app(repo, const OrderSettingsScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(SwitchListTile, 'Pay at the shop'));
      await tester.pump();
      expect(tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Pay at the shop')).value, isTrue);
      expect(tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Pay online')).onChanged, isNull);
      expect(find.textContaining('Needs rupee prices and a payment account'), findsOneWidget);

      await tester.pumpWidget(_app(_Repo()..cfg = _settings(enabled: true, canManage: false), const OrderSettingsScreen(), owner: false));
      await tester.pumpAndSettle();
      expect(find.text('Only the shop owner can change these settings.'), findsOneWidget);
      expect(find.text('Save'), findsNothing);
      expect(tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Take orders online')).onChanged, isNull);
    });
  });

  group('customer side', () {
    testWidgets('shop page lists what can be ordered under the shop\'s own tab title', (tester) async {
      _phone(tester, size: const Size(420, 2600));
      final shop = {
        'id': 7,
        'name': 'Near Cafe',
        'category': 'restaurant_cafe',
        'currency': '₹',
        'shop_tab_label': 'Menu',
        'ordering': {'enabled': true, 'button': 'Order online', 'url': 'https://yanoclub.com/profile/near-cafe#tab-contact'},
        'rewards_catalog': [
          {'id': 1, 'name': 'Filter Coffee', 'type': 'product', 'required_points': 0, 'required_visits': 0, 'price': 40, 'order_button': 'Add to basket'},
          {'id': 2, 'name': 'Free Coffee', 'type': 'product', 'required_points': 200, 'required_visits': 0, 'price': 0, 'order_button': null},
        ],
      };
      await tester.pumpWidget(ProviderScope(
        overrides: [shopDetailProvider(7).overrideWith((ref) async => ShopDetail.fromJson(shop))],
        child: MaterialApp(theme: AppTheme.light(), home: const ShopDetailScreen(id: 7)),
      ));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));

      expect(find.text('Menu'), findsOneWidget);
      expect(find.text('Filter Coffee'), findsOneWidget);
      expect(find.text('₹40'), findsOneWidget);
      expect(find.text('Add to basket'), findsOneWidget);
      expect(find.text('Order online'), findsOneWidget);
      // The points reward stays in the redeem row; the priced item is not repeated there.
      expect(find.text('Redeem your points for'), findsOneWidget);
      expect(find.text('Free Coffee'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an order card shows the shop, status, booking time and what is due', (tester) async {
      _phone(tester, size: const Size(400, 800));
      final order = CustomerOrder.fromJson({
        'order_no': 'YCAB12',
        'kind': 'booking',
        'status': 'confirmed',
        'status_label': 'Confirmed',
        'is_open': true,
        'items_text': 'Foam Car Wash',
        'when_text': 'Mon 10 Nov, 10:30 AM',
        'currency': '₹',
        'total': 500,
        'amount_paid': 150,
        'balance_due': 350,
        'payment_status': 'partial',
        'business': {'id': 1, 'name': 'Cash-Wa Car Detailing', 'logo': null},
        'tracking_url': 'https://yanoclub.com/profile/cash-wa/orders/YCAB12?t=x',
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
      await tester.pumpWidget(MaterialApp(theme: AppTheme.light(), home: Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: CustomerOrderCard(order: order)))));
      await tester.pumpAndSettle();

      expect(find.text('Cash-Wa Car Detailing'), findsOneWidget);
      expect(find.text('Confirmed'), findsOneWidget);
      expect(find.text('Mon 10 Nov, 10:30 AM'), findsOneWidget);
      expect(find.text('₹350 due at the shop'), findsOneWidget);
      expect(find.text('Track'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

class _ThrowingRepo extends MerchantRepository {
  _ThrowingRepo() : super(ApiClient(FakeTokens('t')), 'KEY12345');
  @override
  Future<OrderPulse> orderPulse() async => throw ApiException('Server error', statusCode: 500);
}
