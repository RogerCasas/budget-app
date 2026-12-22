// Maps the icon names stored in the database to real Material icons.
//
// Icons must be `const` so release builds can strip unused icons from the
// icon font (this keeps the app small). That is why we store names, not codes.

import 'package:material_ui/material_ui.dart';

const categoryIcons = <String, IconData>{
  'groceries': Icons.shopping_basket,
  'restaurant': Icons.restaurant,
  'home': Icons.home,
  'bolt': Icons.bolt,
  'car': Icons.directions_car,
  'health': Icons.local_hospital,
  'shopping': Icons.shopping_bag,
  'leisure': Icons.celebration,
  'sport': Icons.fitness_center,
  'school': Icons.school,
  'coins': Icons.toll, // a stack of coins
  'other': Icons.more_horiz,
  'work': Icons.work,
  'savings': Icons.savings,
  // Extra icons for categories you create (manage categories).
  'pets': Icons.pets,
  'travel': Icons.flight,
  'gift': Icons.card_giftcard,
  'phone': Icons.smartphone,
  'subscriptions': Icons.subscriptions,
  'coffee': Icons.local_cafe,
  'kids': Icons.child_care,
  'insurance': Icons.shield,
  'taxes': Icons.account_balance,
  'clothes': Icons.checkroom,
  'beauty': Icons.spa,
  'books': Icons.menu_book,
  'games': Icons.sports_esports,
  'music': Icons.music_note,
  'tools': Icons.build,
  'garden': Icons.yard,
  'bus': Icons.directions_bus,
  'fuel': Icons.local_gas_station,
  'wallet': Icons.account_balance_wallet,
  'percent': Icons.percent,
  'refund': Icons.undo,
  'heart': Icons.favorite,
  'people': Icons.group,
};

/// Colours to pick from for a category (ARGB), readable on light and dark.
const categoryColors = <int>[
  0xFF2E7D32,
  0xFF00897B,
  0xFF0277BD,
  0xFF3949AB,
  0xFF6A1B9A,
  0xFFAD1457,
  0xFFC62828,
  0xFFEF6C00,
  0xFFF9A825,
  0xFF6D4C41,
  0xFF546E7A,
  0xFF7CB342,
];

IconData iconFor(String key) => categoryIcons[key] ?? Icons.label;
