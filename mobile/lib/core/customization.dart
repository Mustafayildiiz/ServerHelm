import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show IconData;

import 'strings.dart';
import 'theme/app_colors.dart';
import 'theme/app_icons.dart';
import 'turkish_text.dart';

// The names of these enums are stored on the phone, so an existing one must not change.

/// A section of screen 3 below the cards, in the usual order.
enum HomeSection {
  services(Strings.titleServices),
  chart(Strings.cpuLastDay),
  commands(Strings.recentCommands);

  const HomeSection(this.label);

  final String label;
}

/// How a card of screen 3 shows CPU, RAM and disk.
enum CardLook {
  gauge(Strings.lookGauge),
  bar(Strings.lookBar),
  number(Strings.lookNumber);

  const CardLook(this.label);

  final String label;
}

/// Size of the text with which the terminal opens.
enum TerminalSize {
  small(Strings.sizeSmall, 10),
  medium(Strings.sizeMedium, 12),
  large(Strings.sizeLarge, 15);

  const TerminalSize(this.label, this.fontSize);

  final String label;
  final double fontSize;
}

enum ServerIcon {
  hardDrives(AppIcons.hardDrives, Strings.iconHardDrives),
  laptop(AppIcons.laptop, Strings.iconLaptop),
  desktopTower(AppIcons.desktopTower, Strings.iconDesktopTower),
  house(AppIcons.house, Strings.iconHouse),
  gameController(AppIcons.gameController, Strings.iconGameController),
  filmStrip(AppIcons.filmStrip, Strings.iconFilmStrip),
  image(AppIcons.image, Strings.iconImage),
  cloud(AppIcons.cloud, Strings.iconCloud),
  database(AppIcons.database, Strings.iconDatabase),
  globe(AppIcons.globe, Strings.iconGlobe),
  code(AppIcons.code, Strings.iconCode),
  robot(AppIcons.robot, Strings.iconRobot);

  const ServerIcon(this.data, this.label);

  final IconData data;
  final String label;
}

/// What the user picked to recognise a server by.
typedef ServerLook = ({ServerIcon icon, AppAccent tint});

/// What the user changed under Ayarlar > Kişiselleştirme. Servers and services are known
/// by their id only.
@immutable
class Customization {
  const Customization({
    this.sections = HomeSection.values,
    this.hidden = const {},
    this.cardLook = CardLook.gauge,
    this.serverOrder = const [],
    this.looks = const {},
    this.pins = const {},
    this.terminalSize = TerminalSize.medium,
    this.terminalColors = TerminalColors.app,
  });

  /// Every section once, also the [hidden] ones.
  final List<HomeSection> sections;
  final Set<HomeSection> hidden;
  final CardLook cardLook;

  /// Empty until the user changes the order.
  final List<String> serverOrder;
  final Map<String, ServerLook> looks;

  /// The services of each server that are always on screen 3.
  final Map<String, List<String>> pins;
  final TerminalSize terminalSize;
  final TerminalColors terminalColors;

  /// The most services of one server that can be pinned.
  static const mostPins = 4;

  List<HomeSection> get shownSections => [
    for (final section in sections)
      if (!hidden.contains(section)) section,
  ];

  /// [items] in the order of the user. Those without a place follow as they were.
  List<T> ordered<T>(List<T> items, String Function(T item) idOf) {
    if (serverOrder.isEmpty) return items;
    final places = {for (final (i, id) in serverOrder.indexed) id: i};
    return [
      ...items.where((item) => places.containsKey(idOf(item))).toList()
        ..sort((a, b) => places[idOf(a)]!.compareTo(places[idOf(b)]!)),
      ...items.where((item) => !places.containsKey(idOf(item))),
    ];
  }

  Customization copyWith({
    List<HomeSection>? sections,
    Set<HomeSection>? hidden,
    CardLook? cardLook,
    List<String>? serverOrder,
    Map<String, ServerLook>? looks,
    Map<String, List<String>>? pins,
    TerminalSize? terminalSize,
    TerminalColors? terminalColors,
  }) => Customization(
    sections: sections ?? this.sections,
    hidden: hidden ?? this.hidden,
    cardLook: cardLook ?? this.cardLook,
    serverOrder: serverOrder ?? this.serverOrder,
    looks: looks ?? this.looks,
    pins: pins ?? this.pins,
    terminalSize: terminalSize ?? this.terminalSize,
    terminalColors: terminalColors ?? this.terminalColors,
  );
}

/// The ids of [items] by name.
List<String> idsByName<T>(
  List<T> items, {
  required String Function(T item) idOf,
  required String Function(T item) nameOf,
}) => [
  for (final item in [
    ...items,
  ]..sort((a, b) => compareTurkish(nameOf(a), nameOf(b))))
    idOf(item),
];

/// [items] after the one at [from] was moved to [to].
List<T> moved<T>(List<T> items, int from, int to) {
  final result = [...items];
  final item = result.removeAt(from);
  return result..insert(to, item);
}
