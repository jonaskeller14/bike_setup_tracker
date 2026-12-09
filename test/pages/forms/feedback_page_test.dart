import 'dart:io';

import 'package:bike_setup_tracker/database/app_database.dart';
import 'package:bike_setup_tracker/l10n/l10n.dart';
import 'package:bike_setup_tracker/models/adjustment/adjustment.dart';
import 'package:bike_setup_tracker/models/app_settings.dart';
import 'package:bike_setup_tracker/models/bike.dart';
import 'package:bike_setup_tracker/models/component/component.dart';
import 'package:bike_setup_tracker/models/component/installation.dart';
import 'package:bike_setup_tracker/models/feedback/feedback_comparison.dart';
import 'package:bike_setup_tracker/models/feedback/ride_feedback.dart';
import 'package:bike_setup_tracker/models/feedback/test_session.dart';
import 'package:bike_setup_tracker/models/feedback/test_session_method.dart';
import 'package:bike_setup_tracker/models/setup.dart';
import 'package:bike_setup_tracker/models/strava/strava_activity.dart';
import 'package:bike_setup_tracker/pages/forms/feedback_page.dart';
import 'package:bike_setup_tracker/repositories/app_repository.dart';
import 'package:bike_setup_tracker/theme.dart';
import 'package:bike_setup_tracker/widgets/feedback/feedback_comparison_field.dart';
import 'package:bike_setup_tracker/widgets/feedback/feedback_outcome_selector.dart';
import 'package:bike_setup_tracker/widgets/items/card_header_tile.dart';
import 'package:bike_setup_tracker/widgets/lists/adjustment_compact_display/adjustment_compact_display_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../goldens/support/localized_test_app.dart';

const _bikeId = 'bike';
const _reboundId = 'rebound';

/// Add mode keeps a location spinner running, so pumpAndSettle never returns.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');

  late AppDatabase database;
  late AppRepository appRepository;
  late AppSettings appSettings;
  Object? result;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      pathProviderChannel,
      (call) async => Directory.systemTemp.path,
    );
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      pathProviderChannel,
      null,
    );
  });

  Setup setup(String id, int day, int rebound, {String? name}) {
    final local = DateTime(2026, 5, day, 10);
    return Setup(
      id: id,
      name: name ?? id.toUpperCase(),
      datetime: local.toUtc(),
      datetimeLocal: local,
      tags: const {},
      bike: _bikeId,
      person: null,
      bikeAdjustmentValues: {_reboundId: StepValue(rebound)},
      personAdjustmentValues: const {},
    );
  }

  RideFeedback feedback({
    String id = 'f',
    required int day,
    required String setupId,
    Set<FeedbackComparison> comparisons = const {},
  }) {
    final local = DateTime(2026, 5, day, 12);
    return RideFeedback(
      id: id,
      bike: _bikeId,
      setupId: setupId,
      dateTimeUTC: local.toUtc(),
      dateTimeLocal: local,
      comparisons: comparisons,
    );
  }

  /// S1 (May 1) → S2 (May 2, rebound +2, with a feedback) → S3 (May 3).
  Future<void> seed(
    WidgetTester tester, {
    String? longName,
    String? stravaGear,
    List<RideFeedback> extraFeedbacks = const [],
  }) async {
    await tester.runAsync(() async {
      database = AppDatabase.memory();
      appRepository = AppRepository(database);
      appSettings = AppSettings()..showOnboarding = false;
      await appRepository.addBikes([
        Bike(id: _bikeId, name: longName ?? 'Test Bike', person: null, stravaGear: stravaGear),
      ]);
      await appRepository.addComponents([
        Component(
          id: 'fork',
          name: longName ?? 'Fork',
          componentType: ComponentType.fork,
          installations: [Installation.sinceBeginning(parent: _bikeId)],
          adjustments: [
            StepAdjustment(
              id: _reboundId,
              name: longName ?? 'Rebound',
              notes: '',
              unit: AdjustmentUnit.fromLegacy('clicks'),
              min: 0,
              max: 20,
              step: 1,
              visualization: StepAdjustmentVisualization.slider,
            ),
          ],
        ),
      ]);
      await appRepository.addSetups([
        setup('s1', 1, 5, name: longName),
        setup('s2', 2, 7, name: longName),
        setup('s3', 3, 7, name: longName),
      ]);
      final feedbacks = [
        feedback(id: 'f2', day: 2, setupId: 's2'),
        ...extraFeedbacks,
      ];
      await appRepository.addFeedbacks(feedbacks);
      for (var attempt = 0; attempt < 100; attempt++) {
        if (appRepository.setups.length == 3 && appRepository.feedbacks.length == feedbacks.length) break;
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    addTearDown(() async {
      await tester.runAsync(() async {
        // Closing the database right after dispose() races its fire-and-forget
        // subscription cancellation and can hang; wait for cancellation first.
        await appRepository.disposeAndAwaitCancellation();
        appSettings.dispose();
        await database.close();
      });
    });
  }

  Future<void> openForm(
    WidgetTester tester,
    FeedbackPage Function() page, {
    ThemeData? theme,
    double width = 800,
  }) async {
    tester.view.physicalSize = Size(width, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    result = null;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: appSettings),
          ChangeNotifierProvider.value(value: appRepository),
        ],
        child: localizedTestApp(
          theme: theme ?? materialAppTheme,
          builder: (context, child) =>
              MediaQuery(data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true), child: child!),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  result = await Navigator.push(context, MaterialPageRoute<RideFeedback>(builder: (_) => page())),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);
  }

  FeedbackPage addOnMay(int day, {String? heroTag}) {
    final local = DateTime(2026, 5, day, 12);
    return FeedbackPage.add(
      initialBike: appRepository.bikes[_bikeId],
      initialDateTimeUtc: local.toUtc(),
      initialDateTimeLocal: local,
      heroTag: heroTag,
    );
  }

  Future<void> tapChip(WidgetTester tester, Finder chip) async {
    await tester.ensureVisible(chip);
    await tester.tap(chip);
    await settle(tester);
  }

  Finder overallChip(String label) => find.descendant(
    of: find.descendant(of: find.byType(FeedbackComparisonField), matching: find.byType(FeedbackOutcomeSelector)).first,
    matching: find.byTooltip(label),
  );

  /// Whether the face labelled [label] that [face] finds is the selected one.
  bool isFaceSelected(WidgetTester tester, Finder face, String label) {
    final button = tester.widget<SegmentedButton<int>>(
      find.ancestor(of: face, matching: find.byType(SegmentedButton<int>)).first,
    );
    return button.selected.contains(button.segments.firstWhere((s) => s.tooltip == label).value);
  }

  Finder referenceField(Finder card) => find.descendant(of: card, matching: find.byType(CardHeaderTile)).first;

  String? referenceName(WidgetTester tester, Finder card) =>
      tester.widgetList<Text>(find.descendant(of: referenceField(card), matching: find.byType(Text))).first.data;

  /// Whether the header of [card] shows its reference as changed.
  bool referenceHighlighted(WidgetTester tester, Finder card) {
    final header = referenceField(card);
    return tester.widget<CardHeaderTile>(header).color ==
        Theme.of(tester.element(header)).extension<ValueHighlightColors>()!.changedFill;
  }

  Future<RideFeedback?> save(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.check));
    await settle(tester);
    return result as RideFeedback?;
  }

  group('FeedbackPage add', () {
    testWidgets('saves the comparison and the notes', (tester) async {
      await seed(tester);
      await openForm(tester, () => addOnMay(3));

      expect(find.text('S3'), findsOneWidget, reason: 'rated setup');
      expect(
        referenceName(tester, find.byType(FeedbackComparisonField).last),
        'S2',
      );
      expect(find.text('No values changed'), findsOneWidget);
      expect(find.byType(FilterChip), findsNothing, reason: 'no issue chips');

      await tapChip(tester, overallChip('Slightly better'));
      await tester.enterText(find.widgetWithText(TextFormField, 'Notes (optional)'), '  dusty  ');
      await settle(tester);

      final saved = (await save(tester))!;
      expect(saved.setupId, 's3');
      expect(saved.bike, _bikeId);
      expect(saved.notes, 'dusty');
      expect(saved.comparisons, {const FeedbackComparison(referenceSetupId: 's2', outcome: 1)});
    });

    testWidgets('asks what stood out in the notes', (tester) async {
      await seed(tester);
      await openForm(tester, () => addOnMay(3));

      expect(find.text('ANYTHING STAND OUT?'), findsOneWidget);
      final notes = find.widgetWithText(TextFormField, 'Notes (optional)');
      await tester.ensureVisible(notes);
      await tester.tap(notes);
      await settle(tester);

      expect(find.text(englishL10n.feedbackNotesHint), findsOneWidget);
    });

    testWidgets('shows the changed values since the reference', (tester) async {
      await seed(tester);
      await openForm(tester, () => addOnMay(2));

      expect(find.byType(AdjustmentCompactDisplayList), findsOneWidget);
      expect(find.bySemanticsLabel('Rebound, changed from 5 to 7 clicks'), findsOneWidget);
      expect(find.text('No values changed'), findsNothing);
    });

    testWidgets('tapping the selected outcome clears it', (tester) async {
      await seed(tester);
      await openForm(tester, () => addOnMay(3));

      await tapChip(tester, overallChip('Worse'));
      await tapChip(tester, overallChip('Worse'));

      expect((await save(tester))!.comparisons, isEmpty);
    });

    testWidgets('says when a new time rates another setup', (tester) async {
      await seed(tester);
      await openForm(tester, () => addOnMay(3));
      expect(find.text('S3'), findsOneWidget);

      final timeChip = find.widgetWithText(ActionChip, '12:00');
      await tester.ensureVisible(timeChip);
      await tester.tap(timeChip);
      await settle(tester);
      await tester.tap(find.byTooltip('Switch to text input mode'));
      await settle(tester);
      final fields = find.descendant(of: find.byType(TimePickerDialog), matching: find.byType(TextField));
      await tester.enterText(fields.first, '09');
      await tester.enterText(fields.last, '00');
      await tester.tap(find.text('OK'));
      await settle(tester);

      expect(find.text("Now rating 'S2'."), findsOneWidget);
      expect(find.text('S2'), findsOneWidget, reason: 'rated setup card');
    });

    testWidgets('changing the reference saves the answer against the new one', (tester) async {
      await seed(tester);
      await openForm(tester, () => addOnMay(3));
      await tapChip(tester, overallChip('Same'));

      await tester.tap(referenceField(find.byType(FeedbackComparisonField).last));
      await settle(tester);
      await tester.tap(find.text('S1').last);
      await settle(tester);

      expect(find.byType(AdjustmentCompactDisplayList), findsOneWidget);
      expect((await save(tester))!.comparisons, {
        const FeedbackComparison(referenceSetupId: 's1', outcome: 0),
      });
    });

    testWidgets('the rated setup card flies in but not back out', (tester) async {
      await seed(tester);
      await openForm(tester, () => addOnMay(3, heroTag: 'tile'));
      bool heroEnabled() =>
          tester.widget<HeroMode>(find.ancestor(of: find.byType(Hero), matching: find.byType(HeroMode)).first).enabled;

      expect(find.byType(Hero), findsOneWidget);
      expect(heroEnabled(), isTrue);

      await tester.pageBack();
      await tester.pump();

      expect(heroEnabled(), isFalse);
      await settle(tester);
      expect(find.byType(FeedbackPage), findsNothing);
    });

    testWidgets('the card header flies in from a smaller tile header without overflowing', (tester) async {
      await seed(tester);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: appSettings),
            ChangeNotifierProvider.value(value: appRepository),
          ],
          child: localizedTestApp(
            theme: materialAppTheme,
            home: Builder(
              builder: (context) => Scaffold(
                body: Column(
                  children: [
                    const Hero(
                      tag: 'tile',
                      child: SizedBox(width: 200, height: 24, child: Text('tile')),
                    ),
                    TextButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<RideFeedback>(builder: (_) => addOnMay(3, heroTag: 'tile')),
                      ),
                      child: const Text('open'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      for (var frame = 0; frame < 12; frame++) {
        await tester.pump(const Duration(milliseconds: 30));
        expect(tester.takeException(), isNull, reason: 'frame $frame');
      }
      await settle(tester);
      expect(find.byType(FeedbackPage), findsOneWidget);
    });

    testWidgets('prefills the bike, the time and the Strava link from an activity', (tester) async {
      await seed(tester, stravaGear: 'gear_1');
      final start = DateTime(2026, 5, 3, 14);
      final activity = StravaActivity(
        id: 77,
        name: 'Afternoon ride',
        athlete: 1,
        sportType: SportType.Ride,
        startDate: start.toUtc(),
        startDateLocal: start,
        gearId: 'gear_1',
        startLat: null,
        startLon: null,
        distance: null,
        totalElevationGain: null,
        movingTime: Duration.zero,
        elapsedTime: Duration.zero,
      );
      await openForm(
        tester,
        () => FeedbackPage.addFromStravaActivity(
          context: tester.element(find.byType(MaterialApp)),
          stravaActivity: activity,
        ),
      );

      expect(find.text('S3'), findsOneWidget, reason: 'rated setup');

      final saved = (await save(tester))!;
      expect(saved.bike, _bikeId);
      expect(saved.setupId, 's3');
      expect(saved.stravaActivityId, 77);
      expect(saved.dateTimeLocal, start);
      expect(saved.dateTimeUTC, start.toUtc());
      expect(saved.position, isNull);
    });

    testWidgets('hides the comparison when no earlier setup exists', (tester) async {
      await seed(tester);
      await openForm(tester, () => addOnMay(1));

      expect(find.text('S1'), findsOneWidget);
      expect(find.byType(FeedbackComparisonField), findsNothing);
      expect((await save(tester))!.setupId, 's1');
    });

    testWidgets('blocks saving when no setup precedes the time', (tester) async {
      await seed(tester);
      final local = DateTime(2026, 4, 1, 12);
      await openForm(
        tester,
        () => FeedbackPage.add(
          initialBike: appRepository.bikes[_bikeId],
          initialDateTimeUtc: local.toUtc(),
          initialDateTimeLocal: local,
        ),
      );

      expect(find.textContaining('No setup at this time'), findsOneWidget);
      expect(find.byType(FeedbackComparisonField), findsNothing);

      await tester.tap(find.byIcon(Icons.check));
      await tester.pump();

      expect(find.textContaining('No setup exists before this date/time'), findsOneWidget);
      expect(find.byType(FeedbackPage), findsOneWidget);
      await settle(tester);
      expect(result, isNull);
    });

    testWidgets('explains that a setup is needed when the bike has none', (tester) async {
      await seed(tester);
      await tester.runAsync(() async {
        await appRepository.addBikes([Bike(id: 'empty', name: 'Empty Bike', person: null)]);
        for (var attempt = 0; attempt < 100 && !appRepository.bikes.containsKey('empty'); attempt++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      await openForm(tester, () => FeedbackPage.add(initialBike: appRepository.bikes['empty']));

      expect(find.text('No setups yet'), findsOneWidget);
      expect(find.textContaining("Record Empty Bike's setup first"), findsOneWidget);
      expect(find.textContaining('No setup at this time'), findsNothing);
      expect(find.byType(FeedbackComparisonField), findsNothing);
    });
  });

  testWidgets('outside a test session, only stored comparisons get extra cards', (tester) async {
    await seed(
      tester,
      extraFeedbacks: [
        feedback(
          id: 'f3',
          day: 3,
          setupId: 's3',
          comparisons: {
            const FeedbackComparison(referenceSetupId: 's2', outcome: 1),
            const FeedbackComparison(referenceSetupId: 's1', outcome: -2),
          },
        ),
      ],
    );
    await openForm(tester, () => addOnMay(3));
    expect(find.byType(FeedbackComparisonField), findsOneWidget);
    expect(find.text('Compare with another run'), findsNothing);

    await tester.pageBack();
    await settle(tester);
    await openForm(tester, () => FeedbackPage.edit(feedback: appRepository.feedbacks['f3']!));
    expect(find.byType(FeedbackComparisonField), findsNWidgets(2));
    expect(find.byTooltip('Remove comparison'), findsOneWidget, reason: 'only the extra card');
    expect(find.text('Compare with another run'), findsNothing);
  });

  group('FeedbackPage edit', () {
    // The last one is out of range, so the form doesn't show it.
    final storedComparisons = {
      const FeedbackComparison(referenceSetupId: 's2', outcome: 2),
      const FeedbackComparison(referenceSetupId: 's1', outcome: 1),
      const FeedbackComparison(referenceSetupId: 's0', outcome: 7),
    };
    RideFeedback stored({String setupId = 's3'}) =>
        feedback(id: 'f3', day: 3, setupId: setupId, comparisons: storedComparisons);

    testWidgets('shows the stored answers and saves them unchanged', (tester) async {
      await seed(tester, extraFeedbacks: [stored()]);
      await openForm(tester, () => FeedbackPage.edit(feedback: appRepository.feedbacks['f3']!));

      expect(isFaceSelected(tester, overallChip('Better'), 'Better'), isTrue);
      expect(find.byType(FeedbackComparisonField), findsNWidgets(2));
      expect(tester.widget<PopScope>(find.byType(PopScope)).canPop, isTrue);

      final saved = (await save(tester))!;
      expect(saved.id, 'f3');
      expect(saved.comparisons, storedComparisons);
    });

    testWidgets('keeps answers the form does not show when others change', (tester) async {
      await seed(tester, extraFeedbacks: [stored()]);
      await openForm(tester, () => FeedbackPage.edit(feedback: appRepository.feedbacks['f3']!));

      await tapChip(tester, overallChip('Slightly worse'));
      expect(tester.widget<PopScope>(find.byType(PopScope)).canPop, isFalse);

      final saved = (await save(tester))!;
      expect(saved.comparisons, {
        const FeedbackComparison(referenceSetupId: 's2', outcome: -1),
        ...storedComparisons.where((c) => c.referenceSetupId != 's2'),
      });
    });

    testWidgets('highlights a changed reference only in edit mode', (tester) async {
      await seed(
        tester,
        extraFeedbacks: [
          feedback(
            id: 'f3',
            day: 3,
            setupId: 's3',
            comparisons: {const FeedbackComparison(referenceSetupId: 's2', outcome: 1)},
          ),
        ],
      );
      await openForm(tester, () => FeedbackPage.edit(feedback: appRepository.feedbacks['f3']!));
      bool filled() => referenceHighlighted(tester, find.byType(FeedbackComparisonField).first);
      expect(filled(), isFalse);

      await tester.tap(referenceField(find.byType(FeedbackComparisonField).first));
      await settle(tester);
      await tester.tap(find.text('S1').last);
      await settle(tester);

      expect(referenceName(tester, find.byType(FeedbackComparisonField).first), 'S1');
      expect(filled(), isTrue);
    });

    testWidgets('highlights a reference picked where nothing was stored', (tester) async {
      await seed(tester, extraFeedbacks: [feedback(id: 'f3', day: 3, setupId: 's3')]);
      await openForm(tester, () => FeedbackPage.edit(feedback: appRepository.feedbacks['f3']!));
      bool filled() => referenceHighlighted(tester, find.byType(FeedbackComparisonField).first);
      expect(filled(), isFalse);

      await tester.tap(referenceField(find.byType(FeedbackComparisonField).first));
      await settle(tester);
      await tester.tap(find.text('S1').last);
      await settle(tester);

      expect(filled(), isTrue);
    });

    testWidgets('shows the drift warning and relinks to the resolved setup', (tester) async {
      await seed(tester, extraFeedbacks: [stored(setupId: 's1')]);
      await openForm(tester, () => FeedbackPage.edit(feedback: appRepository.feedbacks['f3']!));

      expect(find.text('Setup link changed'), findsOneWidget);
      await tester.tap(find.text('Relink'));
      await settle(tester);
      expect(find.text('Setup link changed'), findsNothing);

      expect((await save(tester))!.setupId, 's3');
    });
  });

  group('run debrief of a test session', () {
    /// S1, S2 and S3 are the runs of one session.
    Future<void> seedSession(
      WidgetTester tester, {
      List<RideFeedback> extraFeedbacks = const [],
      TestSessionMethod? method,
    }) async {
      await seed(tester, extraFeedbacks: extraFeedbacks);
      await tester.runAsync(() async {
        final started = DateTime(2026, 4, 30);
        await appRepository.addTestSessions([
          TestSession(
            id: 'ts',
            bike: _bikeId,
            method: method,
            adjustmentIds: const [_reboundId],
            startedAtUTC: started.toUtc(),
            startedAtLocal: started,
          ),
        ]);
        await appRepository.editSetups([
          for (final id in ['s1', 's2', 's3']) appRepository.setups[id]!.copyWith(testSessionId: 'ts'),
        ]);
        for (var attempt = 0; attempt < 100; attempt++) {
          if (appRepository.testSessions.isNotEmpty && appRepository.setups['s3']!.testSessionId == 'ts') break;
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      await tester.pump();
    }

    testWidgets("a run's feedback keeps its run when the time moves outside it", (tester) async {
      await seedSession(tester);
      final local = DateTime(2026, 5, 3, 12);
      await openForm(
        tester,
        () => FeedbackPage.add(
          initialBike: appRepository.bikes[_bikeId],
          initialDateTimeUtc: local.toUtc(),
          initialDateTimeLocal: local,
          run: appRepository.setups['s3'],
        ),
      );

      final timeChip = find.widgetWithText(ActionChip, '12:00');
      await tester.ensureVisible(timeChip);
      await tester.tap(timeChip);
      await settle(tester);
      await tester.tap(find.byTooltip('Switch to text input mode'));
      await settle(tester);
      final fields = find.descendant(of: find.byType(TimePickerDialog), matching: find.byType(TextField));
      await tester.enterText(fields.first, '09');
      await tester.enterText(fields.last, '00');
      await tester.tap(find.text('OK'));
      await settle(tester);

      expect(find.text("This feedback rates 'S3', so pick a time while it was active."), findsOneWidget);
      expect(find.widgetWithText(ActionChip, '12:00'), findsOneWidget, reason: 'the time stays');
      expect(find.text('S3'), findsOneWidget, reason: 'rated setup card');
    });

    testWidgets('compares a run with the previous run and asks nothing else', (tester) async {
      await seedSession(tester);
      await openForm(tester, () => addOnMay(3));

      expect(find.text('ANYTHING STAND OUT?'), findsOneWidget);
      expect(find.byType(FeedbackComparisonField), findsOneWidget);
      expect(
        referenceName(tester, find.byType(FeedbackComparisonField).last),
        'S2',
        reason: 'the previous run',
      );

      await tapChip(tester, overallChip('Better'));

      expect((await save(tester))!.comparisons, {const FeedbackComparison(referenceSetupId: 's2', outcome: 2)});
    });

    testWidgets('compares with the run the strategy asks for', (tester) async {
      await seedSession(
        tester,
        method: const PatternSearch(),
        extraFeedbacks: [
          feedback(
            id: 'f2b',
            day: 2,
            setupId: 's2',
            comparisons: {const FeedbackComparison(referenceSetupId: 's1', outcome: -2)},
          ),
        ],
      );
      await openForm(tester, () => addOnMay(3));

      expect(
        referenceName(tester, find.byType(FeedbackComparisonField).last),
        'S1',
        reason: 'S2 lost against S1, so Fine-tune compares the next run with S1, not with the previous run',
      );
    });

    Finder inCard(int index, Finder finder) =>
        find.descendant(of: find.byType(FeedbackComparisonField).at(index), matching: finder);

    testWidgets('compares with another run in a card of its own', (tester) async {
      await seedSession(tester);
      await openForm(tester, () => addOnMay(3));

      await tapChip(tester, find.text('Compare with another run'));
      expect(find.byType(FeedbackComparisonField), findsNWidgets(2));
      expect(referenceName(tester, find.byType(FeedbackComparisonField).at(1)), 'S1', reason: 'the next run not compared yet');
      expect(find.text('Compare with another run'), findsNothing, reason: 'every other run is used');
      expect(inCard(1, find.byType(AdjustmentCompactDisplayList)), findsNothing, reason: 'its changes start collapsed');

      await tapChip(tester, inCard(1, find.byTooltip('Slightly worse')).first);

      final saved = (await save(tester))!;
      expect(saved.comparisons, {const FeedbackComparison(referenceSetupId: 's1', outcome: -1)});
    });

    testWidgets("a card's reference sheet disables the references of the other cards", (tester) async {
      await seedSession(tester);
      await openForm(tester, () => addOnMay(3));
      await tapChip(tester, find.text('Compare with another run'));

      await tester.tap(referenceField(find.byType(FeedbackComparisonField).at(0)));
      await settle(tester);

      bool enabled(String id) => tester.widget<InkWell>(find.descendant(of: find.byKey(Key('pick-setup-option-$id')), matching: find.byType(InkWell))).onTap != null;
      expect({'s3': enabled('s3'), 's2': enabled('s2'), 's1': enabled('s1')}, {'s3': false, 's2': true, 's1': false});
      expect(find.descendant(of: find.byKey(const Key('pick-setup-option-s3')), matching: find.text('Rated')), findsOneWidget);
    });

    testWidgets('editing keeps the answers against other runs, and removing one drops it', (tester) async {
      final stored = feedback(
        id: 'fr',
        day: 3,
        setupId: 's3',
        comparisons: {
          const FeedbackComparison(referenceSetupId: 's2', outcome: 1),
          const FeedbackComparison(referenceSetupId: 's1', outcome: 2),
        },
      );
      await seedSession(tester, extraFeedbacks: [stored]);
      await openForm(tester, () => FeedbackPage.edit(feedback: appRepository.feedbacks['fr']!));

      expect(find.byType(FeedbackComparisonField), findsNWidgets(2));
      expect(referenceName(tester, find.byType(FeedbackComparisonField).at(1)), 'S1');
      expect(tester.widget<PopScope>(find.byType(PopScope)).canPop, isTrue);

      await tapChip(tester, find.byTooltip('Remove comparison'));

      final saved = (await save(tester))!;
      expect(saved.comparisons, {const FeedbackComparison(referenceSetupId: 's2', outcome: 1)});
    });

    testWidgets('the first run has nothing to compare, so only the notes stay', (tester) async {
      await seedSession(tester);
      await openForm(tester, () => addOnMay(1));

      expect(find.byType(FeedbackComparisonField), findsNothing);
      expect(find.text('ANYTHING STAND OUT?'), findsOneWidget);
    });
  });

  for (final (label, theme) in [('light', materialAppTheme), ('dark', materialAppDarkTheme)]) {
    testWidgets('long names fit a narrow screen ($label)', (tester) async {
      await seed(tester, longName: 'Very long setup name that keeps going ' * 4);
      await openForm(tester, () => addOnMay(3), theme: theme, width: 320);

      expect(find.byType(FeedbackComparisonField), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
