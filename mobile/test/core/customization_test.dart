import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/customization.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/core/turkish_text.dart';
import 'package:serverhelm/services/customization_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<Customization> read(Map<String, Object> stored) async {
    SharedPreferences.setMockInitialValues(stored);
    return (await CustomizationStore.open()).read();
  }

  void expectSame(Customization actual, Customization expected) {
    expect(actual.sections, expected.sections);
    expect(actual.hidden, expected.hidden);
    expect(actual.cardLook, expected.cardLook);
    expect(actual.serverOrder, expected.serverOrder);
    expect(actual.looks, expected.looks);
    expect(actual.pins, expected.pins);
    expect(actual.terminalSize, expected.terminalSize);
    expect(actual.terminalColors, expected.terminalColors);
  }

  test('everything comes back as it was written', () async {
    const value = Customization(
      sections: [HomeSection.commands, HomeSection.services, HomeSection.chart],
      hidden: {HomeSection.chart},
      cardLook: CardLook.bar,
      serverOrder: ['b', 'a'],
      looks: {'a': (icon: ServerIcon.robot, tint: AppAccent.pink)},
      pins: {
        'a': ['2', '1'],
      },
      terminalSize: TerminalSize.large,
      terminalColors: TerminalColors.paper,
    );
    SharedPreferences.setMockInitialValues({});
    final store = await CustomizationStore.open();
    await store.write(value);
    expectSame((await CustomizationStore.open()).read(), value);
    await const CustomizationStore(null).write(value);
    expectSame(const CustomizationStore(null).read(), const Customization());
  });

  test('a damaged value becomes its default and leaves the others', () async {
    expectSame(
      await read({
        'custom.sections': '["commands","weather","commands"]',
        'custom.hidden': '{',
        'custom.cardLook': 3,
        'custom.serverOrder': '["a",1,"a","b"]',
        'custom.looks':
            '{"a":["robot","gold"],"b":["laptop","teal"],"c":"robot"}',
        'custom.pins': '{"a":["1","2","3","4","5"],"b":[],"c":7}',
        'custom.terminalSize': 'huge',
        'custom.terminalColors': 'green',
      }),
      const Customization(
        sections: [
          HomeSection.commands,
          HomeSection.services,
          HomeSection.chart,
        ],
        serverOrder: ['a', 'b'],
        looks: {'b': (icon: ServerIcon.laptop, tint: AppAccent.teal)},
        pins: {
          'a': ['1', '2', '3', '4'],
        },
        terminalColors: TerminalColors.green,
      ),
    );
    expectSame(
      await read({'custom.looks': '[]', 'custom.pins': '"a"'}),
      const Customization(),
    );
  });

  test('items without a place follow in their own order', () {
    List<String> order(List<String> places) =>
        Customization(serverOrder: places)
            .ordered(['a', 'b', 'c', 'd'], (item) => item);
    expect(order([]), ['a', 'b', 'c', 'd']);
    expect(order(['gone', 'c', 'a']), ['c', 'a', 'b', 'd']);
  });

  test('moves an item up and down', () {
    expect(moved(['a', 'b', 'c'], 0, 1), ['b', 'a', 'c']);
    expect(moved(['a', 'b', 'c'], 0, 2), ['b', 'c', 'a']);
    expect(moved(['a', 'b', 'c'], 2, 0), ['c', 'a', 'b']);
  });

  test('names are in the order of the Turkish alphabet', () {
    final names = ['Zeytin', 'çam', 'Cam', 'ışık', 'İnci', 'Şam', 'su', '2. ev']
      ..sort(compareTurkish);
    expect(names, [
      '2. ev',
      'Cam',
      'çam',
      'ışık',
      'İnci',
      'su',
      'Şam',
      'Zeytin',
    ]);
  });
}
