import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:audar/platform/platform_services.dart';

void main() {
  test('Windows registry commands register audar:// for the executable', () {
    final cmds = windowsUrlSchemeCommands(r'C:\Apps\Audar\audar.exe');
    expect(cmds[0], [
      'add',
      r'HKCU\Software\Classes\audar',
      '/ve',
      '/d',
      'URL:Audar Capture',
      '/f',
    ]);
    expect(cmds[1], [
      'add',
      r'HKCU\Software\Classes\audar',
      '/v',
      'URL Protocol',
      '/d',
      '',
      '/f',
    ]);
    expect(cmds[2], [
      'add',
      r'HKCU\Software\Classes\audar\shell\open\command',
      '/ve',
      '/d',
      r'"C:\Apps\Audar\audar.exe" "%1"',
      '/f',
    ]);
  });

  test('Linux desktop entry handles x-scheme-handler/audar', () {
    final entry = linuxDesktopEntry('/opt/audar/audar');
    expect(entry, contains('Exec="/opt/audar/audar" %u'));
    expect(entry, contains('MimeType=x-scheme-handler/audar;'));
  });

  test(
    'Linux registration writes the entry once and sets the default handler',
    () async {
      if (!Platform.isLinux) return;
      final home = await Directory.systemTemp.createTemp('audar_home');
      addTearDown(() => home.delete(recursive: true));
      final ran = <String>[];
      Future<ProcessResult> run(String cmd, List<String> args) async {
        ran.add('$cmd ${args.join(' ')}');
        return ProcessResult(0, 0, '', '');
      }

      expect(
        await registerUrlScheme(
          executable: '/opt/audar/audar',
          home: home.path,
          run: run,
        ),
        isNull,
      );
      final file = File(
        '${home.path}/.local/share/applications/com.audarai.audar.desktop',
      );
      expect(file.readAsStringSync(), linuxDesktopEntry('/opt/audar/audar'));
      expect(
        ran.first,
        'xdg-mime default com.audarai.audar.desktop x-scheme-handler/audar',
      );

      ran.clear();
      await registerUrlScheme(
        executable: '/opt/audar/audar',
        home: home.path,
        run: run,
      );
      expect(ran, isEmpty); // unchanged entry: nothing to do
    },
  );
}
