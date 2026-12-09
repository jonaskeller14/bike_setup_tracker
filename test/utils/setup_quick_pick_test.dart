import 'package:bike_setup_tracker/models/setup.dart';
import 'package:bike_setup_tracker/utils/setup_quick_pick.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Setup setup(String id, DateTime date, {bool bookmarked = false}) => Setup(
    id: id,
    name: id,
    datetime: date.toUtc(),
    datetimeLocal: date,
    tags: const {},
    bike: 'bike1',
    person: null,
    bikeAdjustmentValues: const {},
    personAdjustmentValues: const {},
    isBookmarked: bookmarked,
  );

  group('quickPickSetupIds', () {
    test('takes the newest by date, whatever the input order', () {
      final setups = [
        setup('b', DateTime(2024, 1, 2)),
        setup('e', DateTime(2024, 1, 5)),
        setup('a', DateTime(2024, 1, 1)),
        setup('d', DateTime(2024, 1, 4)),
        setup('c', DateTime(2024, 1, 3)),
      ];

      expect(quickPickSetupIds(SetupQuickPick.last3, setups), {'e', 'd', 'c'});
      expect(quickPickSetupIds(SetupQuickPick.last3, setups.reversed), {'e', 'd', 'c'});
    });

    test('takes every setup when there are fewer than N', () {
      final setups = [setup('a', DateTime(2024, 1, 1)), setup('b', DateTime(2024, 1, 2))];

      expect(quickPickSetupIds(SetupQuickPick.last10, setups), {'a', 'b'});
      expect(quickPickSetupIds(SetupQuickPick.last3, const []), isEmpty);
    });

    test('breaks ties on the same timestamp independent of the input order', () {
      final same = DateTime(2024, 1, 1, 12);
      final setups = [
        setup('z', same),
        setup('y', same),
        setup('x', same),
        setup('w', same),
        setup('old', DateTime(2023)),
      ];

      final picked = quickPickSetupIds(SetupQuickPick.last3, setups);
      expect(picked, hasLength(3));
      expect(picked, isNot(contains('old')));
      expect(quickPickSetupIds(SetupQuickPick.last3, setups.reversed), picked);
    });

    test('takes the bookmarked setups', () {
      final setups = [
        setup('a', DateTime(2024, 1, 1), bookmarked: true),
        setup('b', DateTime(2024, 1, 2)),
        setup('c', DateTime(2024, 1, 3), bookmarked: true),
      ];

      expect(quickPickSetupIds(SetupQuickPick.bookmarked, setups), {'a', 'c'});
      expect(quickPickSetupIds(SetupQuickPick.bookmarked, [setup('b', DateTime(2024))]), isEmpty);
    });

    test('takes every setup for All', () {
      final setups = [for (int i = 1; i <= 12; i++) setup('s$i', DateTime(2024, 1, i))];

      expect(quickPickSetupIds(SetupQuickPick.all, setups), {for (final s in setups) s.id});
      expect(quickPickSetupIds(SetupQuickPick.all, const []), isEmpty);
    });

    test('has no rule for a custom selection', () {
      expect(() => quickPickSetupIds(SetupQuickPick.custom, const []), throwsArgumentError);
    });
  });

  group('offeredQuickPicks', () {
    const last3 = SetupQuickPick.last3, last10 = SetupQuickPick.last10, all = SetupQuickPick.all;

    test('offers a "Last N" pick only while it selects fewer setups than All', () {
      expect(offeredQuickPicks(0, offerBookmarked: false), [all]);
      expect(offeredQuickPicks(3, offerBookmarked: false), [all]);
      expect(offeredQuickPicks(4, offerBookmarked: false), [last3, all]);
      expect(offeredQuickPicks(10, offerBookmarked: false), [last3, all]);
      expect(offeredQuickPicks(11, offerBookmarked: false), [last3, last10, all]);
    });

    test('adds Bookmarked last', () {
      expect(offeredQuickPicks(2, offerBookmarked: true), [all, SetupQuickPick.bookmarked]);
      expect(offeredQuickPicks(11, offerBookmarked: true), [last3, last10, all, SetupQuickPick.bookmarked]);
    });
  });

  group('nextQuickPick', () {
    const every = [SetupQuickPick.last3, SetupQuickPick.last10, SetupQuickPick.all, SetupQuickPick.bookmarked];

    test('cycles through the offered picks and wraps around', () {
      expect(nextQuickPick(SetupQuickPick.last3, every), SetupQuickPick.last10);
      expect(nextQuickPick(SetupQuickPick.last10, every), SetupQuickPick.all);
      expect(nextQuickPick(SetupQuickPick.all, every), SetupQuickPick.bookmarked);
      expect(nextQuickPick(SetupQuickPick.bookmarked, every), SetupQuickPick.last3);
      expect(nextQuickPick(SetupQuickPick.last3, const [SetupQuickPick.last3, SetupQuickPick.all]), SetupQuickPick.all);
    });

    test('stays on All when it is the only pick', () {
      expect(nextQuickPick(SetupQuickPick.all, const [SetupQuickPick.all]), SetupQuickPick.all);
    });

    test('starts a pick that is not offered over at the first one', () {
      expect(nextQuickPick(SetupQuickPick.custom, every), SetupQuickPick.last3);
      expect(nextQuickPick(SetupQuickPick.bookmarked, const [SetupQuickPick.last3, SetupQuickPick.all]), SetupQuickPick.last3);
      expect(nextQuickPick(SetupQuickPick.custom, const [SetupQuickPick.all]), SetupQuickPick.all);
    });
  });

  test('storedQuickPick turns a "Last N" pick that is no longer offered into All', () {
    const offered = [SetupQuickPick.last3, SetupQuickPick.all];

    expect(storedQuickPick(SetupQuickPick.last10, offered), SetupQuickPick.all);
    expect(storedQuickPick(SetupQuickPick.last3, const [SetupQuickPick.all]), SetupQuickPick.all);
    expect(storedQuickPick(SetupQuickPick.last3, offered), SetupQuickPick.last3);
    expect(storedQuickPick(SetupQuickPick.bookmarked, offered), SetupQuickPick.bookmarked);
    expect(storedQuickPick(SetupQuickPick.custom, offered), SetupQuickPick.custom);
  });

  group('quickPickMatching', () {
    // s5 the newest; the three newest are bookmarked.
    final setups = [for (int i = 1; i <= 5; i++) setup('s$i', DateTime(2024, 1, i), bookmarked: i >= 3)];
    const offered = [SetupQuickPick.last3, SetupQuickPick.all, SetupQuickPick.bookmarked];

    test('finds the pick that selects exactly the ticked setups', () {
      expect(quickPickMatching({'s1', 's2', 's3', 's4', 's5'}, setups, offered), SetupQuickPick.all);
      expect(quickPickMatching({'s3', 's4', 's5'}, setups, offered), SetupQuickPick.last3);
    });

    test('prefers the given pick when several match', () {
      expect(
        quickPickMatching({'s3', 's4', 's5'}, setups, offered, preferred: SetupQuickPick.bookmarked),
        SetupQuickPick.bookmarked,
      );
    });

    test('ignores a preferred pick that is not offered', () {
      expect(
        quickPickMatching({'s3', 's4', 's5'}, setups, const [SetupQuickPick.last3, SetupQuickPick.all],
            preferred: SetupQuickPick.bookmarked),
        SetupQuickPick.last3,
      );
    });

    test('finds none for an empty or a hand-picked selection', () {
      expect(quickPickMatching({}, setups, offered), isNull);
      expect(quickPickMatching({'s1', 's5'}, setups, offered), isNull);
    });
  });
}
