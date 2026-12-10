import 'package:flutter/material.dart';

/// The colours and icons a category can use (FR-19). Icons are stored by key
/// so the data stays platform-neutral and can sync.
abstract final class CategoryStyle {
  static const colors = <int>[
    0xFFEA6A3A, // tangerine
    0xFF4C7DF0, // blue
    0xFF8A5CF5, // violet
    0xFF2FB37A, // green
    0xFFF2A93B, // amber
    0xFFEF5D5D, // red
    0xFF22AFC4, // cyan
    0xFFE35FA3, // pink
    0xFF9C7A54, // brown
    0xFF7D8590, // slate
  ];

  /// The first palette (before the redesign) mapped to its new tones, so
  /// categories saved with an old colour still match the rest of the app.
  static const _legacy = <int, int>{
    0xFF2E7D6B: 0xFF2FB37A,
    0xFF1E88E5: 0xFF4C7DF0,
    0xFF8E24AA: 0xFF8A5CF5,
    0xFFE53935: 0xFFEF5D5D,
    0xFFFB8C00: 0xFFEA6A3A,
    0xFFF9A825: 0xFFF2A93B,
    0xFF6D4C41: 0xFF9C7A54,
    0xFF546E7A: 0xFF7D8590,
    0xFFD81B60: 0xFFE35FA3,
    0xFF00897B: 0xFF22AFC4,
  };

  /// Display colour for a stored category colour.
  static Color color(int argb) => Color(_legacy[argb] ?? argb);

  static const icons = <String, IconData>{
    'work': Icons.work_rounded,
    'study': Icons.school_rounded,
    'health': Icons.favorite_rounded,
    'fitness': Icons.fitness_center_rounded,
    'personal': Icons.person_rounded,
    'home': Icons.home_rounded,
    'family': Icons.groups_rounded,
    'faith': Icons.self_improvement_rounded,
    'shopping': Icons.shopping_bag_rounded,
    'finance': Icons.account_balance_wallet_rounded,
    'travel': Icons.directions_bus_rounded,
    'other': Icons.label_rounded,
  };

  static IconData icon(String? key) => icons[key] ?? Icons.label_rounded;
}

/// Starter categories created at the end of onboarding.
class DefaultCategory {
  const DefaultCategory(this.en, this.am, this.color, this.icon);
  final String en;
  final String am;
  final int color;
  final String icon;

  String name(String language) => language == 'am' ? am : en;

  static const all = [
    DefaultCategory('Work', 'ሥራ', 0xFF4C7DF0, 'work'),
    DefaultCategory('Study', 'ትምህርት', 0xFF8A5CF5, 'study'),
    DefaultCategory('Health', 'ጤና', 0xFF2FB37A, 'health'),
    DefaultCategory('Personal', 'የግል', 0xFFEA6A3A, 'personal'),
  ];
}
