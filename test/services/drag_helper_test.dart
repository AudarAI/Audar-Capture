import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:audar/core/layout/layout.dart';
import 'package:audar/core/permissions/permission_rules.dart';
import 'package:audar/platform/permission_helper_panel.dart';
import 'package:audar/platform/system_permissions.dart';
import 'package:audar/services/permissions/drag_helper.dart';
import 'package:audar/services/permissions/permissions_controller.dart';

import '../support/fake_permissions.dart';

const _content = DragHelperContent(
  kind: PermissionKind.accessibility,
  instruction: 'Drag Audar to the list above to allow Accessibility',
  hint: 'Then turn on the switch.',
  dragLabel: 'Drag',
  appName: 'Audar',
  closeLabel: 'Close',
);

void main() {
  late FakePermissions perms;
  late FakeDragHelperPanel panel;
  late PermissionDragHelper helper;

  setUp(() {
    perms = FakePermissions();
    panel = FakeDragHelperPanel();
    helper = PermissionDragHelper(panel: panel, permissions: perms);
  });

  test('without System Settings on screen it sits bottom-centre of the work area (PM-7)', () {
    fakeAsync((async) {
      helper.show(_content);
      async.flushMicrotasks();
      expect(panel.shown.single.$2, const Rect(490, 696, 460, 176));
      helper.hide();
    });
  });

  test(
    're-anchors under the System Settings window once it appears, then holds',
    () {
      fakeAsync((async) {
        helper.show(_content);
        async.flushMicrotasks();
        async.elapse(const Duration(milliseconds: 300));
        expect(
          panel.frames,
          isEmpty,
          reason: 'unchanged slot is not re-applied',
        );

        panel.target = const Rect(300, 120, 715, 600);
        async.elapse(const Duration(milliseconds: 300));
        expect(panel.frames.single, const Rect(427, 524, 460, 176));

        panel.target = const Rect(400, 120, 715, 600);
        async.elapse(const Duration(milliseconds: 300));
        expect(panel.frames.last, const Rect(527, 524, 460, 176));

        // Window closed or minimised: keep the last position.
        panel.target = null;
        async.elapse(const Duration(seconds: 1));
        expect(panel.frames, hasLength(2));
        helper.hide();
      });
    },
  );

  test('closes itself once the permission is granted (1.5 s poll)', () {
    fakeAsync((async) {
      helper.show(_content);
      async.flushMicrotasks();
      async.elapse(const Duration(milliseconds: 1500));
      expect(helper.visible, isTrue);
      perms.accessibility = true;
      async.elapse(const Duration(milliseconds: 1500));
      expect(helper.visible, isFalse);
      expect(panel.hides, 1);
      final probes = panel.probes;
      async.elapse(const Duration(seconds: 3));
      expect(panel.probes, probes, reason: 'timers stop when hidden');
    });
  });

  test('each kind closes on its own state', () {
    fakeAsync((async) {
      perms.screenRecording = PermissionState.granted;
      helper.show(
        DragHelperContent(
          kind: PermissionKind.microphone,
          instruction: '',
          hint: '',
          dragLabel: '',
          appName: '',
          closeLabel: '',
        ),
      );
      async.elapse(const Duration(seconds: 3));
      expect(
        helper.visible,
        isTrue,
        reason: 'screen recording is not the microphone',
      );
      perms.microphone = PermissionState.granted;
      async.elapse(const Duration(milliseconds: 1500));
      expect(helper.visible, isFalse);
    });
  });

  test('the close button hides it', () {
    fakeAsync((async) {
      helper.show(_content);
      async.flushMicrotasks();
      panel.closes.add(null);
      async.flushMicrotasks();
      expect(helper.visible, isFalse);
      expect(panel.hides, 1);
    });
  });

  test('no native panel or ungated platform: nothing is shown', () async {
    final none = PermissionDragHelper(
      panel: const NoPermissionHelper(),
      permissions: perms,
    );
    await none.show(_content);
    expect(none.visible, isFalse);
    final ungated = PermissionDragHelper(
      panel: panel,
      permissions: const UngatedPermissions(),
    );
    await ungated.show(_content);
    expect(panel.shown, isEmpty);
  });

  test('the panel model reports every System Settings jump, so the helper is shown each time', () async {
    final opened = <PermissionKind>[];
    final m = PermissionsPanelModel(
      FakePermissions(microphone: PermissionState.denied),
      onSettingsOpened: opened.add,
    )..refresh();
    await pumpEventQueue();
    await m.grant(PermissionKind.microphone);
    await m.grant(PermissionKind.accessibility);
    await m.grant(PermissionKind.screenRecording);
    await m.grant(PermissionKind.systemAudio);
    expect(opened, [
      PermissionKind.microphone,
      PermissionKind.accessibility,
      PermissionKind.screenRecording,
      PermissionKind.systemAudio,
    ]);
  });

  test('dragHelperSlot clamps into the work area', () {
    expect(
      dragHelperSlot(const Rect(0, 0, 300, 100), 460, 176, null),
      const Rect(0, 0, 460, 176),
    );
    expect(
      dragHelperSlot(
        const Rect(0, 25, 1440, 875),
        460,
        176,
        const Rect(1300, 800, 715, 600),
      ),
      const Rect(980, 724, 460, 176),
    );
  });
}
