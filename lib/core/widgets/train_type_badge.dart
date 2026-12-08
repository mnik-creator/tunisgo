// Copyright (c) 2025 mnik-creator
// Licensed under MIT — see LICENSE file
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';

/// Train type label on a search result (Intercity, Suburban, …).
///
/// Drawn in the app's Warm Gold for every type: the line colour dot next to
/// the train number already tells the lines apart. The gold is darkened in
/// the light theme so the text keeps its contrast on white.
class TrainTypeBadge extends StatelessWidget {
  const TrainTypeBadge({required this.type, super.key});
  final String type;

  static const goldDark = Color(0xFFE9A84B);
  static const goldLight = Color(0xFFB0731C);

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = dark ? goldDark : goldLight;

    final label = switch (type) {
      'EXPRESS' => loc.train_type_express,
      'INTERCITY' => loc.train_type_intercity,
      'SUBURBAN' => loc.train_type_suburban,
      'REGULAR' => loc.train_type_regular,
      _ => type,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: goldDark.withValues(alpha: dark ? 0.14 : 0.16),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          color: color,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}
