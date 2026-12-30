// Differential tests: replay the inputs recorded in test/fixtures/oracle.json
// against the Dart implementation, and require identical outputs.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:audar/core/audio/ogg_opus.dart';
import 'package:audar/core/audio/wav_encoder.dart';
import 'package:audar/core/auth/auth_helpers.dart';
import 'package:audar/core/clipboard/clip_list.dart';
import 'package:audar/core/clipboard/monitor_logic.dart';
import 'package:audar/core/data/tables.g.dart' as tables;
import 'package:audar/core/dictation/middle_result_gate.dart';
import 'package:audar/core/dictation/session_rules.dart';
import 'package:audar/core/errors/error_code.dart';
import 'package:audar/core/hotkeys/hotkey_binding.dart';
import 'package:audar/core/hotkeys/keyboard.dart';
import 'package:audar/core/i18n/language_variants.dart';
import 'package:audar/core/i18n/locales.dart';
import 'package:audar/core/imstyle/im_style.dart';
import 'package:audar/core/js_compat.dart';
import 'package:audar/core/permissions/permission_rules.dart';
import 'package:audar/core/layout/layout.dart';
import 'package:audar/core/protocol/binary_tlv.dart';
import 'package:audar/core/protocol/flow_tlv.dart';
import 'package:audar/core/text/context_formatter.dart';
import 'package:audar/core/text/mask_for_log.dart';
import 'package:audar/core/text/transcript_text.dart';
import 'package:audar/core/text/word_count.dart';
import 'package:audar/core/translate/selection_translate.dart';
import 'package:audar/core/update/update_helpers.dart';

// ------------------------------------------------------------ decoding helpers
Object? dec(Object? v) {
  if (v is Map) {
    if (v.length == 1 && v.containsKey(r'$undef')) return undefined;
    if (v.length == 1 && v.containsKey(r'$num')) {
      return switch (v[r'$num']) {
        'NaN' => double.nan,
        'Infinity' => double.infinity,
        _ => double.negativeInfinity,
      };
    }
    return <String, Object?>{
      for (final e in v.entries) e.key as String: dec(e.value),
    };
  }
  if (v is List) return v.map(dec).toList();
  return v;
}

T? opt<T>(Object? v) => (v == null || v is JsUndefined) ? null : v as T;
Uint8List unhex(String h) => Uint8List.fromList([
  for (var i = 0; i < h.length; i += 2)
    int.parse(h.substring(i, i + 2), radix: 16),
]);
String hex(List<int> b) =>
    b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
Map<String, Object?> hexOut(List<int> b) => {r'$hex': hex(b)};
List<int> ints(Object? v) => [for (final e in v as List) (e as num).toInt()];
Map<String, Object?> m(Object? v) => (v as Map).cast<String, Object?>();
Rect rect(Object? v) => Rect(
  m(v)['x'] as num,
  m(v)['y'] as num,
  m(v)['width'] as num,
  m(v)['height'] as num,
);

/// Normalises expected JSON: `$undef` map members vanish, elsewhere become null.
Object? canon(Object? v) {
  if (v is Map) {
    if (v.length == 1 && v.containsKey(r'$undef')) return null;
    return {
      for (final e in v.entries)
        if (!(e.value is Map &&
            (e.value as Map).length == 1 &&
            (e.value as Map).containsKey(r'$undef')))
          e.key: canon(e.value),
    };
  }
  if (v is List) return v.map(canon).toList();
  return v;
}

bool deepEq(Object? a, Object? b) {
  if (a is num && b is num) return a == b;
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!deepEq(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final k in a.keys) {
      if (!b.containsKey(k) || !deepEq(a[k], b[k])) return false;
    }
    return true;
  }
  return a == b;
}

Map<String, Object?> binOut(HotkeyBinding b) => {
  'keyCodes': b.keyCodes,
  'mouseButtons': b.mouseButtons,
};

TranscriptSegment? seg(Object? s) {
  if (s is! Map) return null;
  return TranscriptSegment(
    speaker: opt<String>(s['speaker']),
    text: opt<String>(s['text']),
    start: s['start_ms'],
    end: s['end_ms'],
  );
}

List<TranscriptSegment?>? segs(Object? v) => (v == null || v is JsUndefined)
    ? null
    : [for (final s in v as List) seg(s)];

Map<String, Object?> flowPayloadOut(FlowPayload? p) => switch (p) {
  FlowAudio a => {
    'kind': 'audio',
    'type': a.type,
    'sessionId': a.sessionId,
    'body': hexOut(a.body),
  },
  FlowEnvelopeFrame e => {
    'kind': 'envelope',
    'type': e.type,
    'envelope': e.envelope.toJson(),
  },
  null => throw StateError('unreachable'),
};

ErrorResponse? _noNullDetails(ErrorResponse r) => r;
Map<String, Object?> errOut(ErrorResponse r) => {
  ...r.toJson()..remove('details'),
  if (r.details != null) 'details': r.details,
};

/// A recorded native-helper ack (`{success, data, error}`).
NativeAck ack(Object? v) {
  final r = m(v);
  final data = opt<Map>(r['data']);
  return (
    success: r['success'] == true,
    data: data?.cast<String, Object?>(),
    error: opt<String>(r['error']),
  );
}

ClipMeta clipOf(Object? v) {
  final c = m(v);
  return ClipMeta(
    id: (c['id'] as num).toInt(),
    contentType: ClipContentType.parse(c['contentType']),
    textContent: opt<String>(c['textContent']),
    hasImage: c['hasImage'] == true,
    sourceApp: null,
    createdAt: DateTime.parse(c['createdAt'] as String),
    lastUsedAt: DateTime.parse(c['lastUsedAt'] as String),
    useCount: (c['useCount'] as num).toInt(),
    isPinned: c['isPinned'] == true,
  );
}

List<ClipMeta> clipsOf(Object? v) => [for (final c in v as List) clipOf(c)];

ClipboardReadResult readOf(Object? v) {
  final r = m(v);
  return ClipboardReadResult(
    changeCount: (r['changeCount'] as num).toInt(),
    kind: r['kind'] as String,
    text: opt<String>(r['text']),
    html: opt<String>(r['html']),
    filePaths: (opt<List>(r['filePaths']))?.cast<String>(),
    imagePng: r['imagePng'] == null ? null : unhex(r['imagePng'] as String),
    formats: [
      for (final f in opt<List>(r['formats']) ?? const [])
        ClipRepresentation(
          m(f)['format'] as String,
          unhex(m(f)['data'] as String),
        ),
    ],
    transientFailure: r['transientFailure'] == true,
  );
}

/// The monitor driven by a recorded op script (`clip.monitor` suite).
List<Object?> runMonitorOps(List ops) {
  final logic = ClipboardMonitorLogic(
    now: () => DateTime.fromMillisecondsSinceEpoch(0),
  );
  return [
    for (final op in ops.cast<List>())
      switch (op[0]) {
        'observe' => logic.observeChangeCount((op[1] as num).toInt()),
        'mark' => () {
          logic.markSelfTriggered();
          return null;
        }(),
        'watermark' => () {
          logic.setSelfTriggerWatermark((op[1] as num).toInt());
          return null;
        }(),
        'clear' => () {
          logic.clearSelfTrigger();
          return null;
        }(),
        _ => () {
          final d = logic.decide(
            readOf(op[1]),
            opt<String>(op[2]),
            op[3] as String,
          );
          if (!d.ingest) {
            return {
              'action': 'skip',
              'reason': d.reason,
              'committed': d.committed,
            };
          }
          final c = d.clip!;
          return {
            'action': 'ingest',
            'sourceApp': d.sourceApp,
            'contentType': c.contentType.wire,
            'textContent': c.textContent,
            'imagePng': c.imagePng == null ? null : hexOut(c.imagePng!),
            'contentHash': c.contentHash,
            'reps': c.representations.length,
          };
        }(),
      },
  ];
}

const _ageKeys = {
  AgeUnit.minutes: 'minutesAgo',
  AgeUnit.hours: 'hoursAgo',
  AgeUnit.days: 'daysAgo',
  AgeUnit.months: 'monthsAgo',
};

const signer = ApiSigner(
  accessKey: 'a101',
  secretKey: 'TEST-ONLY-NOT-THE-REAL-SECRET-00',
);

/// Suites whose error text is part of the observable behaviour.
const exactErrorSuites = {'flow.buildSessionValue'};

// ------------------------------------------------------------ adapters
final Map<String, Object? Function(List<Object?> a)> adapters = {
  'tlv.build': (a) =>
      hexOut(buildTlvFrame((a[0] as num).toInt(), unhex(a[1] as String))),
  'tlv.buildJson': (a) {
    final p = parseTlvFrame(
      buildJsonTlvFrame(a[0] as String, (a[1] as num).toInt()),
    )!;
    final body = p.type == BinaryType.jsonGzip
        ? gzip.decode(p.payload)
        : p.payload;
    return {'type': p.type, 'body': utf8.decode(body)};
  },
  'tlv.parse': (a) {
    final f = parseTlvFrame(unhex(a[0] as String));
    return f == null ? null : {'type': f.type, 'payload': hexOut(f.payload)};
  },
  'tlv.stream': (a) {
    final d = a[0] == null
        ? TlvStreamDecoder()
        : TlvStreamDecoder((a[0] as num).toInt());
    return [
      for (final c in a[1] as List)
        () {
          Map<String, Object?> r;
          try {
            r = {
              'frames': [
                for (final f in d.feed(unhex(c as String)))
                  {'type': f.type, 'payload': hex(f.payload)},
              ],
            };
          } on TlvFrameTooLarge catch (e) {
            r = {'error': e.message};
          }
          return {...r, 'pending': d.pendingBytes()};
        }(),
    ];
  },
  'flow.buildSessionValue': (a) =>
      hexOut(buildFlowSessionValue(a[0] as String, unhex(a[1] as String))),
  'flow.parseSessionValue': (a) {
    final v = parseFlowSessionValue(unhex(a[0] as String));
    return v == null
        ? null
        : {'sessionId': v.sessionId, 'body': hexOut(v.body)};
  },
  'flow.buildEnvelope': (a) {
    final f = a[3] is JsUndefined
        ? buildFlowEnvelopeTlv(a[0] as String, a[1] as String, a[2])
        : buildFlowEnvelopeTlv(
            a[0] as String,
            a[1] as String,
            a[2],
            (a[3] as num).toInt(),
          );
    final p = parseTlvFrame(f)!;
    final v = parseFlowSessionValue(p.payload)!;
    final body = p.type == BinaryType.jsonGzip ? gzip.decode(v.body) : v.body;
    return {'type': p.type, 'sid': v.sessionId, 'body': utf8.decode(body)};
  },
  'flow.parseTlvPayload': (a) {
    final p = parseFlowTlvPayload((a[0] as num).toInt(), unhex(a[1] as String));
    return p == null ? null : flowPayloadOut(p);
  },
  'flow.streamDecoder': (a) {
    final d = FlowTlvStreamDecoder();
    return [
      for (final c in a[0] as List)
        [for (final p in d.feed(unhex(c as String))) flowPayloadOut(p)],
    ];
  },
  'flow.parseMessage': (a) {
    final r = parseFlowMessage(a[0]);
    return r == null ? null : {'name': r.name, 'payload': r.payload};
  },
  'ogg.build': (a) {
    final serial = ((a[5] as num) * 0xFFFFFFFF).floor() & 0xFFFFFFFF;
    return hexOut(
      buildOggOpusFile(
        [for (final p in a[0] as List) unhex(p as String)],
        sampleRate: (a[1] as num).toInt(),
        channels: (a[2] as num).toInt(),
        frameDurationMs: a[3] as num,
        preSkip48k: (a[4] as num).toInt(),
        serial: serial,
        vendor: fixtureOggVendor,
      ),
    );
  },
  'ogg.parse': (a) {
    final r = parseOggOpus(unhex(a[0] as String));
    return {
      'frames': [for (final f in r.frames) hexOut(f)],
      'info': r.info?.toJson(),
    };
  },
  'ogg.magic': (a) => {
    'ogg': isOggFile(unhex(a[0] as String)),
    'wav': isWavFile(unhex(a[0] as String)),
  },
  'ogg.crc': (a) => computeOggPageCrc(
    Uint8List.fromList([...List.filled(27, 0), ...unhex(a[0] as String)]),
  ),
  'wav.encode': (a) => hexOut(
    encodeWav(
      [for (final c in a[3] as List) ints(c)],
      sampleRate: (a[0] as num).toInt(),
      channels: (a[1] as num).toInt(),
      bitsPerSample: (a[2] as num).toInt(),
    ),
  ),
  'gate.show': (a) => shouldShowDictationMiddleResult(
    mode: m(a[0])['mode'],
    screenQueryActive: m(a[0])['screenQueryActive'],
    settingEnabled: m(a[0])['settingEnabled'],
  ),
  'gate.wire': (a) => wantsPartialResultsWireValue(
    mode: m(a[0])['mode'],
    screenQueryActive: m(a[0])['screenQueryActive'],
    settingEnabled: m(a[0])['settingEnabled'],
  ),
  'transcript.txt': (a) => buildTranscriptTxt(
    segs(a[0]),
    opt<Map<String, Object?>>(a[1]),
    withTimestamps: a[2] as bool,
    withSpeakers: a[3] as bool,
  ),
  'transcript.srt': (a) => buildTranscriptSrt(
    segs(a[0]),
    opt<Map<String, Object?>>(a[1]),
    withSpeakers: a[2] as bool,
  ),
  'transcript.has': (a) => hasExportableTranscript(segs(a[0])),
  'transcript.resolve': (a) => resolveSegmentSpeaker(
    opt<String>(a[0]),
    (a[1] as num).toInt(),
    opt<Map<String, Object?>>(a[2]),
  ),
  'context.format': (a) => formatContextForDisplay(m(a[0]), a[1]),
  'mask': (a) {
    final o = opt<Map<String, Object?>>(a.length > 1 ? a[1] : null);
    return maskForLog(
      a[0],
      head: (opt<num>(o?['head']))?.toInt(),
      tail: (opt<num>(o?['tail']))?.toInt(),
    );
  },
  'pkce': (a) {
    final p = createPkcePair(unhex(a[0] as String));
    return {'verifier': p.verifier, 'challenge': p.challenge};
  },
  'launchArgs': (a) => hasPromoBlockingLaunchArgs(
    (a[0] as List).cast<String>(),
    isPackaged: a[1] as bool,
  ),
  'feed.parse': (a) {
    final r = parseUpdateFeedManifest(opt<String>(a[0]));
    return r == null ? null : {'version': r.version, 'fileUrls': r.fileUrls};
  },
  'feed.pick': (a) =>
      pickInstallerUrl((a[0] as List).cast<String>(), a[1] as String),
  'notes': (a) => normalizeReleaseNotes(a[0]),
  'dist.normalize': (a) => normalizeDistributionId(a[0]),
  'dist.fromBinary': (a) =>
      resolveDistributionFromBinary(opt<Map<String, Object?>>(a[0]), a[1]),
  'dist.decideWrite': (a) {
    final r = decideDistributionWrite(a[0] as String, opt<String>(a[1]));
    return {'shouldWrite': r.shouldWrite, 'newValue': ?r.newValue};
  },
  'dist.effective': (a) =>
      resolveEffectiveDistribution(opt<String>(a[0]), a[1] as String),
  'lang.defaultVariant': (a) =>
      defaultVariantForBase(a[0] as String, a[1] as String),
  'lang.defaultMap': (a) => buildDefaultOutputLanguageMap(a[0] as String),
  'lang.merge': (a) =>
      mergeOutputLanguageMap(opt<Map<String, Object?>>(a[0]), a[1] as String),
  'lang.labelKey': (a) => systemLocaleVariantLabelKey(a[0] as String),
  'lang.normalizeOs': (a) => normalizeOsLocale(a[0] as String),
  'lang.spoken': (a) => [
    for (final e in tables.spokenLanguages) {'code': e.$1, 'nativeName': e.$2},
  ],
  'lang.sanitize': (a) => sanitizeSpokenLanguages(a[0]),
  'lang.applyVariants': (a) =>
      applyVariantsToSpokenLanguages((a[0] as List).cast<String>(), m(a[1])),
  'tlang.uiToTarget': (a) => uiLocaleToTargetLang(a[0] as String),
  'tlang.list': (a) => {
    'list': tables.translationLanguages,
    'def': tables.defaultTargetLanguage,
  },
  'layout.stack': (a) {
    final b = rect(a[0]);
    final op = a[1] as bool, mic = a[2] as bool;
    return {
      'capsule': capsuleTopY(b),
      'anchor': micTipAnchorTopY(b, op),
      'anchorOff': micTipAnchorOffsetAboveRecordingTipY(b, op),
      'micTop': micTipTopOffsetAboveRecordingTipY(b, op),
      'mode': modeTipAnchorOffsetAboveRecordingTipY(
        b,
        micTipVisible: mic,
        operationTip: op,
      ),
    };
  },
  'layout.floatBarSlot': (a) =>
      floatBarSlot(rect(a[0]), a[1] as num, a[2] as num, a[3] as num).toJson(),
  'layout.dragHelperSlot': (a) => dragHelperSlot(
    rect(a[0]),
    a[1] as num,
    a[2] as num,
    a[3] == null ? null : rect(a[3]),
  ).toJson(),
  'layout.boundsEqual': (a) => rect(a[0]) == rect(a[1]),
  'text.countWords': (a) => countWords(a[0] as String),
  'layout.cursorInside': (a) => cursorInsideBounds((
    x: m(a[0])['x'] as num,
    y: m(a[0])['y'] as num,
  ), rect(a[1])),
  'layout.winSize': (a) {
    final s = opt<Map<String, Object?>>(a[0]);
    final r = resolveMainWindowSize(
      s == null ? null : (width: s['width'] as num, height: s['height'] as num),
      (width: m(a[1])['width'] as num, height: m(a[1])['height'] as num),
    );
    return {'width': r.width, 'height': r.height};
  },
  'constants.flowConnTimeout': (a) => flowConnTimeoutMs((a[0] as num).toInt()),
  'err.map': (a) => a[1] is JsUndefined
      ? mapErrorToCode(a[0] as String)
      : mapErrorToCode(a[0] as String, a[1] as bool),
  'err.response': (a) => errOut(
    _noNullDetails(
      createErrorResponse(
        opt<String>(a[0]),
        opt<Map<String, Object?>>(a[1]),
        a[2] is JsUndefined ? true : a[2] as bool,
      ),
    )!,
  ),
  'err.fromCode': (a) => errOut(
    createErrorFromCode(
      (a[0] as num).toInt(),
      opt<String>(a[1]),
      opt<Map<String, Object?>>(a[2]),
    ),
  ),
  'err.predicates': (a) => {
    'auth': isAuthError(a[0]),
    'conn': isConnectionError(a[0]),
    'voice': isVoiceError(a[0]),
    'session': isSessionError(a[0]),
    'feedback': isFeedbackError(a[0]),
    'cancelled': isCancelledError(a[0]),
  },
  'err.tables': (a) => {
    'msgs': {
      for (final e in tables.defaultErrorMessages.entries) '${e.key}': e.value,
    },
    'keys': {
      for (final e in tables.errorMessageKeys.entries) '${e.key}': e.value,
    },
  },
  'hk.bindingCodes': (a) => bindingCodes(
    HotkeyBinding(ints(m(a[0])['keyCodes']), ints(m(a[0])['mouseButtons'])),
  ),
  'hk.codeSetsEqual': (a) => codeSetsEqual(ints(a[0]), ints(a[1])),
  'hk.normalize': (a) => [for (final b in normalizeBindings(a[0])) binOut(b)],
  'hk.parse': (a) => [
    for (final b in parseBindings(opt<String>(a[0]))) binOut(b),
  ],
  'hk.serialize': (a) => serializeBindings(a[0]),
  'hk.primaryAndMouse': (a) {
    final bs = normalizeBindings(a[0]);
    return {'primary': primaryKeyCodes(bs), 'mouse': allMouseButtons(bs)};
  },
  'hk.ids': (a) {
    final id = a[0] as String;
    return {
      'prefix': hotkeyIdPrefix(id),
      'index': hotkeyIdIndex(id),
      'built': bindingHotkeyId(hotkeyIdPrefix(id), 3),
    };
  },
  'hk.mouseLabel': (a) {
    final b = (a[0] as num).toInt();
    final l = mouseButtonLabelKey(b);
    return {
      'label': {'key': l.key, 'params': ?l.params},
      'code': mouseButtonToCode(b),
      'back': codeToMouseButton(mouseButtonToCode(b)),
      'isMouse': isMouseButtonCode(b),
      'isMouseCode': isMouseButtonCode(mouseButtonToCode(b)),
    };
  },
  'kb.displayName': (a) =>
      keyDisplayNameFor((a[0] as num).toInt(), isMac: a[1] as bool),
  'blank': (a) => isBlankSelection(a[0] as String),
  'fieldReset': (a) =>
      isFieldResetCapture(a[0] as String, a[1] as String, a[2] as String),
  'selTr.build': (a) {
    final p = m(a[0]);
    final c = opt<Map<String, Object?>>(p['context']);
    return buildSelectionTranslateRequest(
      text: p['text'] as String,
      targetLang: p['targetLang'] as String,
      fallbackTargetLang: opt<String>(p['fallbackTargetLang']),
      mode: p['mode'] as String,
      requestId: p['requestId'] as String,
      context: c == null
          ? null
          : SelectionContext(
              before: opt<String>(c['before']),
              after: opt<String>(c['after']),
              app: opt<String>(c['app']),
              url: opt<String>(c['url']),
            ),
    );
  },
  'selTr.parse': (a) {
    final t = parseSelectionTranslateResponse(a[0]);
    return t == null ? null : {'translation': t};
  },
  'selTr.error': (a) {
    final e = parseSelectionTranslateError(a[0]);
    return e == null
        ? null
        : {'status': e.status, 'errorKey': e.errorKey, 'detail': e.detail};
  },
  'isLogin': (a) {
    final r = interpretIsLoginResponse(
      httpOk: m(a[0])['httpOk'] as bool,
      body: m(a[0])['body'],
    );
    return {
      'action': r.action.name,
      if (r.action == IsLoginAction.accept) 'data': r.data,
    };
  },
  'corpus': (a) => isValidPastedCorpus(a[0]),
  'imSrc.match': (a) => matchImStyleSourceByApp(
    bundleId: opt<String>(m(a[0])['bundleId']),
    appName: opt<String>(m(a[0])['appName']),
  ),
  'apiAuth.signature': (a) => signer.generateSignature(
    a[0] as String,
    a[1] as String,
    a[2] as String,
    a[3] as String,
    a[4] as String,
    (a[5] as num).toInt(),
    a[6] as String,
    (a[7] as num).toInt(),
  ),
  'apiAuth.header': (a) => signer.generateHeader(
    a[0] as String,
    a[1] as String,
    a[2] as String,
    a[3] as String,
    (a[4] as num).toInt(),
    (a[5] as num).toInt(),
  ),
  'apiAuth.headerFromUrl': (a) => signer.generateHeaderFromUrl(
    a[0] as String,
    a[1] as String,
    a[2] as String,
    a[3] as String,
    (a[4] as num).toInt(),
    (a[5] as num).toInt(),
  ),
  'perm.micStatus': (a) => microphoneStatusFromAck(ack(a[0])).wire,
  'perm.bridgeUnavailable': (a) => isNativeBridgeUnavailable(ack(a[0])),
  'perm.screenCaptureKey': (a) =>
      screenCaptureFailureMessageKey(PermissionState.parse(a[0])),
  'clip.hash': (a) =>
      computeContentHash(ClipContentType.parse(a[0]), a[1] as String),
  'clip.hashBytes': (a) =>
      computeContentHash(ClipContentType.parse(a[0]), unhex(a[1] as String)),
  'clip.htmlText': (a) => htmlToDisplayText(a[0] as String),
  'clip.ignored': (a) => isIgnoredApp(opt<String>(a[0]), a[1] as String),
  'clip.monitor': (a) => runMonitorOps(a[0] as List),
  'clip.sort': (a) => sortClips(clipsOf(a[0])).map((c) => c.id).toList(),
  'clip.filter': (a) => filterClips(clipsOf(a[0]), switch (opt<String>(a[1])) {
    null => null,
    'pinned' => ClipFilter.pinned,
    'text' => ClipFilter.text,
    'html' => ClipFilter.html,
    'image' => ClipFilter.image,
    _ => ClipFilter.file,
  }).map((c) => c.id).toList(),
  'clip.isJson': (a) => isJsonText(opt<String>(a[0])),
  'clip.isUrl': (a) => isUrlText(opt<String>(a[0])),
  'clip.filePaths': (a) => clipFilePaths(clipOf(a[0])),
  'clip.afterDelete': (a) =>
      selectionAfterDelete(clipsOf(a[0]), (a[1] as num).toInt()),
  'clip.move': (a) => moveSelection(
    clipsOf(a[0]),
    opt<num>(a[1])?.toInt(),
    (a[2] as num).toInt(),
  ),
  'clip.relativeTime': (a) {
    final t0 = DateTime.utc(2026, 10, 23, 12);
    final (unit, n) = relativeAge(
      t0.subtract(Duration(milliseconds: (a[0] as num).toInt())),
      t0,
    );
    return unit == AgeUnit.justNow
        ? 'clipboardManager.time.justNow'
        : 'clipboardManager.time.${_ageKeys[unit]}|${jsonEncode({'count': '$n'})}';
  },
};

/// The encoder name written into the OpusTags header when the fixtures were
/// recorded. It is read back from the first recorded Ogg file so the replay
/// builds byte-identical pages.
final String fixtureOggVendor = () {
  final suites =
      (jsonDecode(File('test/fixtures/oracle.json').readAsStringSync())
              as Map)['suites']
          as Map;
  final hex =
      ((suites['ogg.build'] as List).first as Map)['out']['\$hex'] as String;
  final bytes = unhex(hex);
  final tags = ascii.encode('OpusTags');
  for (var i = 0; i + tags.length + 4 <= bytes.length; i++) {
    var hit = true;
    for (var j = 0; j < tags.length && hit; j++) {
      hit = bytes[i + j] == tags[j];
    }
    if (!hit) continue;
    final at = i + tags.length;
    final len =
        bytes[at] |
        bytes[at + 1] << 8 |
        bytes[at + 2] << 16 |
        bytes[at + 3] << 24;
    return ascii.decode(bytes.sublist(at + 4, at + 4 + len));
  }
  throw StateError('no OpusTags header in the ogg.build fixture');
}();

void main() {
  final fixture = File('test/fixtures/oracle.json');
  final suites =
      (jsonDecode(fixture.readAsStringSync()) as Map)['suites']
          as Map<String, Object?>;

  test('every oracle suite has a Dart adapter', () {
    expect(
      suites.keys.where((k) => !adapters.containsKey(k)).toList(),
      isEmpty,
    );
  });

  for (final entry in suites.entries) {
    final adapter = adapters[entry.key];
    if (adapter == null) continue;
    test('oracle: ${entry.key}', () {
      final failures = <String>[];
      final cases = entry.value as List;
      for (var i = 0; i < cases.length; i++) {
        final c = cases[i] as Map;
        final args = (dec(c['args']) as List).cast<Object?>();
        final expected = c['out'];
        Object? actual;
        Object? thrown;
        try {
          actual = adapter(args);
        } catch (e) {
          thrown = e;
        }
        if (expected is Map && expected.containsKey(r'$error')) {
          if (thrown == null) {
            failures.add(
              '#$i ${jsonEncode(c['args'])}: expected error "${expected[r'$error']}", got ${jsonEncode(actual)}',
            );
          } else if (exactErrorSuites.contains(entry.key) &&
              !'$thrown'.contains(expected[r'$error'] as String)) {
            failures.add(
              '#$i: error text "$thrown" != "${expected[r'$error']}"',
            );
          }
          continue;
        }
        if (thrown != null) {
          failures.add(
            '#$i ${jsonEncode(c['args'])}: threw $thrown, expected ${jsonEncode(expected)}',
          );
          continue;
        }
        final want = canon(expected);
        if (!deepEq(actual, want)) {
          failures.add(
            '#$i ${jsonEncode(c['args'])}\n   js:   ${jsonEncode(want)}\n   dart: ${jsonEncode(actual)}',
          );
        }
      }
      if (failures.isNotEmpty) {
        fail(
          '${failures.length}/${cases.length} mismatches in ${entry.key}:\n${failures.take(6).join('\n')}',
        );
      }
    });
  }
}
