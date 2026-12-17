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
};

IconData iconFor(String key) => categoryIcons[key] ?? Icons.label;
