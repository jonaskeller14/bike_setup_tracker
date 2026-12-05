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

  test('All is offered once it selects more than Last 10', () {
    expect(offersAllPick(10), isFalse);
    expect(offersAllPick(11), isTrue);
  });

  group('nextQuickPick', () {
    SetupQuickPick next(SetupQuickPick pick, {bool offerAll = true, bool offerBookmarked = true}) =>
        nextQuickPick(pick, offerAll: offerAll, offerBookmarked: offerBookmarked);

    test('cycles Last 3, Last 10, All and Bookmarked', () {
      expect(next(SetupQuickPick.last3), SetupQuickPick.last10);
      expect(next(SetupQuickPick.last10), SetupQuickPick.all);
      expect(next(SetupQuickPick.all), SetupQuickPick.bookmarked);
      expect(next(SetupQuickPick.bookmarked), SetupQuickPick.last3);
    });

    test('skips All when it is not offered, and leaves it if it no longer is', () {
      expect(next(SetupQuickPick.last10, offerAll: false), SetupQuickPick.bookmarked);
      expect(next(SetupQuickPick.all, offerAll: false), SetupQuickPick.bookmarked);
      expect(next(SetupQuickPick.last10, offerAll: false, offerBookmarked: false), SetupQuickPick.last3);
    });

    test('skips Bookmarked when it is not offered, and leaves it if it no longer is', () {
      expect(next(SetupQuickPick.all, offerBookmarked: false), SetupQuickPick.last3);
      expect(next(SetupQuickPick.bookmarked, offerBookmarked: false), SetupQuickPick.last3);
    });

    test('starts a custom selection over at Last 3', () {
      expect(next(SetupQuickPick.custom), SetupQuickPick.last3);
      expect(next(SetupQuickPick.custom, offerAll: false, offerBookmarked: false), SetupQuickPick.last3);
    });
  });
}
