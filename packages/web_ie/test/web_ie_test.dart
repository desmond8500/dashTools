import 'dart:io';

import 'package:test/test.dart';
import 'package:web_ie/web_ie.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('web_ie'));
  tearDown(() => tmp.deleteSync(recursive: true));

  test('adresses saisies', () {
    String? p(String s) => IeBrowser.parseAddress(s)?.toString();
    expect(p('192.168.1.64'), 'http://192.168.1.64/');
    expect(p(' 192.168.1.64:8080/doc/page/login.asp '), 'http://192.168.1.64:8080/doc/page/login.asp');
    expect(p('https://10.0.0.5'), 'https://10.0.0.5/');
    expect(p('http://admin:secret@10.0.0.5/'), 'http://10.0.0.5/');
    for (final bad in ['', 'file:///c:/x', 'ftp://10.0.0.5', 'http://', '10.0.0.5" --mode 11', 'a b']) {
      expect(p(bad), isNull, reason: bad);
    }
  });

  test('adresse d\'un appareil selon ses ports', () {
    String? d(String ip, {int? http, int? https}) =>
        IeBrowser.deviceAddress(ip, httpPort: http, httpsPort: https)?.toString();
    expect(d('10.0.0.5'), 'http://10.0.0.5/');
    expect(d('10.0.0.5', http: 80, https: 443), 'http://10.0.0.5/');
    expect(d('10.0.0.5', http: 8080), 'http://10.0.0.5:8080/');
    expect(d('10.0.0.5', https: 443), 'https://10.0.0.5/');
    expect(d('10.0.0.5', https: 8443), 'https://10.0.0.5:8443/');
    expect(d(''), isNull);
  });

  test('copie le programme puis le lance ; une nouvelle version remplace l\'ancienne', () async {
    final source = File('${tmp.path}/source.exe')..writeAsStringSync('v1');
    final calls = <(String, List<String>)>[];
    final browser = IeBrowser(
      source: source,
      cacheDir: Directory('${tmp.path}/cache'),
      launcher: (exe, args) async => calls.add((exe, args)),
    );
    final url = Uri.parse('http://10.0.0.5/');
    await browser.open(url);
    await browser.open(url, mode: IeMode.ie9);
    expect(calls[0].$1, calls[1].$1);
    expect(calls[0].$1, endsWith(IeBrowser.exeName));
    expect(calls[0].$2, ['--mode', '7', 'http://10.0.0.5/']);
    expect(calls[1].$2, ['--mode', '9', 'http://10.0.0.5/']);

    source.writeAsStringSync('v2');
    await browser.open(url);
    expect(File(calls[2].$1).readAsStringSync(), 'v2');
    expect(File(calls[0].$1).existsSync(), isFalse);
  });

  test('programme absent : erreur lisible, rien dans l\'historique', () async {
    final opener = WebOpener(
      browser: IeBrowser(source: File('${tmp.path}/absent.exe'), cacheDir: tmp),
      history: WebHistory(),
    );
    await expectLater(opener.open(Uri.parse('http://10.0.0.5/')), throwsA(isA<IeBrowserException>()));
    expect(opener.history.entries, isEmpty);
  });

  test('historique : relu, sans doublon, garde nom et version d\'IE', () {
    final file = File('${tmp.path}/d/web_addresses.json');
    final a = Uri.parse('http://10.0.0.5/'), b = Uri.parse('http://10.0.0.6/');
    WebHistory(file)
      ..add(WebVisit(a, mode: IeMode.ie8, name: 'Portail'))
      ..add(WebVisit(b))
      ..add(WebVisit(a, mode: IeMode.ie9));
    final h = WebHistory(file);
    expect(h.entries.map((v) => v.url), [a, b]);
    expect(h.entries.first.name, 'Portail');
    expect(h.modeOf(a), IeMode.ie9);
    h.remove(h.entries.first);
    expect(WebHistory(file).entries.single.url, b);

    file.writeAsStringSync('pas du json');
    expect(WebHistory(file).entries, isEmpty);
  });
}
