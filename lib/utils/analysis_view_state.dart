import '../repositories/session_store.dart';
import '../widgets/display_data/setup_chart_switcher.dart';
import 'setup_quick_pick.dart';
import 'table_column.dart';

/// What an analysis page shows for one bike or component, kept in the
/// [SessionStore] so reopening the page restores it.
class AnalysisViewState {
  Set<TableColumn> columns = {};
  TableColumn? sortColumn;
  bool sortAscending = true;
  SetupChartType chartType = SetupChartType.line;
  SetupQuickPick quickPick = SetupQuickPick.last3;
  // The last pick other than Custom; it wins when the rows ticked by hand match more than one pick.
  SetupQuickPick previousPick = SetupQuickPick.last3;
  Set<String> customSetupIds = {};
  TableColumn? selectedLineChartColumn;
  TableColumn? selectedHistogramColumn;
  String? highlightedRadialSetupId;

  static AnalysisViewState forBike(SessionStore store, String bikeId) =>
      store.obtain((AnalysisViewState, 'bike', bikeId), AnalysisViewState.new);

  static AnalysisViewState forComponent(SessionStore store, String componentId) =>
      store.obtain((AnalysisViewState, 'component', componentId), AnalysisViewState.new);
}
