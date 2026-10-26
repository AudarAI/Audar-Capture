import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:speakly/platform/platform_services.dart';

void main() {
  test('Windows registry commands register speakly:// for the executable', () {
    final cmds = windowsUrlSchemeCommands(r'C:\Apps\Speakly\speakly.exe');
    expect(cmds[0], ['add', r'HKCU\Software\Classes\speakly', '/ve', '/d', 'URL:Speakly', '/f']);
    expect(cmds[1], ['add', r'HKCU\Software\Classes\speakly', '/v', 'URL Protocol', '/d', '', '/f']);
    expect(cmds[2], [
      'add',
      r'HKCU\Software\Classes\speakly\shell\open\command',
      '/ve',
      '/d',
      r'"C:\Apps\Speakly\speakly.exe" "%1"',
      '/f',
    ]);
  });

  test('Linux desktop entry handles x-scheme-handler/speakly', () {
    final entry = linuxDesktopEntry('/opt/speakly/speakly');
    expect(entry, contains('Exec="/opt/speakly/speakly" %u'));
    expect(entry, contains('MimeType=x-scheme-handler/speakly;'));
  });

  test('Linux registration writes the entry once and sets the default handler', () async {
    if (!Platform.isLinux) return;
    final home = await Directory.systemTemp.createTemp('speakly_home');
    addTearDown(() => home.delete(recursive: true));
    final ran = <String>[];
    Future<ProcessResult> run(String cmd, List<String> args) async {
      ran.add('$cmd ${args.join(' ')}');
      return ProcessResult(0, 0, '', '');
    }

    expect(await registerUrlScheme(executable: '/opt/speakly/speakly', home: home.path, run: run), isNull);
    final file = File('${home.path}/.local/share/applications/com.audarai.speakly.desktop');
    expect(file.readAsStringSync(), linuxDesktopEntry('/opt/speakly/speakly'));
    expect(ran.first, 'xdg-mime default com.audarai.speakly.desktop x-scheme-handler/speakly');

    ran.clear();
    await registerUrlScheme(executable: '/opt/speakly/speakly', home: home.path, run: run);
    expect(ran, isEmpty); // unchanged entry: nothing to do
  });
}
