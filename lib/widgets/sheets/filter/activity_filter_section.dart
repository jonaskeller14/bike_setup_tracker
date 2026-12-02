import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/l10n.dart';
import '../../../models/app_settings.dart';
import '../../../models/strava/activity_bounds.dart';
import '../../../repositories/app_repository.dart';
import '../../../utils/slider_bounds.dart';
import '../../text/sheet_section_title.dart';
import 'filter_range_slider.dart';

class ActivityFilterSection extends StatelessWidget {
  const ActivityFilterSection({super.key});

  @override
  Widget build(BuildContext context) {
    final filters = context.watch<AppRepository>().filters;
    final bounds = context.select<AppRepository, ActivityBounds>((r) => r.activityBounds);
    final distanceUnit = context.select<AppSettings, String>((s) => s.distanceUnit);
    final altitudeUnit = context.select<AppSettings, String>((s) => s.altitudeUnit);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetSectionTitle(title: context.l10n.filterActivitiesTitle),
        UnitRangeFilter(
          label: context.l10n.filterDistance,
          range: filters.activity.distance,
          unit: distanceUnit,
          track: sliderBounds(
            AppSettings.convertDistanceFromMeters(bounds.maxDistance, distanceUnit),
            fallbackMax: distanceUnit == 'mi' ? 100 : 150,
          ),
          fromBase: AppSettings.convertDistanceFromMeters,
          toBase: AppSettings.convertDistanceToMeters,
          onChanged: (range) => filters.activity = filters.activity.copyWith(distance: range),
        ),
        UnitRangeFilter(
          label: context.l10n.filterElevationGain,
          range: filters.activity.elevationGain,
          unit: altitudeUnit,
          track: sliderBounds(
            AppSettings.convertElevationFromMeters(bounds.maxElevationGain, altitudeUnit),
            fallbackMax: altitudeUnit == 'ft' ? 10000 : 3000,
          ),
          fromBase: AppSettings.convertElevationFromMeters,
          toBase: AppSettings.convertElevationToMeters,
          onChanged: (range) => filters.activity = filters.activity.copyWith(elevationGain: range),
        ),
      ],
    );
  }
}
