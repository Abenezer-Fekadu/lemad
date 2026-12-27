import 'package:material_ui/material_ui.dart';

/// Icons are kept by name, so that a category from a newer version still has one.
const icons = <String, IconData>{
  'food': Icons.restaurant_rounded,
  'groceries': Icons.shopping_basket_rounded,
  'transport': Icons.directions_car_rounded,
  'fuel': Icons.local_gas_station_rounded,
  'airtime': Icons.phone_iphone_rounded,
  'bills': Icons.receipt_long_rounded,
  'shopping': Icons.shopping_bag_rounded,
  'home': Icons.home_rounded,
  'health': Icons.favorite_rounded,
  'education': Icons.school_rounded,
  'fun': Icons.movie_rounded,
  'travel': Icons.flight_rounded,
  'giving': Icons.volunteer_activism_rounded,
  'government': Icons.account_balance_rounded,
  'people': Icons.people_rounded,
  'cash': Icons.payments_rounded,
  'fees': Icons.percent_rounded,
  'loan': Icons.handshake_rounded,
  'other': Icons.more_horiz_rounded,
  'salary': Icons.work_rounded,
  'business': Icons.storefront_rounded,
  'interest': Icons.trending_up_rounded,
  'refund': Icons.undo_rounded,
  'coffee': Icons.local_cafe_rounded,
  'baby': Icons.child_care_rounded,
  'pets': Icons.pets_rounded,
  'sport': Icons.fitness_center_rounded,
  'games': Icons.sports_esports_rounded,
  'music': Icons.headphones_rounded,
  'books': Icons.menu_book_rounded,
  'clothes': Icons.checkroom_rounded,
  'beauty': Icons.content_cut_rounded,
  'tools': Icons.build_rounded,
  'water': Icons.water_drop_rounded,
  'power': Icons.bolt_rounded,
  'internet': Icons.wifi_rounded,
  'gift': Icons.card_giftcard_rounded,
  'saving': Icons.savings_rounded,
  'farm': Icons.agriculture_rounded,
  'church': Icons.church_rounded,
  'mosque': Icons.mosque_rounded,
  'star': Icons.star_rounded,
  // Of notes.
  'trend': Icons.show_chart_rounded,
  'up': Icons.arrow_upward_rounded,
  'down': Icons.arrow_downward_rounded,
  'save': Icons.savings_rounded,
  'warn': Icons.priority_high_rounded,
  'forecast': Icons.auto_graph_rounded,
  'calendar': Icons.calendar_today_rounded,
  'repeat': Icons.repeat_rounded,
  'calm': Icons.spa_rounded,
};

const _notes = {'trend', 'up', 'down', 'save', 'warn', 'forecast', 'calendar', 'repeat', 'calm'};
final categoryIcons = [
  for (final k in icons.keys)
    if (!_notes.contains(k)) k,
];

IconData iconOf(String name) => icons[name] ?? Icons.label_rounded;
