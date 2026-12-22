@TestOn('windows')
@Timeout(Duration(minutes: 3))
library;

import 'dart:async';
import 'dart:io';

import 'package:test/test.dart';

/// Vieille interface web simulée, ouverte dans le vrai DashToolsWeb.exe (job CI Windows).
///
/// `WEB_IE_EXE` : programme à tester. `WEB_IE_SHOTS` : dossier des captures (facultatif).
void main() {
  final exe = Platform.environment['WEB_IE_EXE'] ?? '';
  final shots = Platform.environment['WEB_IE_SHOTS'];
  final skip = exe.isEmpty ? 'WEB_IE_EXE non défini' : null;

  late HttpServer server;
  late StreamController<Map<String, String>> reports;
  late List<String> agents;

  setUp(() async {
    reports = StreamController.broadcast();
    agents = [];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      final path = req.uri.path;
      if (path == '/report') {
        agents.add(req.headers.value('user-agent') ?? '');
        reports.add(req.uri.queryParameters);
      }
      req.response.headers.contentType = ContentType.html;
      req.response.write(switch (path) {
        '/' => _frames,
        '/menu' => '<body bgcolor="#336699" text="white"><b>IP CAMERA</b><br>Live<br>Setup</body>',
        '/main' => _main,
        '/popup' => _popup,
        _ => '',
      });
      await req.response.close();
    });
  });
  tearDown(() => server.close(force: true));

  Future<Map<String, Map<String, String>>> run(List<String> args, Set<String> wanted, String shot) async {
    final got = <String, Map<String, String>>{};
    final done = Completer<void>();
    final sub = reports.stream.listen((r) {
      got[r['from']!] = r;
      if (got.keys.toSet().containsAll(wanted) && !done.isCompleted) done.complete();
    });
    final p = await Process.start(exe, [...args, 'http://127.0.0.1:${server.port}/']);
    try {
      await done.future.timeout(const Duration(seconds: 60), onTimeout: () {});
      await Future<void>.delayed(const Duration(seconds: 2));
      if (shots != null) {
        await Process.run('powershell.exe', ['-NoProfile', '-Command', _capture], environment: {
          'SHOT': '$shots\\$shot.png',
        });
      }
    } finally {
      p.kill();
      await sub.cancel();
    }
    expect(got.keys, containsAll(wanted), reason: 'reçu : $got');
    return got;
  }

  test('mode IE7 : cadres, script fautif, fenêtre surgissante, plugin bloqué', () async {
    final r = await run(['--mode', '7'], {'main', 'popup'}, 'ie7');
    expect(r['main']!['mode'], '7');
    expect(r['main']!['platform'], 'Win32');
    expect(r['main']!['xmlhttp'], 'ok');
    expect(r['main']!['plugin'], 'refus');
    expect(r['popup']!['opener'], 'ok');
    expect(int.parse(r['popup']!['width']!), closeTo(480, 40));
    expect(agents.first, contains('MSIE 7.0'));
  }, skip: skip);

  test('plugins autorisés pour l\'appareil', () async {
    final r = await run(['--mode', '7', '--plugins', '127.0.0.1'], {'main'}, 'ie7-plugins');
    expect(r['main']!['plugin'], 'ok');
  }, skip: skip);

  test('mode IE8', () async {
    final r = await run(['--mode', '8'], {'main'}, 'ie8');
    expect(r['main']!['mode'], '8');
    expect(agents.first, contains('MSIE 8.0'));
  }, skip: skip);
}

const _doctype = '<!DOCTYPE HTML PUBLIC "-//W3C//DTD HTML 4.01//EN" "http://www.w3.org/TR/html4/strict.dtd">';

const _frames =
    '$_doctype<html><head><title>IP CAMERA</title></head><frameset cols="160,*">'
    '<frame src="/menu" name="menu"><frame src="/main" name="main"></frameset></html>';

/// Scripting.FileSystemObject n'est pas marqué sûr : il se comporte comme un plugin de caméra.
const _main =
    '''
$_doctype<html><body><h2>Live view</h2><div id="out"></div>
<script type="text/javascript">
var r = 'from=main&mode=' + document.documentMode + '&platform=' + navigator.platform;
function make(id) { try { new ActiveXObject(id); return 'ok'; } catch (e) { return 'refus'; } }
r += '&xmlhttp=' + make('Microsoft.XMLHTTP') + '&plugin=' + make('Scripting.FileSystemObject');
document.all['out'].innerText = r;
window.open('/popup', 'pop', 'width=480,height=300');
new Image().src = '/report?' + r;
</script>
<script type="text/javascript">fonctionAbsente();</script>
</body></html>''';

const _popup =
    '''
<html><body>Popup<script type="text/javascript">
setTimeout(function () {
  new Image().src = '/report?from=popup&opener=' + (window.opener ? 'ok' : 'absent') + '&width=' + document.body.offsetWidth;
}, 1000);
</script></body></html>''';

const _capture = r'''
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$i = New-Object System.Drawing.Bitmap $b.Width, $b.Height
$g = [System.Drawing.Graphics]::FromImage($i)
$g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
$i.Save($env:SHOT)
''';
