import 'dart:convert';
import 'dart:io';

import 'package:net_config/net_config.dart';
import 'package:test/test.dart';

/// Faux exécuteur : chaque appel est enregistré et traité par [handler].
class FakeRunner extends CommandRunner {
  FakeRunner(this.handler);
  final CommandResult Function(String exe, List<String> args) handler;
  final calls = <List<String>>[];

  @override
  Future<CommandResult> run(String executable, List<String> args) async {
    calls.add([executable, ...args]);
    return handler(executable, args);
  }
}

const _winJson = '''
[{"name":"Ethernet","description":"Intel(R) Ethernet Connection I219-LM","index":12,"mac":"AA-BB-CC-DD-EE-01",
  "status":"Up","media":"802.3","hardware":true,"hasIpv4":true,"dhcp":false,
  "addresses":[{"ip":"192.168.1.10","prefix":24}],"gateways":["192.168.1.1"],"dns":["8.8.8.8","1.1.1.1"],"dnsStatic":true},
 {"name":"Wi-Fi","description":"Intel(R) Wi-Fi 6 AX201","index":7,"mac":"AA-BB-CC-DD-EE-02",
  "status":"Disconnected","media":"Native 802.11","hardware":true,"hasIpv4":true,"dhcp":true,
  "addresses":{"ip":"169.254.10.2","prefix":16},"gateways":[],"dns":[],"dnsStatic":false},
 {"name":"Connexion réseau Bluetooth","description":"Bluetooth Device (PAN)","index":5,"mac":"AA-BB-CC-DD-EE-03",
  "status":"Disabled","media":"BlueTooth","hardware":true,"hasIpv4":true,"dhcp":true,
  "addresses":[],"gateways":"0.0.0.0","dns":null,"dnsStatic":false}]
''';

void main() {
  group('Ipv4', () {
    test('validation', () {
      expect(Ipv4.isValid('192.168.1.10'), isTrue);
      expect(Ipv4.isValid('192.168.1.256'), isFalse);
      expect(Ipv4.isValid('192.168.01.1'), isFalse);
      expect(Ipv4.isValid('10.0.0'), isFalse);
    });
    test('masque / préfixe', () {
      expect(Ipv4.prefixToMask(24), '255.255.255.0');
      expect(Ipv4.prefixToMask(20), '255.255.240.0');
      expect(Ipv4.maskToPrefix('255.255.255.128'), 25);
      expect(Ipv4.maskToPrefix('/16'), 16);
      expect(Ipv4.maskToPrefix('255.0.255.0'), isNull);
    });
  });

  group('IpSettings', () {
    test('statique valide', () {
      const s = IpSettings(dhcp: false, ip: '192.168.1.10', mask: '24', gateway: '192.168.1.1', dns: ['8.8.8.8']);
      expect(s.validate(), isEmpty);
      expect(s.normalized().mask, '255.255.255.0');
      expect(s.summary, 'Statique 192.168.1.10/24 · GW 192.168.1.1 · DNS 8.8.8.8');
    });
    test('erreurs', () {
      expect(
        const IpSettings(dhcp: false, ip: '192.168.1.0', mask: '255.255.255.0').validate().single,
        contains('réseau'),
      );
      expect(
        const IpSettings(dhcp: false, ip: '10.0.0.5', mask: '255.255.255.0', gateway: '10.0.1.1').validate().single,
        contains('sous-réseau'),
      );
      expect(const IpSettings(dhcp: false, ip: '10.0.0.5', mask: '255.0.255.0').validate().single, 'Masque invalide');
      expect(const IpSettings(dhcp: true, dnsAuto: false, dns: ['8.8.8']).validate().single, contains('DNS'));
    });
    test('JSON', () {
      const s = IpSettings(dhcp: true, dnsAuto: false, dns: ['1.1.1.1']);
      expect(IpSettings.fromJson(jsonDecode(jsonEncode(s.toJson())) as Map<String, Object?>), s);
    });
  });

  group('Windows', () {
    test('lecture des cartes', () {
      final list = WindowsNetBackend.parseAdapters(_winJson);
      expect(list.map((a) => a.name), ['Ethernet', 'Connexion réseau Bluetooth', 'Wi-Fi']);
      final eth = list.first;
      expect(eth.id, '12');
      expect(eth.kind, AdapterKind.ethernet);
      expect(eth.mac, 'AA:BB:CC:DD:EE:01');
      expect(
        eth.settings,
        const IpSettings(
          dhcp: false,
          ip: '192.168.1.10',
          mask: '255.255.255.0',
          gateway: '192.168.1.1',
          dnsAuto: false,
          dns: ['8.8.8.8', '1.1.1.1'],
        ),
      );
      final wifi = list.last;
      expect(wifi.kind, AdapterKind.wifi);
      expect(wifi.connected, isFalse);
      expect(wifi.primary.toString(), '169.254.10.2/16');
      expect(wifi.settings.effectiveDnsAuto, isTrue);
      expect(list[1].note, contains('désactivée'));
      expect(list[1].gateway, isNull);
    });

    final eth = WindowsNetBackend.parseAdapters(_winJson).first;
    final wifi = WindowsNetBackend.parseAdapters(_winJson).last;

    test('commandes netsh statiques', () {
      final steps = WindowsNetBackend.netshSteps(
        wifi,
        const IpSettings(dhcp: false, ip: '10.1.2.3', mask: '/16', gateway: '10.1.0.1', dns: ['10.1.0.1', '8.8.8.8']),
      );
      expect(steps.map((s) => s.$2.join(' ')), [
        'interface ipv4 set address name=7 source=static address=10.1.2.3 mask=255.255.0.0 gateway=10.1.0.1',
        'interface ipv4 set dnsservers name=7 source=static address=10.1.0.1 register=primary validate=no',
        'interface ipv4 add dnsservers name=7 address=8.8.8.8 index=2 validate=no',
      ]);
    });

    test('passage en DHCP', () {
      final steps = WindowsNetBackend.netshSteps(eth, const IpSettings.dhcp());
      expect(steps.map((s) => s.$2.join(' ')), [
        'interface ipv4 set address name=12 source=dhcp',
        'interface ipv4 set dnsservers name=12 source=dhcp',
      ]);
      expect(steps.last.$1, isFalse); // DNS DHCP non bloquant
      // Déjà en DHCP : on ne redemande que les DNS.
      expect(WindowsNetBackend.netshSteps(wifi, const IpSettings.dhcp()), hasLength(1));
    });

    test('encodage -EncodedCommand', () {
      const s = r"Write-Output 'Connexion réseau' $x";
      expect(WindowsNetBackend.decode(WindowsNetBackend.encode(s)), s);
    });

    /// Simule PowerShell : décode le script, y retrouve le fichier résultat et l'écrit.
    CommandResult Function(String, List<String>) fakePs({
      required bool admin,
      bool cancel = false,
      bool fail = false,
    }) => (exe, args) {
      if (exe == 'net') return CommandResult(admin ? 0 : 2, '');
      String script;
      if (args.contains('-EncodedCommand')) {
        script = WindowsNetBackend.decode(args[args.indexOf('-EncodedCommand') + 1]);
      } else {
        final cmd = args[args.indexOf('-Command') + 1];
        expect(cmd, contains('-Verb RunAs'));
        if (cancel) return const CommandResult(1223, 'L\'opération a été annulée par l\'utilisateur.');
        final b64 = RegExp(r"'-EncodedCommand','([^']+)'").firstMatch(cmd)!.group(1)!;
        script = WindowsNetBackend.decode(b64);
      }
      final path = RegExp(r"-LiteralPath '([^']+)'").firstMatch(script)!.group(1)!;
      expect(script, contains("Step \$true @('interface','ipv4','set','address','name=12','source=dhcp')"));
      File(path).writeAsStringSync('﻿${jsonEncode({'ok': !fail, 'log': '> netsh ...\nOk.'})}');
      return CommandResult(fail ? 1 : 0, '');
    };

    test('application en administrateur', () async {
      final r = FakeRunner(fakePs(admin: true));
      final log = await WindowsNetBackend(runner: r).apply(eth, const IpSettings.dhcp());
      expect(log, contains('Ok.'));
      expect(r.calls.last, contains('-EncodedCommand'));
    });

    test('application avec élévation UAC', () async {
      final r = FakeRunner(fakePs(admin: false));
      await WindowsNetBackend(runner: r).apply(eth, const IpSettings.dhcp());
      expect(r.calls.last, contains('-Command'));
    });

    test('UAC refusée', () async {
      final r = FakeRunner(fakePs(admin: false, cancel: true));
      expect(
        WindowsNetBackend(runner: r).apply(eth, const IpSettings.dhcp()),
        throwsA(isA<NetConfigException>().having((e) => e.cancelled, 'cancelled', isTrue)),
      );
    });

    test('échec netsh', () async {
      final r = FakeRunner(fakePs(admin: true, fail: true));
      expect(
        WindowsNetBackend(runner: r).apply(eth, const IpSettings.dhcp()),
        throwsA(isA<NetConfigException>().having((e) => e.details, 'details', contains('netsh'))),
      );
    });

    test('configuration invalide refusée avant toute commande', () async {
      final r = FakeRunner((_, _) => const CommandResult(0, ''));
      await expectLater(
        WindowsNetBackend(runner: r).apply(eth, const IpSettings(dhcp: false, ip: '1.2.3')),
        throwsA(isA<NetConfigException>()),
      );
      expect(r.calls, isEmpty);
    });
  });

  group('Linux (nmcli)', () {
    CommandResult nm(String exe, List<String> args) {
      final a = args.join(' ');
      if (a.endsWith('device status')) {
        return const CommandResult(
          0,
          'enp3s0:ethernet:connected:Connexion filaire 1:1111-aaaa\n'
          'wlp2s0:wifi:disconnected::\n'
          'enp4s0:ethernet:unavailable::\n'
          'lo:loopback:connected (externally):lo:2222\n',
        );
      }
      if (a.contains('device show enp3s0')) {
        return const CommandResult(
          0,
          r'GENERAL.HWADDR:AA\:BB\:CC\:00\:11\:22'
          '\n'
          'IP4.ADDRESS[1]:192.168.10.5/24\nIP4.GATEWAY:192.168.10.1\nIP4.DNS[1]:192.168.10.1\n',
        );
      }
      if (a.contains('device show')) return const CommandResult(0, 'GENERAL.HWADDR:--\nIP4.GATEWAY:--\n');
      if (a.contains('connection show 1111-aaaa')) {
        return const CommandResult(
          0,
          'ipv4.method:manual\nipv4.ignore-auto-dns:yes\nipv4.addresses:192.168.10.5/24\n'
          'ipv4.gateway:192.168.10.1\nipv4.dns:192.168.10.1,8.8.8.8\n',
        );
      }
      return const CommandResult(0, '');
    }

    test('lecture des cartes', () async {
      final list = await LinuxNetBackend(runner: FakeRunner(nm)).listAdapters();
      expect(list.map((a) => a.name), ['enp3s0', 'enp4s0', 'wlp2s0']);
      final a = list.first;
      expect(a.mac, 'AA:BB:CC:00:11:22');
      expect(a.settings.summary, 'Statique 192.168.10.5/24 · GW 192.168.10.1 · DNS 192.168.10.1, 8.8.8.8');
      expect(list[1].configurable, isTrue);
      expect(list[1].id, 'dev:enp4s0');
      expect(list[2].configurable, isFalse);
    });

    test('commandes et repli pkexec', () async {
      final r = FakeRunner((exe, args) {
        if (exe == 'nmcli' && args.first == 'connection' && args[1] == 'modify') {
          return const CommandResult(4, '', 'Error: Not authorized to modify connections.');
        }
        return const CommandResult(0, '');
      });
      final a = (await LinuxNetBackend(runner: FakeRunner(nm)).listAdapters()).first;
      await LinuxNetBackend(runner: r).apply(a, const IpSettings(dhcp: true, dnsAuto: false, dns: ['1.1.1.1']));
      expect(r.calls.map((c) => c.join(' ')), [
        'nmcli connection modify 1111-aaaa ipv4.method auto ipv4.addresses  ipv4.gateway  ipv4.dns 1.1.1.1 ipv4.ignore-auto-dns yes',
        'pkexec nmcli connection modify 1111-aaaa ipv4.method auto ipv4.addresses  ipv4.gateway  ipv4.dns 1.1.1.1 ipv4.ignore-auto-dns yes',
        'pkexec nmcli connection up 1111-aaaa',
      ]);
    });

    test('création de profil pour une carte sans connexion', () {
      const a = NetAdapter(id: 'dev:enp4s0', name: 'enp4s0', kind: AdapterKind.ethernet);
      final steps = LinuxNetBackend.nmcliSteps(a, const IpSettings(dhcp: false, ip: '10.0.0.2', mask: '255.0.0.0'));
      expect(steps.first.$2.take(8).join(' '), 'connection add type ethernet ifname enp4s0 con-name DashTools enp4s0');
      expect(steps.first.$2, containsAllInOrder(['ipv4.addresses', '10.0.0.2/8']));
    });
  });

  group('macOS (networksetup)', () {
    test('lecture et commandes', () async {
      final r = FakeRunner((exe, args) {
        if (args.first == '-listnetworkserviceorder') {
          return const CommandResult(
            0,
            'An asterisk (*) denotes that a network service is disabled.\n'
            '(1) USB 10/100/1000 LAN\n(Hardware Port: USB 10/100/1000 LAN, Device: en7)\n\n'
            '(*) Wi-Fi\n(Hardware Port: Wi-Fi, Device: en0)\n',
          );
        }
        if (args.first == '-getinfo' && args[1] == 'USB 10/100/1000 LAN') {
          return const CommandResult(
            0,
            'Manual Configuration\nIP address: 192.168.1.64\nSubnet mask: 255.255.255.0\n'
            'Router: 192.168.1.1\nEthernet Address: 00:e0:4c:68:00:01\n',
          );
        }
        if (args.first == '-getinfo') return const CommandResult(0, 'DHCP Configuration\nIP address: none\n');
        if (args.first == '-getdnsservers' && args[1] == 'Wi-Fi') {
          return const CommandResult(0, "There aren't any DNS Servers set on Wi-Fi.\n");
        }
        return const CommandResult(0, '8.8.8.8\n');
      });
      final list = await MacNetBackend(runner: r).listAdapters();
      expect(list.first.settings.summary, 'Statique 192.168.1.64/24 · GW 192.168.1.1 · DNS 8.8.8.8');
      expect(list.first.kind, AdapterKind.ethernet);
      expect(list.last.note, 'Service désactivé');
      expect(list.last.dhcp, isTrue);

      final script = MacNetBackend.appleScript(MacNetBackend.commands(list.first, const IpSettings.dhcp()));
      expect(
        script,
        "do shell script \"'/usr/sbin/networksetup' '-setdhcp' 'USB 10/100/1000 LAN' && "
        "'/usr/sbin/networksetup' '-setdnsservers' 'USB 10/100/1000 LAN' 'Empty'\" with administrator privileges",
      );
    });
  });

  test('profils : enregistrement et relecture', () async {
    final dir = await Directory.systemTemp.createTemp('net_config_test');
    addTearDown(() => dir.delete(recursive: true));
    final store = ProfileStore(File('${dir.path}/sub/profiles.json'));
    expect(await store.load(), isEmpty);
    const p = NetProfile(
      id: 'a',
      name: 'Labo caméras',
      adapterName: 'Ethernet',
      settings: IpSettings(dhcp: false, ip: '192.168.1.200', mask: '255.255.255.0'),
    );
    await store.save([p, const NetProfile(id: 'b', name: 'Bureau', settings: IpSettings.dhcp())]);
    final back = await store.load();
    expect(back.map((p) => p.name), ['Labo caméras', 'Bureau']);
    expect(back.first.settings, p.settings);
    expect(back.first.adapterName, 'Ethernet');
    expect(ProfileStore.parse(ProfileStore.export(back)).length, 2);
  });
}
