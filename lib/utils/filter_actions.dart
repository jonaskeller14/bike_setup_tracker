import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../l10n/enum_labels.dart';
import '../l10n/l10n.dart';
import '../models/app_settings.dart';
import '../models/context/context_weather.dart';
import '../models/filters/activity_filter.dart';
import '../models/filters/layer_filter.dart';
import '../models/filters/local_date_range.dart';
import '../models/filters/numeric_range.dart';
import '../models/filters/setup_filter.dart';
import '../models/filters/weather_filter.dart';
import '../models/task/task_rule.dart';
import '../repositories/app_repository.dart';
import '../widgets/sheets/filter.dart';

/// The one place that decides which filter sections a page offers, whether they
/// narrow anything, how that is labelled and how it is reset. The filter chip,
/// the filter sheet and the "Clear filters" empty states all go through here.
class FilterActions {
  /// The [sections] whose feature is on, so the sheet has something to offer.
  static Set<FilterSection> enabledSections(
    Set<FilterSection> sections, {
    required AppSettings appSettings,
    required bool stravaActive,
  }) {
    bool enabled(FilterSection section) => switch (section) {
      FilterSection.bike => true,
      FilterSection.dateRange => appSettings.enableAdvancedFilters,
      FilterSection.setups => appSettings.enableSetupTags || appSettings.enableSetupBookmark || appSettings.enableRating,
      FilterSection.taskPriority => appSettings.enableTaskPriority,
      FilterSection.taskTags => appSettings.enableTaskTags,
      FilterSection.activity => appSettings.enableAdvancedFilters && stravaActive,
      FilterSection.weather => appSettings.enableAdvancedFilters,
      // Layer toggles are only offered when a layer other than setups can be shown at all.
      FilterSection.mapLayers => appSettings.enableRating || stravaActive,
      FilterSection.timelineLayers =>
        appSettings.enableRating || stravaActive || appSettings.enableInstallationTimeline || appSettings.enableTask,
    };

    return sections.where(enabled).toSet();
  }

  /// The layers the enabled layer sections of [sections] let the user toggle, in
  /// display order. A layer whose feature is off is not among them.
  static Set<TimelineLayer> availableLayers(
    Set<FilterSection> sections, {
    required AppSettings appSettings,
    required bool stravaActive,
  }) {
    bool featureOn(TimelineLayer layer) => switch (layer) {
      TimelineLayer.setups => true,
      TimelineLayer.activities => stravaActive,
      TimelineLayer.tasks => appSettings.enableTask,
      TimelineLayer.installations => appSettings.enableInstallationTimeline,
      TimelineLayer.feedback => appSettings.enableRating,
    };

    final enabled = enabledSections(sections, appSettings: appSettings, stravaActive: stravaActive);
    return _layersOf(enabled).where(featureOn).toSet();
  }

  /// Whether a criterion of the [sections] currently narrows what is shown.
  static bool isFiltered(
    Set<FilterSection> sections, {
    required AppRepository appRepository,
    required AppSettings appSettings,
    required bool stravaActive,
  }) => activeLabels(
    sections,
    appRepository: appRepository,
    appSettings: appSettings,
    stravaActive: stravaActive,
    l10n: englishL10n, // only whether a label exists matters
  ).isNotEmpty;

  /// One label per active criterion of the [sections], in chip order. A
  /// criterion whose feature is off is not offered, so it does not count.
  static List<String> activeLabels(
    Set<FilterSection> sections, {
    required AppRepository appRepository,
    required AppSettings appSettings,
    required bool stravaActive,
    required AppLocalizations l10n,
  }) {
    final filters = appRepository.filters;
    final enabled = enabledSections(sections, appSettings: appSettings, stravaActive: stravaActive);
    final setups = enabled.contains(FilterSection.setups);

    final dateLabel = dateRangeLabel(
      enabled.contains(FilterSection.dateRange) ? filters.dateRange : null,
      l10n,
      dateFormat: appSettings.dateFormat,
    );
    final setupTagCount = setups && appSettings.enableSetupTags ? filters.setup.tags.length : 0;
    final testSessionCount = setups && appSettings.enableRating ? filters.setup.testSessionNames.length : 0;
    final taskTagCount = enabled.contains(FilterSection.taskTags) ? filters.taskRule.tags.length : 0;
    final tagCount = setupTagCount + taskTagCount;
    final priorityCount = filters.taskRule.priorities.length;
    final activity = enabled.contains(FilterSection.activity) ? filters.activity : const ActivityFilter();
    final distanceLabel = rangeLabel(
      activity.distance,
      l10n,
      unit: appSettings.distanceUnit,
      fromBase: AppSettings.convertDistanceFromMeters,
    );
    final elevationGainLabel = rangeLabel(
      activity.elevationGain,
      l10n,
      unit: appSettings.altitudeUnit,
      fromBase: AppSettings.convertElevationFromMeters,
    );
    final weather = enabled.contains(FilterSection.weather) ? filters.weather : const WeatherFilter();
    final temperatureLabel = rangeLabel(
      weather.temperature,
      l10n,
      unit: appSettings.temperatureUnit,
      fromBase: ContextWeather.convertTemperatureFromCelsius,
    );
    final precipitationLabel = rangeLabel(
      weather.precipitation,
      l10n,
      unit: appSettings.precipitationUnit,
      fromBase: ContextWeather.convertPrecipitationFromMm,
    );
    final shownConditions = Condition.values.where(weather.shows).toList();
    final layers = availableLayers(sections, appSettings: appSettings, stravaActive: stravaActive);

    return [
      if (enabled.contains(FilterSection.bike) && filters.bikeId != null)
        appRepository.bikes[filters.bikeId]?.name ?? '',
      ?dateLabel,
      if (setups && appSettings.enableSetupBookmark && filters.setup.bookmarkedOnly) l10n.setupColumnBookmarked,
      if (tagCount > 0) l10n.filterCountTags(tagCount),
      if (testSessionCount > 0) l10n.filterCountTestSessions(testSessionCount),
      if (enabled.contains(FilterSection.taskPriority) && filters.taskRule.hasActivePriorities)
        l10n.filterCountPriorities(priorityCount),
      ?distanceLabel,
      ?elevationGainLabel,
      ?temperatureLabel,
      if (shownConditions.length == 1)
        shownConditions.single.label(l10n)
      else if (weather.hiddenConditions.isNotEmpty)
        l10n.filterCountConditions(shownConditions.length),
      if (weather.hiddenTypes.isNotEmpty)
        l10n.filterCountWeatherTypes(WeatherType.values.where(weather.showsType).length),
      ?precipitationLabel,
      if (filters.layers.isActiveFor(layers)) l10n.filterLayersActive,
    ];
  }

  /// [range] (in a base unit such as metres) in the user's [unit]: "10–50 km",
  /// "≥ 10 km" or "≤ 50 km". `null` while the range is open at both ends.
  static String? rangeLabel(
    NumericRange range,
    AppLocalizations l10n, {
    required String unit,
    required double? Function(double? value, String unit) fromBase,
  }) {
    final format = NumberFormat.decimalPattern(l10n.localeName)..maximumFractionDigits = 1;
    final min = range.min == null ? null : format.format(fromBase(range.min, unit));
    final max = range.max == null ? null : format.format(fromBase(range.max, unit));

    if (min != null && max != null) return "$min–$max $unit";
    if (min != null) return "≥ $min $unit";
    if (max != null) return "≤ $max $unit";
    return null;
  }

  /// [range] with its days in the user's [dateFormat]: "2024-05-01 – 2024-05-31",
  /// or the one date of a single day. `null` without a range.
  static String? dateRangeLabel(LocalDateRange? range, AppLocalizations l10n, {required String dateFormat}) {
    if (range == null) return null;
    final format = DateFormat(dateFormat, l10n.localeName);
    final start = format.format(range.start);
    return range.start == range.end ? start : "$start – ${format.format(range.end)}";
  }

  /// Resets every criterion the [sections] own, whether or not its feature is
  /// on. A layer that only another section offers keeps its state.
  static void clear(BuildContext context, Set<FilterSection> sections) {
    final filters = context.read<AppRepository>().filters;

    filters.batch(() {
      if (sections.contains(FilterSection.bike)) filters.toggleBike(null);
      if (sections.contains(FilterSection.dateRange)) filters.dateRange = null;
      if (sections.contains(FilterSection.setups)) filters.setup = const SetupFilter();
      filters.taskRule = filters.taskRule.copyWith(
        priorities: sections.contains(FilterSection.taskPriority) ? TaskPriority.values.toSet() : null,
        tags: sections.contains(FilterSection.taskTags) ? const {} : null,
      );
      if (sections.contains(FilterSection.activity)) filters.activity = const ActivityFilter();
      if (sections.contains(FilterSection.weather)) filters.weather = const WeatherFilter();
      filters.layers = filters.layers.copyWith(hidden: filters.layers.hidden.difference(_layersOf(sections)));
    });
  }

  static const _mapLayers = {TimelineLayer.setups, TimelineLayer.activities, TimelineLayer.feedback};

  /// Every layer the layer sections of [sections] cover, whatever the feature flags say.
  static Set<TimelineLayer> _layersOf(Set<FilterSection> sections) => {
    if (sections.contains(FilterSection.timelineLayers)) ...TimelineLayer.values,
    if (sections.contains(FilterSection.mapLayers)) ..._mapLayers,
  };
}
