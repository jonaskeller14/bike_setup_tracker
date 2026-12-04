import 'package:bike_setup_tracker/l10n/enum_labels.dart';
import 'package:bike_setup_tracker/l10n/l10n.dart';
import 'package:bike_setup_tracker/models/app_settings.dart';
import 'package:bike_setup_tracker/models/component/component.dart';
import 'package:bike_setup_tracker/models/component/installation.dart';
import 'package:bike_setup_tracker/models/component_stats.dart';
import 'package:bike_setup_tracker/repositories/app_repository.dart';
import 'package:bike_setup_tracker/services/app_hint_service.dart';
import 'package:bike_setup_tracker/services/component_hierarchy_resolver.dart';
import 'package:bike_setup_tracker/services/subscription_service.dart';
import 'package:bike_setup_tracker/theme.dart';
import 'package:bike_setup_tracker/widgets/sheets/replace_component.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../goldens/support/localized_test_app.dart';

class MockAppRepository extends Mock implements AppRepository {}

class MockSubscriptionService extends Mock implements SubscriptionService {
  MockSubscriptionService({this.hasStravaEntitlement = false});

  @override
  final bool hasStravaEntitlement;
}

void main() {
  late MockAppRepository mockRepository;
  late AppSettings appSettings;
  late Component currentComponent;
  late Component spareFork;
  late Component spareChain;
  late Map<String, Component> componentsMap;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    mockRepository = MockAppRepository();
    appSettings = AppSettings()..enableInstallationTimeline = true;

    // Installed on b1 -> bike != null (the component being replaced).
    currentComponent = Component(
      id: 'c1',
      name: 'Current Fork',
      componentType: ComponentType.fork,
      installations: [Installation.sinceBeginning(parent: 'b1')],
      adjustments: const [],
    );
    // Never installed -> bike == null (uninstalled), same type as current.
    spareFork = Component(
      id: 'c2',
      name: 'Spare Fork',
      componentType: ComponentType.fork,
      installations: const [],
      adjustments: const [],
    );
    // Uninstalled, different type than current.
    spareChain = Component(
      id: 'c3',
      name: 'Spare Chain',
      componentType: ComponentType.chain,
      installations: const [],
      adjustments: const [],
    );

    componentsMap = {
      currentComponent.id: currentComponent,
      spareFork.id: spareFork,
      spareChain.id: spareChain,
    };
    // thenAnswer (not thenReturn) so mutating componentsMap is reflected on rebuild.
    when(() => mockRepository.components).thenAnswer((_) => componentsMap);
    when(() => mockRepository.componentHierarchy)
        .thenAnswer((_) => ComponentHierarchyResolver(componentsMap));
    when(() => mockRepository.componentStatsOf(any())).thenReturn(ComponentStats.zero);
  });

  Widget harness({required ValueChanged<ReplaceComponentResult?> onResult, bool hasStravaEntitlement = false}) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: appSettings),
        ChangeNotifierProvider<AppRepository>.value(value: mockRepository),
        ChangeNotifierProvider(create: (_) => AppHintService(appRepository: mockRepository, appSettings: appSettings)),
        ChangeNotifierProvider<SubscriptionService>.value(
          value: MockSubscriptionService(hasStravaEntitlement: hasStravaEntitlement),
        ),
      ],
      child: localizedTestApp(
        theme: materialAppTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async =>
                  onResult(await showReplaceComponentSheet(context, component: currentComponent)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> openSheet(WidgetTester tester) async {
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  group('showReplaceComponentSheet', () {
    testWidgets('defaults to "New" and returns a result with no existing component', (tester) async {
      ReplaceComponentResult? result;
      var completed = false;
      await tester.pumpWidget(harness(onResult: (r) {
        result = r;
        completed = true;
      }));
      await openSheet(tester);

      // New is the default mode: the component dropdown is not shown.
      expect(find.text('Replacement Component'), findsNothing);

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(completed, isTrue);
      expect(result, isNotNull);
      expect(result, isA<ReplaceComponentNewResult>());
    });

    testWidgets('"Existing" mode returns the selected uninstalled component', (tester) async {
      ReplaceComponentResult? result;
      await tester.pumpWidget(harness(onResult: (r) => result = r));
      await openSheet(tester);

      await tester.tap(find.text('Existing'));
      await tester.pumpAndSettle();
      expect(find.text('Replacement Component'), findsOneWidget);

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spare Fork').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result, isA<ReplaceComponentExistingResult>());
      expect((result as ReplaceComponentExistingResult).existingComponent.id, 'c2');
    });

    testWidgets('"Existing" mode blocks continue until a component is selected', (tester) async {
      ReplaceComponentResult? result;
      var completed = false;
      await tester.pumpWidget(harness(onResult: (r) {
        result = r;
        completed = true;
      }));
      await openSheet(tester);

      await tester.tap(find.text('Existing'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      // Validation fails, the sheet stays open and nothing is returned.
      expect(find.text('Please select a component'), findsOneWidget);
      expect(find.text('Continue'), findsOneWidget);
      expect(completed, isFalse);
      expect(result, isNull);
    });

    testWidgets('only offers uninstalled components of the same type', (tester) async {
      await tester.pumpWidget(harness(onResult: (_) {}));
      await openSheet(tester);

      await tester.tap(find.text('Existing'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();

      expect(find.text('Spare Fork'), findsWidgets);
      expect(find.text('Spare Chain'), findsNothing);
    });

    testWidgets('shows an empty state and disables continue when no same-type component is available', (tester) async {
      componentsMap = {
        currentComponent.id: currentComponent,
        spareChain.id: spareChain,
      };

      await tester.pumpWidget(harness(onResult: (_) {}));
      await openSheet(tester);

      await tester.tap(find.text('Existing'));
      await tester.pumpAndSettle();

      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
      expect(find.text('No uninstalled ${ComponentType.fork.label(englishL10n)} available'), findsOneWidget);
      final continueButton = tester.widget<ButtonStyleButton>(
        find.ancestor(of: find.text('Continue'), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)),
      );
      expect(continueButton.onPressed, isNull);
    });

    testWidgets('rejects a date that is not after the replaced component\'s last installation', (tester) async {
      // Last installation lies in the future, so the default replacement date
      // (now) is too early.
      final future = DateTime.now().add(const Duration(days: 5));
      currentComponent = currentComponent.copyWith(installations: [
        Installation(parent: 'b1', dateTimeUTC: future.toUtc(), dateTimeLocal: future),
      ]);
      componentsMap = {currentComponent.id: currentComponent, spareFork.id: spareFork};

      ReplaceComponentResult? result;
      await tester.pumpWidget(harness(onResult: (r) => result = r));
      await openSheet(tester);

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Must be after last installation'), findsOneWidget);
      expect(result, isNull);
    });

    testWidgets('rejects a date that is not after the selected component\'s last installation', (tester) async {
      // The replaced component allows the default date, but the picked one was
      // (de)installed later, so the swap would put the timeline out of order.
      final future = DateTime.now().add(const Duration(days: 5));
      spareFork = spareFork.copyWith(installations: [
        Installation(parent: null, dateTimeUTC: future.toUtc(), dateTimeLocal: future),
      ]);
      componentsMap = {currentComponent.id: currentComponent, spareFork.id: spareFork};

      ReplaceComponentResult? result;
      await tester.pumpWidget(harness(onResult: (r) => result = r));
      await openSheet(tester);

      // "New" mode only checks the replaced component, which is fine with now.
      await tester.tap(find.text('Existing'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spare Fork').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Must be after last installation'), findsOneWidget);
      expect(result, isNull);
    });

    testWidgets('keeps the selected component in the dropdown after it gets installed (no crash)', (tester) async {
      await tester.pumpWidget(harness(onResult: (_) {}));
      await openSheet(tester);

      await tester.tap(find.text('Existing'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spare Fork').last);
      await tester.pumpAndSettle();

      // Mirror the repository state right after the swap installs the chosen
      // component: it is no longer "uninstalled".
      final now = DateTime.now();
      componentsMap = {
        currentComponent.id: currentComponent,
        spareFork.id: spareFork.copyWith(installations: [
          Installation(parent: 'b1', dateTimeUTC: now.toUtc(), dateTimeLocal: now),
        ]),
        spareChain.id: spareChain,
      };

      // Force the sheet to rebuild against the mutated repository state.
      await tester.tap(find.text('New'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Existing'));
      await tester.pumpAndSettle();

      // Without keeping the selection in the item list, the dropdown asserts
      // "exactly one item with value <id>" and throws here.
      expect(tester.takeException(), isNull);
      expect(find.text('Spare Fork'), findsWidgets);
    });

    testWidgets('opens the replacement menu with Strava stats (no crash)', (tester) async {
      await tester.pumpWidget(harness(onResult: (_) {}, hasStravaEntitlement: true));
      await openSheet(tester);

      await tester.tap(find.text('Existing'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Spare Fork'), findsWidgets);
    });

    group('without the installation timeline', () {
      setUp(() => appSettings.enableInstallationTimeline = false);

      testWidgets('hides the date and suggests the timeline', (tester) async {
        await tester.pumpWidget(harness(onResult: (_) {}));
        await openSheet(tester);

        expect(find.text('Replacement Date'), findsNothing);
        expect(find.text('Track installation history'), findsOneWidget);
      });

      testWidgets('activating the timeline reveals the date in place', (tester) async {
        await tester.pumpWidget(harness(onResult: (_) {}));
        await openSheet(tester);

        await tester.tap(find.text('Activate Timeline'));
        await tester.pumpAndSettle();

        expect(appSettings.enableInstallationTimeline, isTrue);
        expect(find.text('Track installation history'), findsNothing);
        expect(find.text('Replacement Date'), findsOneWidget);
      });

      testWidgets('"Learn more" opens the timeline explainer, whose "On" reveals the date', (tester) async {
        await tester.pumpWidget(harness(onResult: (_) {}));
        await openSheet(tester);

        await tester.tap(find.byTooltip('Learn more'));
        await tester.pumpAndSettle();
        expect(find.text('Example timeline'), findsOneWidget);

        await tester.tap(find.text('On'));
        await tester.pumpAndSettle();

        expect(appSettings.enableInstallationTimeline, isTrue);
        expect(find.text('Replacement Date'), findsOneWidget);
      });

      testWidgets('shows the date for a component that already has a history', (tester) async {
        final past = DateTime.now().subtract(const Duration(days: 5));
        currentComponent = currentComponent.copyWith(installations: [
          Installation(parent: 'b1', dateTimeUTC: past.toUtc(), dateTimeLocal: past),
        ]);
        componentsMap = {currentComponent.id: currentComponent};

        await tester.pumpWidget(harness(onResult: (_) {}));
        await openSheet(tester);

        expect(find.text('Replacement Date'), findsOneWidget);
        expect(find.text('Track installation history'), findsNothing);
      });
    });
  });
}
