import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geauxpark/data/sample_parking_lots.dart';
import 'package:geauxpark/main.dart';
import 'package:geauxpark/models/parking_details.dart';
import 'package:geauxpark/models/parking_lot.dart';
import 'package:geauxpark/models/parking_permit.dart';
import 'package:geauxpark/repositories/parking_repository.dart';
import 'package:geauxpark/screens/parking_details_screen.dart';
import 'package:geauxpark/screens/permit_preferences_screen.dart';
import 'package:geauxpark/widgets/parking_lot_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/select_map_lot.dart';

Finder verticalScrollable() => find.byWidgetPredicate(
  (widget) =>
      widget is Scrollable && widget.axisDirection == AxisDirection.down,
);

void main() {
  testWidgets('no permits are selected by default', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const GeauxParkApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    final preferences = tester.widget<PermitPreferencesScreen>(
      find.byType(PermitPreferencesScreen),
    );
    expect(preferences.isLoading, isFalse);
    expect(preferences.selectedPermits, isEmpty);
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('official map lots can be searched, saved, and opened', (
    tester,
  ) async {
    await tester.pumpWidget(const GeauxParkApp());
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(SearchBar), 'Bernie Moore');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byTooltip('Save Bernie Moore Lot (104)'),
      250,
      scrollable: verticalScrollable().first,
    );
    expect(find.text('Unknown'), findsWidgets);
    expect(find.text('FULL'), findsNothing);
    await tester.tap(find.byTooltip('Save Bernie Moore Lot (104)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saved'));
    await tester.pumpAndSettle();
    expect(find.text('Bernie Moore Lot (104)'), findsOneWidget);
    await tester.tap(find.text('Bernie Moore Lot (104)'));
    await tester.pumpAndSettle();
    expect(find.text('Unknown'), findsWidgets);
    expect(find.text('Currently full'), findsNothing);
    await tester.scrollUntilVisible(
      find.text(
        'Bernie Moore Lot (104) is listed by LSU as Commuter (Zone 1) parking.',
      ),
      200,
      scrollable: verticalScrollable().first,
    );
    expect(
      find.text(
        'Bernie Moore Lot (104) is listed by LSU as Commuter (Zone 1) parking.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('saved parking persists after restart and can be removed', (
    tester,
  ) async {
    await tester.pumpWidget(const GeauxParkApp());
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byTooltip('Save Union Square Garage'),
      300,
      scrollable: verticalScrollable().first,
    );
    await Scrollable.ensureVisible(
      tester.element(find.byTooltip('Save Union Square Garage')),
      alignment: 0.3,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Save Union Square Garage'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Unsave Union Square Garage'), findsOneWidget);
    await tester.tap(find.text('Saved'));
    await tester.pumpAndSettle();
    expect(find.text('1 saved location'), findsOneWidget);
    expect(find.text('Union Square Garage'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const GeauxParkApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saved'));
    await tester.pumpAndSettle();
    expect(find.text('Union Square Garage'), findsOneWidget);
    await tester.tap(find.byTooltip('Unsave Union Square Garage'));
    await tester.pumpAndSettle();
    expect(find.text('No saved parking yet'), findsOneWidget);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getStringList('saved_parking_lot_ids'), isEmpty);
    await tester.tap(find.text('Find parking'));
    await tester.pumpAndSettle();
    expect(find.text('Find your parking'), findsOneWidget);
  });

  testWidgets('home screen presents organized parking discovery sections', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const GeauxParkApp());
    final homeScroll = find
        .byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        )
        .first;

    expect(find.text('GeauxPark'), findsOneWidget);
    expect(find.text('Find your parking'), findsOneWidget);
    expect(find.text('Quick filters'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Parking near LSU'),
      200,
      scrollable: homeScroll,
    );
    await tester.pumpAndSettle();
    expect(find.text('Parking near LSU'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Union Square Garage'),
      300,
      scrollable: homeScroll,
    );
    expect(find.text('Union Square Garage'), findsOneWidget);
  });

  testWidgets('bottom navigation tabs are labeled and selectable', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const GeauxParkApp());

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Map'), findsOneWidget);
    expect(find.text('Saved'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);

    await tester.tap(find.text('Map'));
    await tester.pumpAndSettle();

    expect(find.text('Parking map'), findsOneWidget);
  });

  testWidgets('app exposes a localization boundary', (tester) async {
    await tester.pumpWidget(const GeauxParkApp());
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));

    expect(app.supportedLocales, contains(const Locale('en')));
    expect(app.localizationsDelegates, isNotEmpty);
    expect(app.onGenerateTitle, isNotNull);
  });

  testWidgets('horizontal swipes move between bottom navigation tabs', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const GeauxParkApp());
    await tester.pumpAndSettle();

    final pages = find.byType(PageView);
    expect(pages, findsOneWidget);
    expect(find.text('Find your parking'), findsOneWidget);

    await tester.drag(pages, const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text('Parking map'), findsOneWidget);

    await tester.drag(find.byType(FlutterMap), const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
    await tester.drag(find.byType(FlutterMap), const Offset(200, 0));
    await tester.pumpAndSettle();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
    await tester.drag(
      find.byKey(const ValueKey('map-lot-type-filters')),
      const Offset(-200, 0),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
    await tester.tap(find.text('Saved'));
    await tester.pumpAndSettle();
    expect(find.text('Saved parking'), findsOneWidget);

    await tester.drag(pages, const Offset(500, 0));
    await tester.pumpAndSettle();
    expect(find.text('Parking map'), findsOneWidget);
  });

  testWidgets('permit selection persists and filters eligible lots', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const GeauxParkApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Your parking'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('permit-nicholson-gateway-resident')),
      250,
      scrollable: verticalScrollable().first,
    );
    await tester.tap(
      find.byKey(const ValueKey('permit-nicholson-gateway-resident')),
    );
    await tester.pumpAndSettle();

    final preferences = await SharedPreferences.getInstance();
    expect(
      preferences.getStringList('selected_parking_permit_ids'),
      contains('nicholson-gateway-resident'),
    );

    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.text('Best match for you'), findsOneWidget);
    expect(find.byKey(const ValueKey('best-parking-match')), findsOneWidget);
    await tester.tap(find.text('My permits'));
    await tester.pumpAndSettle();
    final nicholsonCard = find.byWidgetPredicate(
      (widget) =>
          widget is ParkingLotCard && widget.lot.id == 'nicholson-gateway',
    );
    await tester.scrollUntilVisible(
      nicholsonCard,
      300,
      scrollable: verticalScrollable().first,
    );
    expect(nicholsonCard, findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is ParkingLotCard && widget.lot.id == 'union-square-garage',
      ),
      findsNothing,
    );
  });

  testWidgets('parking search filters the visible results', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const GeauxParkApp());

    await tester.enterText(find.byType(SearchBar), 'Nicholson');
    await tester.pump();

    await tester.scrollUntilVisible(
      find.text('Nicholson Gateway'),
      300,
      scrollable: verticalScrollable().first,
    );

    expect(find.text('Nicholson Gateway'), findsOneWidget);
    expect(find.text('Union Square Garage'), findsNothing);
  });

  testWidgets('server catalog replaces bundled lots across the app', (
    tester,
  ) async {
    await tester.pumpWidget(
      const GeauxParkApp(parkingRepository: _CatalogRepository()),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(SearchBar), 'Server Test');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Server Test Lot'),
      250,
      scrollable: verticalScrollable().first,
    );
    expect(find.text('Server Test Lot'), findsOneWidget);
    expect(find.text('Union Square Garage'), findsNothing);

    await tester.tap(find.text('Map'));
    await tester.pumpAndSettle();
    await selectMapLot(tester, 'Server Test Lot');
    expect(find.text('Server Test Lot'), findsOneWidget);
  });

  testWidgets('parking card opens repository-backed details', (tester) async {
    await tester.pumpWidget(const GeauxParkApp());
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Union Square Garage'),
      300,
      scrollable: verticalScrollable().first,
    );
    final card = tester.widget<ParkingLotCard>(
      find.byWidgetPredicate(
        (widget) =>
            widget is ParkingLotCard && widget.lot.id == 'union-square-garage',
      ),
    );
    card.onTap();
    await tester.pumpAndSettle();

    expect(find.text('Parking details'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('About this location'),
      250,
      scrollable: verticalScrollable().first,
    );
    expect(find.text('About this location'), findsOneWidget);
    expect(find.text('Hours'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Covered parking'),
      300,
      scrollable: verticalScrollable().first,
    );
    expect(find.text('Covered parking'), findsOneWidget);
  });

  testWidgets('details skeleton handles unavailable server data', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ParkingDetailsScreen(
          lot: _testLot,
          repository: const _FakeParkingRepository(result: null),
          initiallySaved: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('About this location'),
      200,
      scrollable: verticalScrollable().first,
    );
    expect(find.text('Information not provided yet.'), findsWidgets);
    await tester.scrollUntilVisible(
      find.textContaining('when a parking data provider is connected'),
      300,
      scrollable: verticalScrollable().first,
    );
    expect(
      find.textContaining('when a parking data provider is connected'),
      findsOneWidget,
    );
    expect(find.text('Directions unavailable'), findsOneWidget);
  });

  testWidgets('details skeleton presents retry state for server errors', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ParkingDetailsScreen(
          lot: _testLot,
          repository: const _FakeParkingRepository(shouldThrow: true),
          initiallySaved: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Could not load Test Garage'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('failed save recovers and can be retried', (tester) async {
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: ParkingDetailsScreen(
          lot: _testLot,
          repository: const _FakeParkingRepository(),
          initiallySaved: false,
          onToggleSaved: (_) async {
            attempts++;
            throw Exception('storage implementation details');
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Save parking'));
    await tester.pumpAndSettle();

    expect(
      find.text('Could not update saved parking. Please try again.'),
      findsOneWidget,
    );
    expect(find.textContaining('storage implementation details'), findsNothing);
    expect(find.byTooltip('Save parking'), findsOneWidget);

    await tester.tap(find.byTooltip('Save parking'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
  });

  testWidgets('failed availability report recovers and can be retried', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: ParkingDetailsScreen(
          lot: _testLot,
          repository: const _FakeParkingRepository(),
          initiallySaved: false,
          onReportAvailability: (_, _, tip) async {
            attempts++;
            expect(tip, 'Use the east entrance');
            if (attempts == 1) throw Exception('report implementation details');
            return true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> submitReport() async {
      await tester.tap(
        find.byKey(const ValueKey('details-report-availability')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        '  Use the east entrance  ',
      );
      await Scrollable.ensureVisible(
        tester.element(
          find.byKey(const ValueKey('report-availability-filling-up')),
        ),
      );
      await tester.tap(
        find.byKey(const ValueKey('report-availability-filling-up')),
      );
      await tester.pumpAndSettle();
    }

    await submitReport();
    expect(
      find.text('Could not save the availability report. Please try again.'),
      findsOneWidget,
    );
    expect(find.textContaining('report implementation details'), findsNothing);
    expect(find.text('Report availability'), findsOneWidget);

    await submitReport();
    expect(attempts, 2);
    expect(find.text('Anonymous tip: Use the east entrance'), findsOneWidget);
  });
}

final _testLot = ParkingLot(
  id: 'test-garage',
  name: 'Test Garage',
  address: '100 Test Street',
  distanceMiles: 1,
  priceLabel: 'Price unavailable',
  spacesAvailable: 0,
  isAccessible: false,
  permitTypes: {ParkingPermit.visitor},
);

class _FakeParkingRepository implements ParkingRepository {
  const _FakeParkingRepository({this.result, this.shouldThrow = false});

  @override
  Future<List<ParkingLot>> fetchParkingLots() async => sampleParkingLots;

  final ParkingDetails? result;
  final bool shouldThrow;

  @override
  Future<ParkingDetails?> fetchParkingDetails(String lotId) async {
    if (shouldThrow) {
      throw const ParkingRepositoryException('Test failure');
    }
    return result;
  }
}

class _CatalogRepository implements ParkingRepository {
  const _CatalogRepository();

  @override
  Future<List<ParkingLot>> fetchParkingLots() async => [_serverLot];

  @override
  Future<ParkingDetails?> fetchParkingDetails(String lotId) async {
    return const ParkingDetails(
      lotId: 'server-test-lot',
      description: 'Loaded from the server catalog.',
      latitude: 30.412,
      longitude: -91.181,
    );
  }
}

final _serverLot = ParkingLot(
  id: 'server-test-lot',
  name: 'Server Test Lot',
  address: 'LSU campus',
  distanceMiles: 0.1,
  priceLabel: 'Permit required',
  spacesAvailable: null,
  isAccessible: null,
  permitTypes: {ParkingPermit.commuter},
  latitude: 30.412,
  longitude: -91.181,
);
