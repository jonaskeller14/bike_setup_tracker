import 'package:bike_setup_tracker/repositories/session_store.dart';
import 'package:bike_setup_tracker/utils/analysis_view_state.dart';
import 'package:bike_setup_tracker/utils/setup_quick_pick.dart';
import 'package:bike_setup_tracker/widgets/display_data/setup_chart_switcher.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SessionStore', () {
    late SessionStore store;

    setUp(() => store = SessionStore());

    test('creates a value once and then returns the same instance', () {
      var created = 0;
      List<int> create() {
        created++;
        return [];
      }

      final first = store.obtain('key', create);
      final second = store.obtain('key', create);

      expect(second, same(first));
      expect(created, 1);
    });

    test('keeps values under different keys apart', () {
      final a = store.obtain(('list', 'a'), () => <int>[1]);
      final b = store.obtain(('list', 'b'), () => <int>[2]);

      expect(a, [1]);
      expect(b, [2]);
    });

    test('a new store starts empty', () {
      store.obtain('key', () => <int>[1]);

      expect(SessionStore().obtain('key', () => <int>[2]), [2]);
    });
  });

  group('AnalysisViewState', () {
    late SessionStore store;

    setUp(() => store = SessionStore());

    test('an unknown bike gets the defaults', () {
      final state = AnalysisViewState.forBike(store, 'bike1');

      expect(state.columns, isEmpty);
      expect(state.sortColumn, isNull);
      expect(state.sortAscending, isTrue);
      expect(state.chartType, SetupChartType.line);
      expect(state.quickPick, SetupQuickPick.last3);
      expect(state.previousPick, SetupQuickPick.last3);
      expect(state.customSetupIds, isEmpty);
      expect(state.selectedLineChartColumn, isNull);
      expect(state.selectedHistogramColumn, isNull);
      expect(state.highlightedRadialSetupId, isNull);
    });

    test('returns the same state for the same bike or component', () {
      final bike = AnalysisViewState.forBike(store, 'id')..chartType = SetupChartType.radial;
      final component = AnalysisViewState.forComponent(store, 'id')..quickPick = SetupQuickPick.all;

      expect(AnalysisViewState.forBike(store, 'id'), same(bike));
      expect(AnalysisViewState.forComponent(store, 'id'), same(component));
    });

    test('keeps a bike and a component with the same id apart', () {
      final bike = AnalysisViewState.forBike(store, 'id')..chartType = SetupChartType.radial;
      final component = AnalysisViewState.forComponent(store, 'id');

      expect(component, isNot(same(bike)));
      expect(component.chartType, SetupChartType.line);
    });

    test('keeps two bikes apart', () {
      AnalysisViewState.forBike(store, 'bike1').quickPick = SetupQuickPick.last10;

      expect(AnalysisViewState.forBike(store, 'bike2').quickPick, SetupQuickPick.last3);
    });
  });
}
