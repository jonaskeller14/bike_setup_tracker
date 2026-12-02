import 'package:collection/collection.dart';

import '../../models/setup.dart';
import '../feedback_ranking_service.dart';
import 'knob_effect_model.dart';
import 'session_progress.dart';
import 'strategy_knob.dart';
import 'suggestion_result.dart';
import 'test_session_strategy.dart';

/// "Explore": run 1 is the baseline, then every run moves all knobs by a
/// large step in a two-level Hadamard pattern, so each knob's main effect can
/// be told apart in about one run per knob. Then it rides the estimated best
/// and confirms the best run (A-B-A).
///
/// The pattern is positional: run n + 1 is pattern row n, whatever was set.
/// The effects come from the values actually ridden, so deviations count.
/// The pattern spans every knob of the session, so knobs lock only once it is
/// ridden ([locksAllowed]), and a lock holds the value it was set at, that of
/// the latest run, from then on.
class OrthogonalArrayStrategy extends TestSessionStrategy {
  /// The pattern's step, as a share of a knob's range.
  static const double stepShare = 0.25;

  /// The step of a knob without a finite range, in units.
  static const double stepUnits = 4;

  /// Smaller estimated effects (log-odds per step) leave a knob at the baseline.
  static const double minEffect = 0.15;

  const OrthogonalArrayStrategy();

  @override
  SuggestionResult propose(TestSessionHistory history) {
    if (TestSessionStrategy.waiting(history) case final result?) return result;
    final (knobs: sessionKnobs, :result) = TestSessionStrategy.sessionKnobs(history);
    if (result != null) return result;

    final knobs = sessionKnobs.all;
    final runs = history.runs;
    final positions = TestSessionStrategy.positions(history, knobs);
    final baseline = runs.first;
    final base = positions[baseline.id] ?? positions[runs.last.id]!;
    final steps = [
      for (final knob in knobs)
        _atLeast(
          knob.stepOf(stepShare, fallbackUnits: stepUnits),
          TestSessionStrategy.minNoticeableStep(knob, history),
        ),
    ];
    final design = patternRows(knobs.length);

    List<double> row(List<int> signs) => sessionKnobs.pin([
      for (var k = 0; k < knobs.length; k++) _level(knobs[k], base[k], steps[k], signs[k]),
    ]);

    final done = runs.length - 1;
    if (done < design.length) {
      final target = row(design[done]);
      return Proposal(
        baseSetupId: baseline.id,
        values: sessionKnobs.movableValuesAt(target),
        referenceSetupId: runs.last.id,
        rationale: SuggestionNote(SuggestionNoteKind.patternStep, [
          TextArg('${done + 1}'),
          TextArg('${design.length}'),
          TestSessionStrategy.describeMove(knobs, base, target),
          SetupArg(baseline.name),
        ]),
      );
    }

    bool ridden(List<double> position, Iterable<Setup> among) => among.any(
      (run) => positions[run.id] != null && TestSessionStrategy.samePosition(knobs, positions[run.id]!, position),
    );

    if (done == design.length) {
      final model = KnobEffectModel.fit(
        knobs: knobs,
        history: history,
        scales: {for (var k = 0; k < knobs.length; k++) knobs[k].id: steps[k]},
      );
      final estimate = row([
        for (final knob in knobs)
          switch (model.effects[knob.id]!) {
            final effect when effect > minEffect => 1,
            final effect when effect < -minEffect => -1,
            _ => 0,
          },
      ]);
      // An estimate that was ridden already (the baseline, when nothing made a
      // clear difference) goes straight to the confirmation.
      if (!ridden(estimate, runs)) {
        return Proposal(
          baseSetupId: baseline.id,
          values: sessionKnobs.movableValuesAt(estimate),
          referenceSetupId: runs.last.id,
          rationale: SuggestionNote(SuggestionNoteKind.estimatedBest, [
            TestSessionStrategy.describeMove(knobs, base, estimate),
            SetupArg(baseline.name),
          ]),
        );
      }
    }

    // The confirmation is the first run that repeats an earlier one after the
    // pattern; the estimate never repeats one.
    final best = _best(history, positions, sessionKnobs);
    final after = runs.skip(design.length + 1).toList();
    final confirmIndex = after.indexWhere(
      (run) => positions[run.id] != null && ridden(positions[run.id]!, runs.takeWhile((earlier) => earlier != run)),
    );
    if (confirmIndex >= 0) {
      final confirm = after[confirmIndex];
      final index = runs.indexOf(confirm);
      final original = runs
          .take(index)
          .lastWhere(
            (run) => TestSessionStrategy.samePosition(knobs, positions[run.id] ?? const [], positions[confirm.id]!),
          );
      return Converged(
        bestSetupId: best.id,
        drift: TestSessionStrategy.drifted(
          history,
          repeatId: confirm.id,
          originalId: original.id,
          previousId: runs[index - 1].id,
        ),
      );
    }

    // Riding the best right after itself says nothing, so then the baseline, or
    // the first run that holds the locks when the baseline can't be ridden again.
    bool holdsLocks(Setup run) => positions[run.id] == null || sessionKnobs.holdsLocks(positions[run.id]!);
    final repeat = best.id == runs.last.id
        ? runs.firstWhere((run) => run.id != best.id && holdsLocks(run), orElse: () => baseline)
        : best;
    return Proposal(
      baseSetupId: repeat.id,
      values: sessionKnobs.movableValuesAt(positions[repeat.id] ?? base),
      referenceSetupId: runs.last.id,
      rationale: SuggestionNote(SuggestionNoteKind.rideAgainConfirm, [SetupArg(repeat.name)]),
    );
  }

  @override
  SessionProgress? estimate(TestSessionHistory history) {
    final ridden = history.runs.length;
    return switch (propose(history)) {
      final NoSuggestion result => TestSessionStrategy.settledOr(history, result),
      Converged() => SessionProgress.exact(ridden: ridden, left: 0),
      Proposal(rationale: SuggestionNote(kind: SuggestionNoteKind.patternStep)) => _duringPattern(history),
      // Then the confirmation.
      Proposal(rationale: SuggestionNote(kind: SuggestionNoteKind.estimatedBest)) => SessionProgress.exact(
        ridden: ridden,
        left: 2,
      ),
      Proposal(rationale: SuggestionNote(kind: SuggestionNoteKind.rideAgainConfirm)) => SessionProgress.exact(
        ridden: ridden,
        left: 1,
        confirming: true,
      ),
      _ => null,
    };
  }

  /// Only once the pattern is ridden: a lock during it would leave its rows
  /// without the knob's step.
  @override
  bool locksAllowed(TestSessionHistory history) {
    if (history.runs.isEmpty) return false;
    final knobs = TestSessionStrategy.sessionKnobs(history).knobs.all.length;
    return history.runs.length - 1 >= patternRows(knobs).length;
  }

  /// The baseline: the pattern and the estimate move from it, so a lock never
  /// keeps the confirmation from riding it again.
  @override
  String? lockBaseId(TestSessionHistory history) => history.runs.firstOrNull?.id;

  /// The rest of the pattern and the confirmation, plus the estimated best
  /// unless it turns out to be a run already ridden. With one knob it always
  /// is: the pattern rides both directions.
  static SessionProgress _duringPattern(TestSessionHistory history) {
    final knobs = TestSessionStrategy.sessionKnobs(history).knobs.all.length;
    final left = patternRows(knobs).length - (history.runs.length - 1) + 1;
    return SessionProgress(ridden: history.runs.length, left: left, maxLeft: knobs == 1 ? left : left + 1);
  }

  static double _atLeast(double value, double minimum) => value < minimum ? minimum : value;

  /// A step up or down from [base]; a discrete knob's "up" is the next option
  /// (or the previous one at the end), its "down" is [base].
  static double _level(StrategyKnob knob, double base, double step, int sign) {
    if (sign == 0) return base;
    if (knob.isDiscrete) {
      if (sign < 0) return base;
      return base + knob.unit <= knob.max ? base + knob.unit : base - knob.unit;
    }
    return knob.snap(base + sign * step);
  }

  /// Signs (±1) per run and knob: columns of a Sylvester Hadamard matrix of
  /// the smallest power-of-two order that fits [knobs], balanced columns
  /// first and the all-plus column last.
  static List<List<int>> patternRows(int knobs) {
    var order = 2;
    while (order < knobs) {
      order *= 2;
    }
    final columns = [for (var c = 1; c < order; c++) c, 0].take(knobs).toList();
    int sign(int row, int column) => _bitCount(row & column).isEven ? 1 : -1;
    return [
      for (var row = 0; row < order; row++) [for (final column in columns) sign(row, column)],
    ];
  }

  static int _bitCount(int value) {
    var count = 0;
    for (var v = value; v != 0; v >>= 1) {
      count += v & 1;
    }
    return count;
  }

  /// The best run of the session by Bradley-Terry that holds the locks, so it
  /// can be ridden again; a repeat counts as the run it repeats.
  static Setup _best(TestSessionHistory history, Map<String, List<double>?> positions, SessionKnobs sessionKnobs) {
    final knobs = sessionKnobs.all;
    String originalOf(String id) {
      final position = positions[id];
      if (position == null) return id;
      return history.runs
              .firstWhereOrNull(
                (run) =>
                    positions[run.id] != null && TestSessionStrategy.samePosition(knobs, positions[run.id]!, position),
              )
              ?.id ??
          id;
    }

    final runIds = {for (final run in history.runs) run.id};
    final games = [
      for (final comparison in history.comparisons)
        if (runIds.contains(comparison.ratedId) && runIds.contains(comparison.referenceId))
          RankingGame(originalOf(comparison.ratedId), originalOf(comparison.referenceId), (comparison.score + 2) / 4),
    ].where((game) => game.a != game.b).toList();
    final ranks = FeedbackRankingService.rankGames(games);
    final rideable = {
      for (final run in history.runs)
        if (positions[run.id] case final position? when sessionKnobs.holdsLocks(position)) run.id,
    };
    final bestId = ranks.values
        .where((rank) => rideable.contains(rank.setupId))
        .sorted((a, b) => a.rank.compareTo(b.rank))
        .firstOrNull
        ?.setupId;
    return history.runs.firstWhereOrNull((run) => run.id == bestId) ?? history.runs.first;
  }
}
