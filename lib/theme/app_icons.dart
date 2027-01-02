import 'package:flutter/material.dart';

import 'dhadda_icons.g.dart';

/// Dhadda icon language: one hand-picked set (MingCute, plus a few drawn for
/// Dhadda) in our own small font. Things are solid: categories, accounts,
/// payments, events. Actions are thin lines, and turn solid on a tinted tile
/// ([AppIcon] inside an `AppIconTile`). Drawings live in design/icons.
/// Sizes: micro 14, chip 16, row 20, nav 22, account/hero 26.
class AppIcons {
  AppIcons._();

  // Navigation and chrome
  static const IconData back = DhaddaIcons.arrowBack;
  static const IconData chevronRight = DhaddaIcons.chevronRight;
  static const IconData chevronLeft = DhaddaIcons.chevronLeft;
  static const IconData chevronDown = DhaddaIcons.keyboardArrowDown;
  static const IconData chevronUp = DhaddaIcons.keyboardArrowUp;
  static const IconData moreVertical = DhaddaIcons.moreVert;
  static const IconData moreHorizontal = DhaddaIcons.moreHoriz;
  static const IconData close = DhaddaIcons.close;
  static const IconData selectAll = DhaddaIcons.selectAll;
  static const IconData add = DhaddaIcons.add;
  static const IconData check = DhaddaIcons.check;
  static const IconData search = DhaddaIcons.search;
  static const IconData searchOff = DhaddaIcons.searchOff;
  static const IconData filter = DhaddaIcons.tune;
  static const IconData tune = DhaddaIcons.tune;
  static const IconData checklist = DhaddaIcons.checklist;
  static const IconData sort = DhaddaIcons.swapVert;
  static const IconData dragHandle = DhaddaIcons.dragHandle;
  static const IconData restart = DhaddaIcons.restartAlt;

  // Actions
  static const IconData edit = DhaddaIcons.edit;
  static const IconData delete = DhaddaIcons.deleteOutline;
  static const IconData deleteForever = DhaddaIcons.deleteForever;
  static const IconData share = DhaddaIcons.iosShare;
  static const IconData copy = DhaddaIcons.copyAll;
  static const IconData upload = DhaddaIcons.upload;
  static const IconData download = DhaddaIcons.download;
  static const IconData archive = DhaddaIcons.archive;
  static const IconData merge = DhaddaIcons.mergeType;
  static const IconData split = DhaddaIcons.callSplit;
  static const IconData refresh = DhaddaIcons.refresh;
  static const IconData repayment = DhaddaIcons.replay;
  static const IconData topUp = DhaddaIcons.addCircleOutline;
  static const IconData minus = DhaddaIcons.remove;
  static const IconData pin = DhaddaIcons.pushPin;
  static const IconData stop = DhaddaIcons.stopCircle;
  static const IconData backspace = DhaddaIcons.backspace;

  // Money and meaning
  static const IconData arrowOut = DhaddaIcons.northEast;
  static const IconData arrowIn = DhaddaIcons.southWest;
  static const IconData radioOn = DhaddaIcons.checkCircle;
  static const IconData radioOff = DhaddaIcons.radioButtonUnchecked;
  static const IconData income = DhaddaIcons.trendingUp;
  static const IconData expense = DhaddaIcons.trendingDown;
  static const IconData arrowUp = DhaddaIcons.arrowUpward;
  static const IconData arrowDown = DhaddaIcons.arrowDownward;
  static const IconData receipt = DhaddaIcons.receiptLong;
  static const IconData pieChart = DhaddaIcons.pieChartOutline;
  static const IconData insightChart = DhaddaIcons.insertChart;
  static const IconData sparkle = DhaddaIcons.autoAwesome;
  static const IconData loan = DhaddaIcons.handshake;
  static const IconData currency = DhaddaIcons.currencyExchange;

  // Fields and forms
  static const IconData calendar = DhaddaIcons.calendarMonth;
  static const IconData time = DhaddaIcons.schedule;
  static const IconData note = DhaddaIcons.notes;
  static const IconData merchant = DhaddaIcons.storefront;
  static const IconData event = DhaddaIcons.event;
  static const IconData person = DhaddaIcons.personOutline;
  static const IconData personAdd = DhaddaIcons.personAdd;
  static const IconData group = DhaddaIcons.groups;
  // A group type opens its editor on these, so they are Material icons like
  // every other code point the app can store.
  static const IconData groupTrip = Icons.flight_outlined;
  static const IconData groupHome = Icons.home_outlined;
  static const IconData groupCouple = Icons.favorite_border;
  static const IconData groupFamily = Icons.family_restroom_outlined;
  static const IconData groupOffice = Icons.work_outline_rounded;
  static const IconData groupParty = Icons.celebration_outlined;
  // "Other" looks the same here as in the categories.
  static const IconData groupOther = Icons.category_outlined;
  static const IconData account = DhaddaIcons.accountBalanceLine;
  static const IconData category = DhaddaIcons.categoryLine;
  static const IconData reminder = DhaddaIcons.notificationsNone;

  // Plan and bills
  static const IconData plan = DhaddaIcons.eventNote;
  static const IconData bill = DhaddaIcons.eventRepeat;
  static const IconData monthlyPlan = DhaddaIcons.savings;
  static const IconData review = DhaddaIcons.eventAvailable;
  static const IconData goal = DhaddaIcons.savings;
  static const IconData skip = DhaddaIcons.eventBusy;
  static const IconData pay = DhaddaIcons.paymentsLine;
  static const IconData lateReminder = DhaddaIcons.notificationsActive;

  // Media
  static const IconData camera = DhaddaIcons.photoCamera;
  static const IconData gallery = DhaddaIcons.photoLibrary;
  static const IconData image = DhaddaIcons.image;
  static const IconData attachment = DhaddaIcons.attachFile;
  static const IconData addPhoto = DhaddaIcons.addAPhoto;
  static const IconData pdf = DhaddaIcons.pictureAsPdf;
  static const IconData zoomIn = DhaddaIcons.zoomIn;
  static const IconData zoomOut = DhaddaIcons.zoomOut;

  // Security, sync, settings
  static const IconData lock = DhaddaIcons.lockOutline;
  static const IconData fingerprint = DhaddaIcons.fingerprint;
  static const IconData lockOpen = DhaddaIcons.lockOpen;
  static const IconData password = DhaddaIcons.password;
  static const IconData shield = DhaddaIcons.shield;
  static const IconData newReleases = DhaddaIcons.newReleases;
  static const IconData licences = DhaddaIcons.description;
  static const IconData visible = DhaddaIcons.visibility;
  static const IconData hidden = DhaddaIcons.visibilityOff;
  static const IconData sync = DhaddaIcons.sync;
  static const IconData link = DhaddaIcons.link;
  static const IconData linkOff = DhaddaIcons.linkOff;
  static const IconData qr = DhaddaIcons.qrCode2;
  static const IconData qrScan = DhaddaIcons.qrCodeScanner;
  static const IconData wifi = DhaddaIcons.wifi;
  static const IconData offline = DhaddaIcons.wifiOff;
  static const IconData computer = DhaddaIcons.laptopMac;
  static const IconData theme = DhaddaIcons.brightness6;
  static const IconData palette = DhaddaIcons.palette;
  static const IconData pureBlack = DhaddaIcons.darkMode;
  static const IconData wallpaper = DhaddaIcons.wallpaper;
  static const IconData widgets = DhaddaIcons.widgets;
  static const IconData customize = DhaddaIcons.dashboardCustomize;
  static const IconData stacked = DhaddaIcons.layers;
  static const IconData putIn = DhaddaIcons.addCircleOutline;
  static const IconData takeOut = DhaddaIcons.removeCircleOutline;
  static const IconData widgetToday = DhaddaIcons.today;
  static const IconData widgetQuickAdd = DhaddaIcons.addCircleOutline;
  static const IconData widgetStrip = DhaddaIcons.viewWeek;
  static const IconData widgetRecent = DhaddaIcons.history;
  static const IconData widgetPeople = DhaddaIcons.peopleOutline;
  static const IconData widgetWeek = DhaddaIcons.showChart;
  static const IconData backup = DhaddaIcons.backup;
  static const IconData autoBackup = DhaddaIcons.update;
  static const IconData folder = DhaddaIcons.folder;
  static const IconData sms = DhaddaIcons.sms;
  static const IconData statement = DhaddaIcons.tableView;
  static const IconData question = DhaddaIcons.helpOutline;
  static const IconData mail = DhaddaIcons.localPostOffice;
  static const IconData phone = DhaddaIcons.phoneAndroid;
  static const IconData block = DhaddaIcons.block;
  static const IconData wallet = DhaddaIcons.accountBalanceWallet;
  static const IconData movedMoney = DhaddaIcons.swapHoriz;
  static const IconData cashMachine = DhaddaIcons.localAtm;
  static const IconData info = DhaddaIcons.info;
  static const IconData warning = DhaddaIcons.warningAmber;

  /// The tabs, in bar order: a line at rest, solid when open.
  static const List<({IconData rest, IconData open})> tabs = [
    (rest: DhaddaIcons.navHome, open: DhaddaIcons.navHomeSolid),
    (rest: DhaddaIcons.navHistory, open: DhaddaIcons.navHistorySolid),
    (rest: DhaddaIcons.navInsights, open: DhaddaIcons.navInsightsSolid),
    (rest: DhaddaIcons.navLedger, open: DhaddaIcons.navLedgerSolid),
  ];

  /// The custom "All Accounts" glyph (open tray under two stacked lines), for
  /// the computer page. The phone draws the same shapes itself: `AccountAllGlyph`.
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

/// The drawing for [glyph] in Dhadda's own icon font. Anything the font does
/// not have, and an icon that is already one of its drawings, comes back as it
/// is. [solid] turns a line drawing into its solid twin.
IconData drawnIcon(IconData glyph, {bool solid = false}) {
  final art = glyph.fontFamily == 'MaterialIcons'
      ? kDhaddaArt[glyph.codePoint] ?? glyph
      : glyph;
  if (!solid || art.fontFamily != DhaddaIcons.family) return art;
  return kDhaddaSolid[art.codePoint] ?? art;
}

/// Render-time helper for every category / event / account / payment glyph:
/// always the solid drawing. The stored code point, key or emoji string is
/// never rewritten; only what reaches the canvas changes, so never store or
/// compare the result. Use [upgradeLegacyIcon] for that.
IconData renderIcon(IconData glyph) => drawnIcon(glyph, solid: true);

/// Same render-time rule for payment methods.
IconData renderPaymentIcon(String? type) => renderIcon(paymentIcon(type));
