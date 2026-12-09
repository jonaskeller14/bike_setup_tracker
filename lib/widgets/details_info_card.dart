import 'package:flutter/material.dart';

/// The read-only facts of a bike or component overview (rider, Strava gear,
/// where it is mounted, notes, …) as dense rows in one outlined card.
class DetailsInfoCard extends StatelessWidget {
  final List<Widget> rows;

  const DetailsInfoCard({super.key, required this.rows});

  @override
  Widget build(BuildContext context) {
    return Card.outlined(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(mainAxisSize: MainAxisSize.min, children: rows),
    );
  }
}
