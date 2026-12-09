import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../l10n/enum_labels.dart';
import '../../l10n/l10n.dart';
import '../../models/adjustment/adjustment.dart';
import '../../models/app_settings.dart';
import '../../models/bike.dart';
import '../../models/feedback/test_session.dart';
import '../../models/person.dart';
import '../../models/setup.dart';
import '../../repositories/app_repository.dart';
import '../../services/bike_adjustment_column_service.dart';
import '../../services/setup_activity_analysis_service.dart';
import '../../services/subscription_service.dart';
import '../../utils/analysis_view_state.dart';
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

/// The setup table and charts of one bike: every setup of the bike, narrowed
/// only by the setup and weather filters (not the global bike filter).
class BikeAnalysisPage extends StatefulWidget {
  final String bikeId;

  const BikeAnalysisPage({super.key, required this.bikeId});

  @override
  State<BikeAnalysisPage> createState() => _BikeAnalysisPageState();
}

class _BikeAnalysisPageState extends State<BikeAnalysisPage> {
  late final AnalysisViewState _view;

  BikeAdjustmentProjection? _projection;
  // Columns whose value changes at least once; these are active by default.
  Set<BikeAdjustmentColumnKey> _changingColumns = {};
  Object? _projectionSource;

  // Confident setup ranks only, as on the setup tiles.
  Map<String, int> _ranks = {};

  @override
  void initState() {
    super.initState();
    _view = AnalysisViewState.forBike(context.read<AppRepository>().session, widget.bikeId);
  }

  // Setup columns are rendered by the table itself; only data-driven columns resolve to a value here.
  AdjustmentValue? _rawValue(Setup setup, TableColumn column) => switch (column) {
    PersonAttributeColumn(:final adjustmentId) => setup.personAdjustmentValues[adjustmentId],
    BikeAdjustmentColumn(:final key) => _projection?.valueFor(setup, key),
    SetupRankColumn() => switch (_ranks[setup.id]) {
      final rank? => StepValue(rank),
      null => null,
    },
    ComponentAdjustmentColumn() || SetupTableColumn() => null,
  };

  /// Rebuilds the projection only when the repository replaced its data.
  BikeAdjustmentProjection _projectionFor(AppRepository appRepository) {
    final source = (
      appRepository.setups,
      appRepository.components,
      appRepository.componentHierarchy,
      appRepository.setupHistory,
    );
    if (_projection case final projection? when source == _projectionSource) return projection;

    final projection = BikeAdjustmentColumnService.build(
      bikeId: widget.bikeId,
      setups: appRepository.setups.values,
      components: appRepository.components.values,
      hierarchy: appRepository.componentHierarchy,
      history: appRepository.setupHistory,
    );
    _projectionSource = source;
    _changingColumns = {
      for (final column in projection.columns)
        if (projection.hasChanges(column, appRepository.setups.values)) column,
    };
    return _projection = projection;
  }

  /// One row per lane component: name, first setup, dash, last setup it was present at.
  /// Components still on this bike end with "now".
  List<List<String>> _laneHistory(SlotLane lane, AppRepository appRepository, String dateFormat) {
    final format = DateFormat(dateFormat, context.l10n.localeName);
    return lane.members.map((member) {
      final name = member.component.name;
      final dates = member.setupIds.map((id) => appRepository.setups[id]?.datetimeLocal).nonNulls.sorted();
      if (dates.isEmpty) return [name, '', '', ''];
      final first = format.format(dates.first);
      final last = appRepository.componentHierarchy.currentBike(member.component.id) == widget.bikeId
          ? context.l10n.bikeDetailsLaneNow
          : format.format(dates.last);
      return first == last ? [name, first, '', ''] : [name, first, '–', last];
    }).toList();
  }

  String _laneHistoryText(List<List<String>> rows) => rows
      .map((row) {
        final dates = row.skip(1).where((cell) => cell.isNotEmpty).join(' ');
        return dates.isEmpty ? row.first : '${row.first}: $dates';
      })
      .join('\n');

  String _columnLabel(TableColumn column, Iterable<Adjustment> personAdjustments) {
    return switch (column) {
      SetupTableColumn(column: final setupColumn) => setupColumn.label(context.l10n),
      PersonAttributeColumn(:final adjustmentId) =>
        personAdjustments.firstWhereOrNull((a) => a.id == adjustmentId)?.name ?? adjustmentId,
      ComponentAdjustmentColumn(:final adjustmentId) => adjustmentId,
      BikeAdjustmentColumn(:final key) => _projection?.columnLabel(key, context.l10n) ?? key.adjustment.name,
      SetupRankColumn() => context.l10n.setupColumnRank,
    };
  }

  List<Setup> _sortSetupsByColumn({
    required List<Setup> setups,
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
      componentAdjustments: const [],
      personAdjustments: personAdjustments,
      bikes: bikes,
      testSessions: testSessions,
      setupActivityCounts: setupActivityCounts,
      bikeAdjustmentFor: (column) => _projection?.adjustmentFor(column.key),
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

    final bike = appRepository.bikes[widget.bikeId];
    if (bike == null) {
      return Scaffold(
        appBar: AppBar(),
        body: SafeArea(
          child: EmptyStatePlaceholder.error(
            title: l10n.bikeDetailsNotFoundTitle,
            subtitle: l10n.bikeDetailsNotFoundSubtitle,
          ),
        ),
      );
    }

    final (:body, :hasDanglingValues) = _analysis(
      context,
      appSettings,
      appRepository,
      subscriptionService,
      appRepository.persons[bike.person],
    );
    final shownChart = _view.chartType.shown(hasHistogram: appSettings.enableStrava);
    return Scaffold(
      appBar: AppBar(
        title: AppBarSubtitleTitle(title: l10n.analysisTitle, subtitle: bike.name, subtitleIcon: Bike.iconData),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline_rounded),
            tooltip: l10n.hintLearnMore,
            onPressed: () => showAnalysisInfoSheet(
              context,
              chartInfo: {
                SetupChartType.line: l10n.bikeDetailsLineChartInfo,
                SetupChartType.radial: l10n.chartRadialInfo,
                if (appSettings.enableStrava) SetupChartType.histogram: l10n.bikeDetailsHistogramInfo,
              },
              selectedChart: shownChart,
              tableTitle: l10n.analysisInfoSetupTableTitle,
              tableInfo: l10n.bikeDetailsSetupHistoryInfo + l10n.bikeDetailsMergedColumnsInfo,
              showDangling: hasDanglingValues,
            ),
          ),
        ],
      ),
      body: SafeArea(child: SingleChildScrollView(child: body)),
    );
  }

  /// The page body, and whether its table holds dangling values.
  ({Widget body, bool hasDanglingValues}) _analysis(
    BuildContext context,
    AppSettings appSettings,
    AppRepository appRepository,
    SubscriptionService subscriptionService,
    Person? person,
  ) {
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

    final l10n = context.l10n;
    final personAdjustments = person?.adjustments ?? [];
    final projection = _projectionFor(appRepository);

    // Every setup of this bike - independent of the global bike filter.
    final bikeSetups = appRepository.setups.values.where((s) => s.bike == widget.bikeId).toList();
    // Newest first, narrowed by the tag, bookmark and weather filters.
    final setupsUnsorted = bikeSetups
        .where(
          (s) =>
              appRepository.filters.setup.matches(s, testSessions: appRepository.testSessions) &&
              appRepository.filters.weather.matches(s.weather),
        )
        .toList()
        .reversed
        .toList();

    _ranks = {
      if (appSettings.enableRating)
        for (final s in bikeSetups)
          if (appRepository.rankFor(s.id) case final rank? when rank.isConfident) s.id: rank.rank,
    };

    // Built-in columns available under the current feature flags; the bike is fixed here.
    final availableSetupColumns = SetupColumn.values.where(
      (column) => switch (column) {
        SetupColumn.bike => false,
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
      for (final key in projection.columns) retained(BikeAdjustmentColumn(key, active: _changingColumns.contains(key))),
      if (appSettings.enablePerson && person != null)
        for (final adjustment in personAdjustments) retained(PersonAttributeColumn(adjustment.id, active: false)),
      for (final column in availableSetupColumns.where((c) => c.section == TableColumnSection.feedback))
        retained(SetupTableColumn(column, active: column.defaultActive)),
      if (appSettings.enableRating) retained(SetupRankColumn(active: false)),
    };

    final orderedColumns = _view.columns.toList();
    final activeColumns = orderedColumns.where((c) => c.active).toList();
    if (!activeColumns.contains(_view.sortColumn)) _view.sortColumn = null;

    bool isDangling(Setup setup, TableColumn column) => switch (column) {
      PersonAttributeColumn() => setup.person != person?.id,
      BikeAdjustmentColumn(:final key) => projection.isDangling(setup, key),
      _ => false,
    };
    final hasDanglingValues = activeColumns.any(
      (column) => setupsUnsorted.any((setup) => _rawValue(setup, column) != null && isDangling(setup, column)),
    );

    final bikes = appRepository.bikes;
    final setups = _sortSetupsByColumn(
      setups: setupsUnsorted,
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

    final sortColumn = _view.sortColumn;
    final showDateAxisLabels =
        sortColumn == null || (sortColumn is SetupTableColumn && sortColumn.column == SetupColumn.date);
    Adjustment? adjustmentFor(TableColumn column) => adjustmentForColumn(
      column,
      const [],
      personAdjustments,
      bikeAdjustmentFor: (column) => projection.adjustmentFor(column.key),
    );

    final Widget? emptyState;
    if (bikeSetups.isEmpty) {
      emptyState = EmptyStatePlaceholder(
        icon: Setup.iconData,
        title: l10n.noSetupsTitle,
        subtitle: l10n.bikeDetailsNoSetupsSubtitle,
      );
    } else if (setups.isEmpty) {
      emptyState = EmptyStatePlaceholder(
        icon: Icons.filter_alt_off,
        title: l10n.analysisFilterEmptyTitle,
        subtitle: l10n.analysisFilterEmptySubtitle,
        actionLabel: l10n.clearFilters,
        actionIcon: Icons.filter_alt_off,
        onAction: () => FilterActions.clear(context, FilterSheetChip.bikeDetailsPage.sections),
      );
    } else if (activeColumns.isEmpty) {
      emptyState = EmptyStatePlaceholder(
        icon: Icons.view_column_outlined,
        title: l10n.tableNoColumnsTitle,
        subtitle: l10n.tableNoColumnsSubtitle,
        actionLabel: l10n.tableNoColumnsAction,
        actionIcon: Icons.restart_alt,
        onAction: _resetColumns,
      );
    } else {
      emptyState = null;
    }

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (emptyState == null) ...[
          SetupChartSwitcher(
            selected: _view.chartType,
            onSelected: (type) => setState(() => _view.chartType = type),
            line: (context) => SetupLineChart(
              activeColumns: activeColumns,
              setups: setups,
              selectedSetups: selectedSetups,
              showDateAxisLabels: showDateAxisLabels,
              selectedLineChartColumn: _view.selectedLineChartColumn,
              valueFor: _rawValue,
              adjustmentFor: adjustmentFor,
              columnLabel: (column) => _columnLabel(column, personAdjustments),
              onSelectedColumnChanged: (column) {
                setState(() => _view.selectedLineChartColumn = column);
              },
              onColumnRemoved: _removeColumn,
            ),
            radial: (context) => SetupRadialChart(
              activeColumns: activeColumns,
              setups: setups,
              selectedSetups: selectedSetups,
              highlightedSetupId: _view.highlightedRadialSetupId,
              valueFor: _rawValue,
              adjustmentFor: adjustmentFor,
              columnLabel: (column) => _columnLabel(column, personAdjustments),
              onHighlightedSetupChanged: (setupId) => setState(() => _view.highlightedRadialSetupId = setupId),
              onSetupRemoved: (setupId) => _changeSelection(selectedSetupIds, setups, offeredPicks, (ids) => ids.remove(setupId)),
            ),
            histogram: !appSettings.enableStrava
                ? null
                : (context) => !subscriptionService.hasStravaEntitlement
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
                          adjustmentFor: adjustmentFor,
                          columnLabel: (column) => _columnLabel(column, personAdjustments),
                          onSelectedColumnChanged: (column) {
                            setState(() => _view.selectedHistogramColumn = column);
                          },
                          onColumnRemoved: _removeColumn,
                        ),
          ),
          const Divider(height: 1),
        ],
        StickySection(
          header: ColoredBox(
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
                    FilterChip(
                      avatar: const Icon(Icons.view_column_outlined),
                      showCheckmark: false,
                      label: Text(l10n.columnsLabel),
                      selected: activeColumns.isNotEmpty,
                      onSelected: (bool newValue) async {
                        await showColumnFilterSheet(
                          context: context,
                          columns: orderedColumns,
                          columnLabel: (TableColumn c) => switch (c) {
                            // The lane is shown as the group header.
                            BikeAdjustmentColumn(:final key) => projection.adjustmentFor(key)?.name ?? key.adjustment.name,
                            _ => _columnLabel(c, personAdjustments),
                          },
                          columnGroup: (TableColumn c) => switch (c) {
                            BikeAdjustmentColumn(:final key) => switch (projection.laneOf(key)) {
                              final lane? => (
                                title: lane.label(context.l10n),
                                info: _laneHistory(lane, appRepository, appSettings.dateFormat),
                              ),
                              null => null,
                            },
                            _ => null,
                          },
                          onColumnStatusChanged: () => setState(() {}), // TableColumn.active is changed
                        );
                      },
                    ),
                    if (appSettings.enableSetupTags ||
                        appSettings.enableSetupBookmark ||
                        appSettings.enableRating ||
                        appSettings.enableAdvancedFilters)
                      FilterSheetChip.bikeDetailsPage,
                    // The histogram counts every setup in the filter, so a pick has nothing to change there.
                    if (emptyState == null &&
                        _view.chartType.shown(hasHistogram: appSettings.enableStrava) != SetupChartType.histogram) ...[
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
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (emptyState case final emptyState?)
                emptyState
              else ...[
                SetupTable(
                  activeColumns: activeColumns,
                  setups: setups,
                  sortAscending: _view.sortAscending,
                  sortColumn: _view.sortColumn,
                  bikes: bikes,
                  testSessions: appRepository.testSessions,
                  setupHistory: appRepository.setupHistory,
                  setupActivityCounts: setupActivityCounts,
                  valueFor: _rawValue,
                  isDangling: isDangling,
                  previousValueFor: (setup, column) =>
                      column is BikeAdjustmentColumn ? projection.previousValueFor(setup, column.key) : null,
                  columnLabel: (column) => _columnLabel(column, personAdjustments),
                  columnTooltip: (column) => switch (column) {
                    BikeAdjustmentColumn(:final key) => switch (projection.laneOf(key)) {
                      final lane? => _laneHistoryText(_laneHistory(lane, appRepository, appSettings.dateFormat)),
                      null => null,
                    },
                    _ => null,
                  },
                  onSort: (column, ascending) {
                    setState(() {
                      _view.sortAscending = ascending;
                      _view.sortColumn = column;
                    });
                  },
                  onColumnRemoved: _removeColumn,
                  selectedSetupIds: selectedSetupIds,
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
    );
    return (body: body, hasDanglingValues: hasDanglingValues);
  }
}
