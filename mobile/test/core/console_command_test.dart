import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/console_command.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/core/turkish_text.dart';
import 'package:serverhelm/models/json.dart';
import 'package:serverhelm/models/models.dart';

import '../support/server_http.dart';

Service _service(
  String name, {
  String status = 'running',
  List<String> capabilities = allServiceCapabilities,
}) => Service.fromJson(
  Json(
    serviceJson(
      'id-$name',
      name: name,
      status: status,
      capabilities: capabilities,
    ),
  ),
);

void main() {
  test('I, İ, ı and i are the same letter', () {
    for (final text in ['LIST', 'LİST', 'lıst', 'list', 'Lİst']) {
      expect(foldTurkish(text), 'list');
    }
    expect(foldTurkish('Şarkı ÇALAR'), 'şarki çalar');
  });

  group('a typed line', () {
    test('has a command and the name of a service', () {
      for (final (line, verb, service) in [
        ('status', ConsoleVerb.status, ''),
        ('  help  ', ConsoleVerb.help, ''),
        ('RESTART cs2', ConsoleVerb.restart, 'cs2'),
        ('LIST', null, ''),
        ('lıst', null, ''),
        ('STOP\tcs2 ', ConsoleVerb.stop, 'cs2'),
        ('logs  Oyun Sunucusu 2 ', ConsoleVerb.logs, 'Oyun Sunucusu 2'),
        ('reboot now', null, 'now'),
        ('restartcs2', null, ''),
      ]) {
        final typed = TypedCommand(line);
        expect(typed.verb, verb, reason: line);
        expect(typed.service, service, reason: line);
      }
      expect(TypedCommand(' ').isEmpty, isTrue);
      expect(TypedCommand('x').isEmpty, isFalse);
    });

    final services = [
      _service('valheim'),
      _service('Oyun Sunucusu 2'),
      _service('ışık'),
      _service('Kopya'),
      _service('kopya'),
    ];

    test('finds the service', () {
      for (final (name, found) in [
        ('valheim', 'valheim'),
        ('VALHEİM', 'valheim'),
        ('VALHEIM', 'valheim'),
        ('oyun sunucusu 2', 'Oyun Sunucusu 2'),
        ('IŞIK', 'ışık'),
      ]) {
        final result = TypedCommand('stop $name').findIn(services);
        expect(result.service?.name, found, reason: name);
        expect(result.problem, isNull);
      }
    });

    test('says why there is no service', () {
      for (final (line, problem) in [
        ('stop', 'Hangi servis? Örnek: stop valheim'),
        (
          'stop val',
          '"val" adlı bir servis yok. Servisleri görmek için status yaz.',
        ),
        (
          'stop KOPYA',
          '"KOPYA" adında birden çok servis var. Komutu servisin kendi '
              'sayfasından ver.',
        ),
      ]) {
        final result = TypedCommand(line).findIn(services);
        expect(result.service, isNull);
        expect(result.problem, problem);
      }
      expect(TypedCommand('logs').findIn([]).problem, 'Hangi servis?');
    });
  });

  group('without asking the backend', () {
    String? refusal(
      CommandAction action,
      String status, {
      bool isActive = false,
      bool ignoreStatus = false,
      List<String> capabilities = allServiceCapabilities,
    }) => refusalOf(
      action,
      _service('cs2', status: status, capabilities: capabilities),
      isActive: isActive,
      ignoreStatus: ignoreStatus,
    );

    test('what makes no sense is refused', () {
      const start = CommandAction.start;
      const stop = CommandAction.stop;
      const restart = CommandAction.restart;
      const log = CommandAction.logsTail;
      const running = 'cs2 zaten çalışıyor.';
      const restarting = 'cs2 yeniden başlıyor. Bitmesini bekle.';
      const stopped = 'cs2 zaten durmuş. Başlatmak için: start cs2';
      for (final (status, answers) in [
        ('running', {start: running, stop: null, restart: null, log: null}),
        ('unhealthy', {start: running, stop: null, restart: null, log: null}),
        (
          'restarting',
          {start: restarting, stop: null, restart: restarting, log: null},
        ),
        ('stopped', {start: null, stop: stopped, restart: stopped, log: null}),
        (
          'missing',
          {
            for (final action in [start, stop, restart, log])
              action: Strings.errorServiceMissing,
          },
        ),
        ('new_status', {start: null, stop: null, restart: null, log: null}),
      ]) {
        answers.forEach((action, answer) {
          expect(refusal(action, status), answer, reason: '$status $action');
        });
      }
    });

    test('an active command closes everything but the log', () {
      expect(
        refusal(CommandAction.stop, 'running', isActive: true),
        Strings.errorCommandInProgress,
      );
      expect(
        refusal(CommandAction.logsTail, 'running', isActive: true),
        isNull,
      );
    });

    test('starting is offered only with the permission for it', () {
      expect(
        refusal(
          CommandAction.stop,
          'stopped',
          capabilities: const ['service.stop'],
        ),
        'cs2 zaten durmuş.',
      );
    });

    test('a missing permission is not mentioned', () {
      expect(refusal(CommandAction.stop, 'running', capabilities: []), isNull);
    });

    test('an old status counts for nothing', () {
      expect(
        refusal(CommandAction.start, 'running', ignoreStatus: true),
        isNull,
      );
    });
  });

  group('suggestions', () {
    final services = [
      _service('minecraft'),
      _service('valheim', status: 'unhealthy'),
      _service('terraria', status: 'stopped'),
      _service('cs2', status: 'restarting'),
      _service('eski', status: 'missing'),
      _service('Kopya'),
      _service('KOPYA'),
      _service('jellyfin', capabilities: const ['logs.read']),
    ];

    ({List<String> items, String? hint}) suggest(
      String input, {
      List<Service>? from,
      Set<String> active = const {},
    }) {
      final result = suggestFor(
        input,
        from ?? services,
        isActive: (service) => active.contains(service.name),
      );
      return (
        items: [for (final item in result.items) item.label],
        hint: result.hint,
      );
    }

    test('start with the commands', () {
      expect(suggest('').items, [
        'status',
        'logs',
        'restart',
        'start',
        'stop',
        'help',
        'clear',
      ]);
      expect(suggest(' ST').items, ['status', 'start', 'stop']);
      expect(suggest('restart').items, ['restart']);
      expect(suggest('help ').items, ['help']);
      expect(suggest('reboot').hint, 'Böyle bir komut yok.');
      expect(suggest('reboot x').hint, 'Böyle bir komut yok.');
    });

    test('leave out commands that are allowed nowhere', () {
      expect(suggest('', from: const []).items, ['status', 'help', 'clear']);
      expect(suggest('', from: [_service('x', capabilities: const [])]).items, [
        'status',
        'help',
        'clear',
      ]);
      expect(
        suggest(
          '',
          from: [
            _service('x', capabilities: const ['logs.read']),
            _service('y', capabilities: const ['service.stop']),
          ],
        ).items,
        ['status', 'logs', 'stop', 'help', 'clear'],
      );
    });

    test('go on with the services in the right state', () {
      expect(suggest('restart ').items, ['minecraft', 'valheim']);
      expect(suggest('stop ').items, ['minecraft', 'valheim', 'cs2']);
      expect(suggest('start ').items, ['terraria']);
      expect(suggest('logs ').items, [
        'minecraft',
        'valheim',
        'terraria',
        'cs2',
        'jellyfin',
      ]);
      expect(suggest('STOP MİNE').items, ['minecraft']);
    });

    test('leave out a service with an active command, but not for the log', () {
      const active = {'minecraft'};
      expect(suggest('stop ', active: active).items, ['valheim', 'cs2']);
      expect(suggest('logs ', active: active).items, contains('minecraft'));
    });

    test('say why there are none', () {
      final running = [_service('minecraft')];
      expect(suggest('stop xyz').hint, 'Uyan servis yok.');
      expect(
        suggest('start ', from: running).hint,
        'Başlatabileceğin durmuş servis yok.',
      );
      expect(
        suggest('stop ', from: [_service('a', status: 'stopped')]).hint,
        'Bunu yapabileceğin çalışan servis yok.',
      );
    });

    test('run, or write what is still incomplete', () {
      List<ConsoleSuggestion> items(String input) =>
          suggestFor(input, services, isActive: (_) => false).items;
      expect(items('sta'), [
        (label: 'status', line: 'status', runs: true),
        (label: 'start', line: 'start ', runs: false),
      ]);
      expect(items('start '), [
        (label: 'terraria', line: 'start terraria', runs: true),
      ]);
    });
  });
}
