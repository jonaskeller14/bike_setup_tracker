import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/enum_labels.dart';
import '../../l10n/l10n.dart';
import '../../models/adjustment/adjustment.dart';
import '../../models/app_settings.dart';
import '../../models/bike.dart';
import '../../models/feedback/test_session.dart';
import '../../models/setup.dart';
import '../../repositories/app_repository.dart';
import '../../services/component_slot.dart';
import '../../services/dangling_adjustment_service.dart';
import '../../services/setup_activity_analysis_service.dart';
import '../../services/subscription_service.dart';
import '../../utils/analysis_view_state.dart';
import '../../utils/automation_ids.dart';
import '../../utils/filter_actions.dart';
import '../../utils/setup_quick_pick.dart';
import '../../utils/table_column.dart';
import '../../utils/table_column_comparator.dart';
import '../../widgets/chips/filter_sheet_chip.dart';
import '../../widgets/chips/setup_quick_pick_chip.dart';
import '../../widgets/display_data/setup_chart_switcher.dart';
import '../../widgets/display_data/setup_histogram_chart.dart';
import '../../widgets/display_data/setup_line_chart.dart';
import '../../widgets/display_data/setup_radial_chart.dart';
import '../../widgets/display_data/setup_table.dart';
import '../../widgets/empty_state_placeholder.dart';
import '../../widgets/sheets/analysis_info_sheet.dart';
import '../../widgets/sheets/column_filter.dart';
import '../../widgets/sheets/strava.dart';
import '../../widgets/sticky_section.dart';
import '../../widgets/text/app_bar_subtitle_title.dart';

/// The setup table and charts of one component: the globally filtered setups
/// that hold a value of its adjustments.
class ComponentAnalysisPage extends StatefulWidget {
  final String componentId;

  const ComponentAnalysisPage({super.key, required this.componentId});

  @override
  State<ComponentAnalysisPage> createState() => _ComponentAnalysisPageState();
}

class _ComponentAnalysisPageState extends State<ComponentAnalysisPage> {
  late final AnalysisViewState _view;

  // Confident setup ranks only, as on the setup tiles.
  Map<String, int> _ranks = {};

  @override
  void initState() {
    super.initState();
    _view = AnalysisViewState.forComponent(context.read<AppRepository>().session, widget.componentId);
  }

  // Setup columns are rendered by the table itself; only data-driven columns resolve to a value here.
  AdjustmentValue? _rawValue(Setup setup, TableColumn column) => switch (column) {
    ComponentAdjustmentColumn(:final adjustmentId) => setup.bikeAdjustmentValues[adjustmentId],
    PersonAttributeColumn(:final adjustmentId) => setup.personAdjustmentValues[adjustmentId],
    SetupRankColumn() => switch (_ranks[setup.id]) {
      final rank? => StepValue(rank),
      null => null,
    },
    SetupTableColumn() || BikeAdjustmentColumn() => null,
  };

  String _columnLabel(
    TableColumn column,
    Iterable<Adjustment> componentAdjustments,
    Iterable<Adjustment> personAdjustments,
  ) {
    return switch (column) {
      SetupTableColumn(column: final setupColumn) => setupColumn.label(context.l10n),
      ComponentAdjustmentColumn(:final adjustmentId) =>
        componentAdjustments.firstWhereOrNull((a) => a.id == adjustmentId)?.name ?? adjustmentId,
      PersonAttributeColumn(:final adjustmentId) =>
        personAdjustments.firstWhereOrNull((a) => a.id == adjustmentId)?.name ?? adjustmentId,
      BikeAdjustmentColumn(:final key) => key.adjustment.name,
      SetupRankColumn() => context.l10n.setupColumnRank,
    };
  }

  List<Setup> _sortSetupsByColumn({
    required List<Setup> setups,
    required Iterable<Adjustment> componentAdjustments,
    required Iterable<Adjustment> personAdjustments,
    required Map<String, Bike> bikes,
    required Map<String, TestSession> testSessions,
    required Map<String, int> setupActivityCounts,
  }) {
    final sortColumn = _view.sortColumn;
    if (sortColumn == null) return setups;

    final comparator = tableColumnComparator(
      sortColumn,
      context.l10n,
      valueFor: _rawValue,
      componentAdjustments: componentAdjustments,
      personAdjustments: personAdjustments,
      bikes: bikes,
      testSessions: testSessions,
      setupActivityCounts: setupActivityCounts,
    );
    if (comparator == null) return setups;

    setups.sort(_view.sortAscending ? comparator : (a, b) => comparator(b, a));
    return setups;
  }

  void _removeColumn(TableColumn column) {
    setState(() {
      column.active = false;
      if (_view.selectedLineChartColumn == column) _view.selectedLineChartColumn = null;
      if (_view.selectedHistogramColumn == column) _view.selectedHistogramColumn = null;
    });
  }

  /// The next build recreates every column with its default 'active' state.
  void _resetColumns() => setState(() => _view.columns = {});

  /// Ticking rows by hand switches to the offered pick that selects exactly the
  /// ticked rows, or to a custom selection when none does.
  void _changeSelection(
    Set<String> selectedSetupIds,
    List<Setup> setups,
    List<SetupQuickPick> offeredPicks,
    void Function(Set<String> ids) change,
  ) {
    setState(() {
      _view.customSetupIds = {...selectedSetupIds};
      change(_view.customSetupIds);
      _view.quickPick =
          quickPickMatching(_view.customSetupIds, setups, offeredPicks, preferred: _view.previousPick) ?? SetupQuickPick.custom;
    });
  }

  @override
  Widget build(BuildContext context) {
    final appSettings = context.watch<AppSettings>();
    final appRepository = context.watch<AppRepository>();
    final subscriptionService = context.watch<SubscriptionService>();
    final l10n = context.l10n;
    final hasAnyActivity = context.select<SetupActivityAnalysisService, bool>(
      (service) => service.hasAnyActivity,
    );
    final setupActivityCounts = context.select<SetupActivityAnalysisService, Map<String, int>>(
      (service) => service.setupActivityCounts,
    );
    final setupActivityCountsLoaded = context.select<SetupActivityAnalysisService, bool>(
      (service) => service.setupActivityCountsLoaded,
    );
    final setupActivityCountsFailed = context.select<SetupActivityAnalysisService, bool>(
      (service) => service.setupActivityCountsFailed,
    );
    if (hasAnyActivity) {
      unawaited(context.read<SetupActivityAnalysisService>().getSetupActivityCounts());
    }

    final component = appRepository.components[widget.componentId];
    if (component == null) {
      return Scaffold(
        appBar: AppBar(),
        body: SafeArea(
          child: EmptyStatePlaceholder.error(
            title: l10n.componentDetailsNotFoundTitle,
            subtitle: l10n.componentDetailsNotFoundSubtitle,
          ),
        ),
      );
    }
    final componentAdjustments = component.adjustments;

    final bikes = appRepository.bikes;
    final bike = bikes[appRepository.componentHierarchy.currentBike(component.id)];

    final persons = appRepository.persons;
    final person = persons[bike?.person];
    final personAdjustments = person?.adjustments ?? [];

    bool isDangling(Setup setup, TableColumn column) => switch (column) {
      ComponentAdjustmentColumn() => !DanglingAdjustmentService.isInstalledAtSetup(
        appRepository.componentHierarchy,
        component,
        setup,
      ),
      PersonAttributeColumn() => setup.person != person?.id,
      _ => false,
    };

    bool recordsComponent(Setup s) => component.adjustments.any((adj) => s.bikeAdjustmentValues.containsKey(adj.id));
    // Unfiltered, to tell "no setups yet" from "the filters hide them all".
    final hasAnySetup = appRepository.setups.values.any(recordsComponent);
    final setupsUnsorted = appRepository.view.setups.values
        .where(recordsComponent)
        .toList()
        .reversed
        .toList();

    _ranks = {
      if (appSettings.enableRating)
        for (final s in setupsUnsorted)
          if (appRepository.rankFor(s.id) case final rank? when rank.isConfident) s.id: rank.rank,
    };

    // Built-in columns available under the current feature flags.
    final availableSetupColumns = SetupColumn.values.where(
      (column) => switch (column) {
        SetupColumn.tags => appSettings.enableSetupTags,
        SetupColumn.bookmarked => appSettings.enableSetupBookmark,
        SetupColumn.activities => hasAnyActivity,
        SetupColumn.testSession => appSettings.enableRating,
        _ => true,
      },
    );

    // Rebuilt every frame so columns always appear in canonical order; lookup()
    // carries over the 'active' state of the columns that already existed.
    final previousColumns = _view.columns;
    T retained<T extends TableColumn>(T column) => previousColumns.lookup(column) as T? ?? column;

    _view.columns = {
      for (final column in availableSetupColumns.where((c) => c.section != TableColumnSection.feedback))
        retained(SetupTableColumn(column, active: column.defaultActive)),
      for (final adjustment in componentAdjustments) retained(ComponentAdjustmentColumn(adjustment.id, active: true)),
      if (appSettings.enablePerson && person != null)
        for (final adjustment in personAdjustments) retained(PersonAttributeColumn(adjustment.id, active: false)),
      for (final column in availableSetupColumns.where((c) => c.section == TableColumnSection.feedback))
        retained(SetupTableColumn(column, active: column.defaultActive)),
      if (appSettings.enableRating) retained(SetupRankColumn(active: false)),
    };

    final orderedColumns = _view.columns.toList();
    final activeColumns = orderedColumns.where((c) => c.active).toList();
    if (!activeColumns.contains(_view.sortColumn)) _view.sortColumn = null;

    final sortColumn = _view.sortColumn;
    final showDateAxisLabels =
        sortColumn == null || (sortColumn is SetupTableColumn && sortColumn.column == SetupColumn.date);

    final setups = _sortSetupsByColumn(
      setups: setupsUnsorted,
      componentAdjustments: componentAdjustments,
      personAdjustments: personAdjustments,
      bikes: bikes,
      testSessions: appRepository.testSessions,
      setupActivityCounts: setupActivityCounts,
    );

    final setupIds = {for (final setup in setups) setup.id};
    final offeredPicks = offeredQuickPicks(
      setups.length,
      offerBookmarked: appSettings.enableSetupBookmark && setups.any((s) => s.isBookmarked),
    );
    _view.quickPick = storedQuickPick(_view.quickPick, offeredPicks);
    if (_view.quickPick != SetupQuickPick.custom) _view.previousPick = _view.quickPick;
    final selectedSetupIds = _view.quickPick == SetupQuickPick.custom
        ? (_view.customSetupIds..removeWhere((id) => !setupIds.contains(id)))
        : quickPickSetupIds(_view.quickPick, setups);
    final selectedSetups = setups.where((s) => selectedSetupIds.contains(s.id)).toList();
    // Ticking a setup again later does not bring its highlight back.
    if (!selectedSetupIds.contains(_view.highlightedRadialSetupId)) _view.highlightedRadialSetupId = null;
    final hasDanglingValues = activeColumns.any(
      (column) => setups.any((setup) => _rawValue(setup, column) != null && isDangling(setup, column)),
    );

    Adjustment? adjustmentFor(TableColumn column) => adjustmentForColumn(
      column,
      componentAdjustments,
      personAdjustments,
    );
    String columnLabel(TableColumn column) => _columnLabel(column, componentAdjustments, personAdjustments);
    final showsChart = setups.isNotEmpty && activeColumns.isNotEmpty;
    final shownChart = _view.chartType.shown(hasHistogram: appSettings.enableStrava);

    return Scaffold(
      appBar: AppBar(
        title: AppBarSubtitleTitle(
          title: l10n.analysisTitle,
          subtitle: component.name,
          subtitleIcon: component.componentType.getIconData(),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline_rounded),
            tooltip: l10n.hintLearnMore,
            onPressed: () => showAnalysisInfoSheet(
              context,
              chartInfo: {
                SetupChartType.line: l10n.componentDetailsLineChartInfo,
                SetupChartType.radial: l10n.chartRadialInfo,
                if (appSettings.enableStrava) SetupChartType.histogram: l10n.componentDetailsHistogramInfo,
              },
              selectedChart: shownChart,
              tableTitle: l10n.analysisInfoAdjustmentTableTitle,
              tableInfo: l10n.componentDetailsAdjustmentHistoryInfo,
              showDangling: hasDanglingValues,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showsChart) ...[
                SetupChartSwitcher(
                  selected: _view.chartType,
                  onSelected: (type) => setState(() => _view.chartType = type),
                  line: (context) => Semantics(
                    container: true,
                    identifier: AutomationIds.componentDetailsLineChart,
                    child: SetupLineChart(
                      activeColumns: activeColumns,
                      setups: setups,
                      selectedSetups: selectedSetups,
                      showDateAxisLabels: showDateAxisLabels,
                      selectedLineChartColumn: _view.selectedLineChartColumn,
                      valueFor: _rawValue,
                      adjustmentFor: adjustmentFor,
                      columnLabel: columnLabel,
                      onSelectedColumnChanged: (column) {
                        setState(() => _view.selectedLineChartColumn = column);
                      },
                      onColumnRemoved: _removeColumn,
                    ),
                  ),
                  radial: (context) => Semantics(
                    container: true,
                    identifier: AutomationIds.componentDetailsRadialChart,
                    child: SetupRadialChart(
                      activeColumns: activeColumns,
                      setups: setups,
                      selectedSetups: selectedSetups,
                      highlightedSetupId: _view.highlightedRadialSetupId,
                      valueFor: _rawValue,
                      adjustmentFor: adjustmentFor,
                      columnLabel: columnLabel,
                      onHighlightedSetupChanged: (setupId) => setState(() => _view.highlightedRadialSetupId = setupId),
                      onSetupRemoved: (setupId) => _changeSelection(selectedSetupIds, setups, offeredPicks, (ids) => ids.remove(setupId)),
                    ),
                  ),
                  histogram: !appSettings.enableStrava
                      ? null
                      : (context) => Semantics(
                          container: true,
                          identifier: AutomationIds.componentDetailsHistogram,
                          child: !subscriptionService.hasStravaEntitlement
                              ? EmptyStatePlaceholder(
                                  icon: Icons.lock_outline,
                                  title: l10n.chartHistogramLockedTitle,
                                  subtitle: l10n.chartHistogramLockedSubtitle,
                                  actionLabel: l10n.viewPlans,
                                  actionIcon: Icons.auto_awesome,
                                  onAction: () => showStravaSheet(context: context),
                                )
                              : SetupHistogramChart(
                                  activeColumns: activeColumns,
                                  setups: setups,
                                  setupActivityCounts: setupActivityCounts,
                                  hasAnyActivity: hasAnyActivity,
                                  activityCountsLoaded: setupActivityCountsLoaded,
                                  activityCountsFailed: setupActivityCountsFailed,
                                  selectedHistogramColumn: _view.selectedHistogramColumn,
                                  valueFor: _rawValue,
                                  currentValueFor: (column) => switch (column) {
                                    // Not mounted (uninstalled, archived, deleted): no current value to show.
                                    ComponentAdjustmentColumn(:final adjustmentId) =>
                                      appRepository.componentHierarchy.currentBike(component.id) == null
                                          ? null
                                          : appRepository.currentAdjustmentValues[adjustmentId],
                                    PersonAttributeColumn(:final adjustmentId) =>
                                      appRepository.currentAdjustmentValues[adjustmentId],
                                    _ => null,
                                  },
                                  adjustmentFor: adjustmentFor,
                                  slotFor: (setup, column) => column is ComponentAdjustmentColumn
                                      ? slotOnBikeAt(
                                          appRepository.componentHierarchy,
                                          component,
                                          bikeId: setup.bike,
                                          atUTC: setup.datetimeLocal.toUtc(),
                                        )
                                      : null,
                                  columnLabel: columnLabel,
                                  onSelectedColumnChanged: (column) {
                                    setState(() => _view.selectedHistogramColumn = column);
                                  },
                                  onColumnRemoved: _removeColumn,
                                ),
                        ),
                ),
                const Divider(height: 1),
              ],
              StickySection(
                header: Semantics(
                  container: true,
                  identifier: AutomationIds.componentDetailsAdjustmentHistory,
                  child: ColoredBox(
                    color: Theme.of(context).colorScheme.surface,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          spacing: 6,
                          children: [
                            Semantics(
                              container: true,
                              identifier: AutomationIds.componentDetailsColumns,
                              child: FilterChip(
                                avatar: const Icon(Icons.view_column_outlined),
                                showCheckmark: false,
                                label: Text(l10n.columnsLabel),
                                selected: _view.columns.any((c) => c.active),
                                onSelected: (bool newValue) async {
                                  await showColumnFilterSheet(
                                    context: context,
                                    columns: orderedColumns,
                                    columnLabel: columnLabel,
                                    onColumnStatusChanged: () => setState(() {}), // TableColumn.active is changed
                                  );
                                },
                              ),
                            ),
                            FilterSheetChip.componentDetailsPage,
                            // The histogram counts every setup in the filter, so a pick has nothing to change there.
                            if (showsChart && shownChart != SetupChartType.histogram) ...[
                              const SizedBox(height: 24, child: VerticalDivider(width: 12)),
                              SetupQuickPickChip(
                                selected: _view.quickPick,
                                hasSelection: selectedSetupIds.isNotEmpty,
                                offered: offeredPicks,
                                onSelected: (pick) => setState(() => _view.quickPick = pick),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                content: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (component.adjustments.isEmpty)
                      EmptyStatePlaceholder(
                        icon: Icons.settings_outlined,
                        title: l10n.componentDetailsNoAdjustmentsTitle,
                        subtitle: l10n.componentDetailsNoAdjustmentsSubtitle,
                      )
                    else if (!hasAnySetup)
                      EmptyStatePlaceholder(
                        icon: Setup.iconData,
                        title: l10n.noSetupsTitle,
                        subtitle: l10n.componentDetailsNoSetupsSubtitle,
                      )
                    else if (setups.isEmpty)
                      EmptyStatePlaceholder(
                        icon: Icons.filter_alt_off,
                        title: l10n.analysisFilterEmptyTitle,
                        subtitle: l10n.analysisFilterEmptySubtitle,
                        actionLabel: l10n.clearFilters,
                        actionIcon: Icons.filter_alt_off,
                        onAction: () => FilterActions.clear(context, FilterSheetChip.componentDetailsPage.sections),
                      )
                    else if (activeColumns.isEmpty)
                      EmptyStatePlaceholder(
                        icon: Icons.view_column_outlined,
                        title: l10n.tableNoColumnsTitle,
                        subtitle: l10n.tableNoColumnsSubtitle,
                        actionLabel: l10n.tableNoColumnsAction,
                        actionIcon: Icons.restart_alt,
                        onAction: _resetColumns,
                      )
                    else ...[
                      SetupTable(
                        activeColumns: activeColumns,
                        setups: setups,
                        selectedSetupIds: selectedSetupIds,
                        sortAscending: _view.sortAscending,
                        sortColumn: _view.sortColumn,
                        bikes: bikes,
                        testSessions: appRepository.testSessions,
                        setupHistory: appRepository.setupHistory,
                        setupActivityCounts: setupActivityCounts,
                        valueFor: _rawValue,
                        isDangling: isDangling,
                        columnLabel: columnLabel,
                        onSort: (column, ascending) {
                          setState(() {
                            _view.sortAscending = ascending;
                            _view.sortColumn = column;
                          });
                        },
                        onColumnRemoved: _removeColumn,
                        onSelectAll: (selected) => _changeSelection(selectedSetupIds, setups, offeredPicks, (ids) {
                          if (selected == true) {
                            ids.addAll(setupIds);
                          } else {
                            ids.clear();
                          }
                        }),
                        onSetupSelected: (setup, selected) => _changeSelection(selectedSetupIds, setups, offeredPicks, (ids) {
                          if (selected == true) {
                            ids.add(setup.id);
                          } else {
                            ids.remove(setup.id);
                          }
                        }),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
