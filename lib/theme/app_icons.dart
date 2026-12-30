import 'package:flutter/material.dart';

/// Dhadda icon language: Material glyphs already used by the app, 24dp grid,
/// weight 400 everywhere, including "All Accounts". Plain shapes with no
/// outlined form (chevrons, arrows, close, add) keep their existing glyph;
/// no new `_rounded` variants are introduced.
/// Sizes: micro 14, chip 16, row 20, nav 22, account/hero 26.
class AppIcons {
  AppIcons._();

  // Navigation and chrome
  static const IconData back = Icons.arrow_back;
  static const IconData chevronRight = Icons.chevron_right;
  static const IconData chevronLeft = Icons.chevron_left;
  static const IconData chevronDown = Icons.keyboard_arrow_down;
  static const IconData chevronUp = Icons.keyboard_arrow_up;
  static const IconData moreVertical = Icons.more_vert;
  static const IconData moreHorizontal = Icons.more_horiz;
  static const IconData close = Icons.close;
  static const IconData selectAll = Icons.select_all;
  static const IconData add = Icons.add;
  static const IconData check = Icons.check;
  static const IconData search = Icons.search;
  static const IconData searchOff = Icons.search_off;
  static const IconData filter = Icons.tune;
  static const IconData tune = Icons.tune;
  static const IconData checklist = Icons.checklist;
  static const IconData filterOff = Icons.filter_alt_off_outlined;
  static const IconData sort = Icons.swap_vert;
  static const IconData dragHandle = Icons.drag_handle;
  static const IconData restart = Icons.restart_alt;

  // Actions
  static const IconData edit = Icons.edit_outlined;
  static const IconData delete = Icons.delete_outline;
  static const IconData deleteForever = Icons.delete_forever_outlined;
  static const IconData share = Icons.ios_share;
  static const IconData copy = Icons.copy_all_outlined;
  static const IconData upload = Icons.upload_outlined;
  static const IconData download = Icons.download_outlined;
  static const IconData archive = Icons.archive_outlined;
  static const IconData merge = Icons.merge_type;
  static const IconData split = Icons.call_split;
  static const IconData refresh = Icons.refresh;
  static const IconData repayment = Icons.replay;
  static const IconData topUp = Icons.add_circle_outline;
  static const IconData minus = Icons.remove;
  static const IconData pin = Icons.push_pin_outlined;
  static const IconData stop = Icons.stop_circle_outlined;
  static const IconData backspace = Icons.backspace_outlined;

  // Money and meaning
  static const IconData arrowOut = Icons.north_east;
  static const IconData arrowIn = Icons.south_west;
  static const IconData radioOn = Icons.check_circle;
  static const IconData radioOff = Icons.radio_button_unchecked;
  static const IconData income = Icons.trending_up;
  static const IconData expense = Icons.trending_down;
  static const IconData arrowUp = Icons.arrow_upward;
  static const IconData arrowDown = Icons.arrow_downward;
  static const IconData compare = Icons.compare_arrows;
  static const IconData receipt = Icons.receipt_long_outlined;
  static const IconData pieChart = Icons.pie_chart_outline;
  static const IconData insightChart = Icons.insert_chart_outlined;
  static const IconData sparkle = Icons.auto_awesome_outlined;
  static const IconData loan = Icons.handshake_outlined;
  static const IconData currency = Icons.currency_exchange_outlined;

  // Fields and forms
  static const IconData calendar = Icons.calendar_month_outlined;
  static const IconData time = Icons.schedule;
  static const IconData note = Icons.notes_outlined;
  static const IconData merchant = Icons.storefront_outlined;
  static const IconData event = Icons.event_outlined;
  static const IconData person = Icons.person_outline_rounded;
  static const IconData group = Icons.groups_outlined;
  static const IconData groupTrip = Icons.flight_outlined;
  static const IconData groupHome = Icons.home_outlined;
  static const IconData groupCouple = Icons.favorite_border;
  static const IconData groupFamily = Icons.family_restroom_outlined;
  static const IconData groupOffice = Icons.work_outline_rounded;
  static const IconData groupParty = Icons.celebration_outlined;
  static const IconData groupOther = Icons.more_horiz;
  static const IconData category = Icons.category_outlined;
  static const IconData reminder = Icons.notifications_none_outlined;

  // Plan and bills
  static const IconData plan = Icons.event_note_outlined;
  static const IconData bill = Icons.event_repeat_outlined;
  static const IconData monthlyPlan = Icons.savings_outlined;
  static const IconData review = Icons.event_available_outlined;
  static const IconData goal = Icons.savings_outlined;
  static const IconData allPaid = Icons.done_all;
  static const IconData skip = Icons.event_busy_outlined;
  static const IconData pay = Icons.payments_outlined;
  static const IconData lateReminder = Icons.notifications_active_outlined;

  // Media
  static const IconData camera = Icons.photo_camera_outlined;
  static const IconData gallery = Icons.photo_library_outlined;
  static const IconData image = Icons.image_outlined;
  static const IconData attachment = Icons.attach_file;
  static const IconData addPhoto = Icons.add_a_photo_outlined;

  // Security, sync, settings
  static const IconData lock = Icons.lock_outline;
  static const IconData fingerprint = Icons.fingerprint;
  static const IconData lockOpen = Icons.lock_open_outlined;
  static const IconData password = Icons.password;
  static const IconData shield = Icons.shield_outlined;
  static const IconData newReleases = Icons.new_releases_outlined;
  static const IconData licences = Icons.description_outlined;
  static const IconData visible = Icons.visibility_outlined;
  static const IconData hidden = Icons.visibility_off_outlined;
  static const IconData sync = Icons.sync;
  static const IconData link = Icons.link;
  static const IconData linkOff = Icons.link_off;
  static const IconData qr = Icons.qr_code_2_outlined;
  static const IconData qrScan = Icons.qr_code_scanner;
  static const IconData wifi = Icons.wifi;
  static const IconData offline = Icons.wifi_off_outlined;
  static const IconData computer = Icons.laptop_mac_outlined;
  static const IconData theme = Icons.brightness_6_outlined;
  static const IconData palette = Icons.palette_outlined;
  static const IconData pureBlack = Icons.dark_mode_outlined;
  static const IconData wallpaper = Icons.wallpaper_outlined;
  static const IconData widgets = Icons.widgets_outlined;
  static const IconData customize = Icons.dashboard_customize_outlined;
  static const IconData stacked = Icons.layers_outlined;
  static const IconData putIn = Icons.add_circle_outline;
  static const IconData takeOut = Icons.remove_circle_outline;
  static const IconData widgetToday = Icons.today_outlined;
  static const IconData widgetQuickAdd = Icons.add_circle_outline;
  static const IconData widgetStrip = Icons.view_week_outlined;
  static const IconData widgetRecent = Icons.history;
  static const IconData widgetPeople = Icons.people_outline;
  static const IconData widgetWeek = Icons.show_chart;
  static const IconData backup = Icons.backup_outlined;
  static const IconData autoBackup = Icons.update;
  static const IconData folder = Icons.folder_outlined;
  static const IconData sms = Icons.sms_outlined;
  static const IconData statement = Icons.table_view_outlined;
  static const IconData question = Icons.help_outline;
  static const IconData block = Icons.block_outlined;
  static const IconData wallet = Icons.account_balance_wallet_outlined;
  static const IconData movedMoney = Icons.swap_horiz;
  static const IconData cashMachine = Icons.local_atm_outlined;
  static const IconData info = Icons.info_outlined;
  static const IconData warning = Icons.warning_amber_rounded;

  // Custom SVG nav assets (use on phone AND wide layout)
  static const String navHome = 'assets/icons/nav_home.svg';
  static const String navHistory = 'assets/icons/nav_history.svg';
  static const String navInsights = 'assets/icons/nav_insights.svg';
  static const String navLedger = 'assets/icons/nav_ledger.svg';
  static const String navLent = 'assets/icons/nav_lent.svg';

  /// The custom "All Accounts" glyph (open tray under two stacked lines).
  static const String accountAll = 'assets/icons/account_all.svg';
}

/// One payment glyph per type, on every screen. `ewallet` and `wallet` share
/// the AccountIcon wallet glyph; cash uses payments_outlined; the bank glyph
/// stays account_balance_outlined. The separate "All Accounts" selection uses
/// the custom account_all.svg and never a payment glyph.
IconData paymentIcon(String? type) => switch (type) {
      'cash' => Icons.payments_outlined,
      'bank' => Icons.account_balance_outlined,
      'card' => Icons.credit_card_outlined,
      'ewallet' || 'wallet' => Icons.account_balance_wallet_outlined,
      'other' => Icons.account_circle_outlined,
      _ => Icons.payments_outlined,
    };

/// Category / event picker: 4 pages x 10, then 4 pages x 12 (money and
/// banking, bills and home, food and shopping, life and travel). Page 1
/// essentials, 2 transport and travel, 3 health and lifestyle, 4 people,
/// money and other. The form grid re-pages the flat list 12 at a time.
const List<List<IconData>> kCategoryIconPages = [
  [
    Icons.restaurant_outlined,
    Icons.coffee_outlined,
    Icons.shopping_cart_outlined,
    Icons.shopping_bag_outlined,
    Icons.home_outlined,
    Icons.bolt_outlined,
    Icons.water_drop_outlined,
    Icons.wifi_rounded,
    Icons.phone_android_outlined,
    Icons.receipt_long_outlined,
  ],
  [
    Icons.directions_bus_outlined,
    Icons.directions_car_outlined,
    Icons.local_gas_station_outlined,
    Icons.train_outlined,
    Icons.flight_outlined,
    Icons.hotel_outlined,
    Icons.beach_access_outlined,
    Icons.two_wheeler_outlined,
    Icons.local_taxi_outlined,
    Icons.map_outlined,
  ],
  [
    Icons.local_hospital_outlined,
    Icons.medication_outlined,
    Icons.fitness_center_outlined,
    Icons.spa_outlined,
    Icons.school_outlined,
    Icons.menu_book_outlined,
    Icons.movie_outlined,
    Icons.music_note_outlined,
    Icons.sports_soccer_outlined,
    Icons.sports_esports_outlined,
  ],
  [
    Icons.pets_outlined,
    Icons.child_care_outlined,
    Icons.celebration_outlined,
    Icons.card_giftcard_outlined,
    Icons.savings_outlined,
    Icons.work_outline_rounded,
    Icons.build_outlined,
    Icons.volunteer_activism_outlined,
    Icons.favorite_border,
    Icons.category_outlined,
  ],
  // Money and banking
  [
    Icons.account_balance_wallet_outlined,
    Icons.payments_outlined,
    Icons.credit_card_outlined,
    Icons.account_balance_outlined,
    Icons.attach_money_outlined,
    Icons.currency_exchange_outlined,
    Icons.request_quote_outlined,
    Icons.trending_up_outlined,
    Icons.show_chart_outlined,
    Icons.handshake_outlined,
    Icons.redeem_outlined,
    Icons.sell_outlined,
  ],
  // Bills and home
  [
    Icons.real_estate_agent_outlined,
    Icons.propane_tank_outlined,
    Icons.electrical_services_outlined,
    Icons.plumbing_outlined,
    Icons.cleaning_services_outlined,
    Icons.tv_outlined,
    Icons.router_outlined,
    Icons.subscriptions_outlined,
    Icons.autorenew_outlined,
    Icons.chair_outlined,
    Icons.kitchen_outlined,
    Icons.local_laundry_service_outlined,
  ],
  // Food and shopping
  [
    Icons.fastfood_outlined,
    Icons.ramen_dining_outlined,
    Icons.bakery_dining_outlined,
    Icons.icecream_outlined,
    Icons.local_bar_outlined,
    Icons.cake_outlined,
    Icons.checkroom_outlined,
    Icons.content_cut_outlined,
    Icons.local_florist_outlined,
    Icons.devices_outlined,
    Icons.headphones_outlined,
    Icons.storefront_outlined,
  ],
  // Life and travel
  [
    Icons.health_and_safety_outlined,
    Icons.local_pharmacy_outlined,
    Icons.temple_hindu_outlined,
    Icons.family_restroom_outlined,
    Icons.elderly_outlined,
    Icons.local_parking_outlined,
    Icons.local_shipping_outlined,
    Icons.local_post_office_outlined,
    Icons.agriculture_outlined,
    Icons.hiking_outlined,
    Icons.park_outlined,
    Icons.gavel_outlined,
  ],
];

/// Render-time upgrade for icons already stored as filled Material code
/// points (the old kIconChoices and default categories). Never rewrite
/// stored values. Unknown code points are returned unchanged.
final Map<int, IconData> _legacyUpgrade = {
  Icons.restaurant.codePoint: Icons.restaurant_outlined,
  Icons.directions_bus.codePoint: Icons.directions_bus_outlined,
  Icons.local_gas_station.codePoint: Icons.local_gas_station_outlined,
  Icons.home.codePoint: Icons.home_outlined,
  Icons.shopping_bag.codePoint: Icons.shopping_bag_outlined,
  Icons.receipt_long.codePoint: Icons.receipt_long_outlined,
  Icons.favorite.codePoint: Icons.favorite_border,
  Icons.category.codePoint: Icons.category_outlined,
  Icons.flight.codePoint: Icons.flight_outlined,
  Icons.hotel.codePoint: Icons.hotel_outlined,
  Icons.coffee.codePoint: Icons.coffee_outlined,
  Icons.shopping_cart.codePoint: Icons.shopping_cart_outlined,
  Icons.directions_car.codePoint: Icons.directions_car_outlined,
  Icons.train.codePoint: Icons.train_outlined,
  Icons.local_hospital.codePoint: Icons.local_hospital_outlined,
  Icons.school.codePoint: Icons.school_outlined,
  Icons.sports_soccer.codePoint: Icons.sports_soccer_outlined,
  Icons.movie.codePoint: Icons.movie_outlined,
  Icons.music_note.codePoint: Icons.music_note_outlined,
  Icons.pets.codePoint: Icons.pets_outlined,
  Icons.fitness_center.codePoint: Icons.fitness_center_outlined,
  Icons.work.codePoint: Icons.work_outline_rounded,
  Icons.savings.codePoint: Icons.savings_outlined,
  Icons.celebration.codePoint: Icons.celebration_outlined,
};

final Map<int, IconData> _legacyUpgradeTargetByCode = {
  for (final target in _legacyUpgrade.values) target.codePoint: target,
};

/// The upgraded glyph for [codePoint] when it is one of the legacy targets,
/// else null. Used by the shared stored-icon resolver.
IconData? legacyUpgradeTargetFor(int codePoint) =>
    _legacyUpgradeTargetByCode[codePoint];

/// Test hook: every glyph [upgradeLegacyIcon] can produce from a legacy code
/// point, so picker coverage can be asserted without exposing the map.
Set<IconData> get legacyUpgradeTargets => _legacyUpgrade.values.toSet();

IconData upgradeLegacyIcon(IconData icon) {
  if (icon.fontFamily != 'MaterialIcons') return icon;
  return _legacyUpgrade[icon.codePoint] ?? icon;
}

/// Render-time helper for every category / event / payment glyph. The stored
/// code point, key or emoji string is never rewritten; only the IconData that
/// reaches the canvas is upgraded. Unknown glyphs come back unchanged.
IconData renderIcon(IconData glyph) => upgradeLegacyIcon(glyph);

/// Same render-time rule for payment methods.
IconData renderPaymentIcon(String? type) =>
    upgradeLegacyIcon(paymentIcon(type));
