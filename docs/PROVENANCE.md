# Provenance

This file records where Audar Capture's code came from. It is kept so that the project's history
stays transparent. It must be reviewed before the first public release.

## Origin

Audar Capture began on 2026-10-22 (commit `8603b09`) as a clean-room Flutter reimplementation of
the observable behaviour of **Genspark Speakly 1.5.4809**, a third-party macOS voice-dictation
client. The process was:

1. The distributed macOS app was analysed statically: the JavaScript bundle (`app.asar`) was read,
   and the native helper (`libNativeHelper.dylib`) was decompiled with Ghidra.
2. A functional specification was written from that analysis (`docs/SPEC.md`).
3. The application was written in Dart/Flutter and Swift from the specification. According to the
   original authors, no original source code was copied.

Speech recognition, sign-in, meeting notes and translation were later moved to AudarAI's own
service (`api.audarai.com`), and the app was renamed to Audar and then Audar Capture.

## Removed from the working tree

These files were removed during the open-source preparation. They remain in Git history (last
present at commit `d1d5ad9`):

- `docs/ANALYSIS.md` and `docs/evidence/`: reverse-engineering notes on the reference client
- `tool/asar_extract.py`: unpacks the reference client's `app.asar`
- `tool/run_oracle.sh`, `tool/oracle/oracle.js`, `tool/oracle/scroll_stitch_oracle.js`: ran the
  reference client's JavaScript modules to record test fixtures

## Still in the tree and derived from the reference client

- `test/fixtures/oracle.json`, `test/fixtures/scroll_stitch_oracle.json`: inputs and outputs
  recorded from the reference client's modules, replayed by `test/differential/`.
- `lib/core/data/tables.g.dart`: key display names, error messages and language lists reproduced
  verbatim from those fixtures (via `tool/gen_tables.py`).
- `docs/SPEC.md`: still describes the reference client in places; must be rewritten.
- Modules kept only for tests and not used by the running app: `lib/core/auth/auth_helpers.dart`
  (reference request signing, deep-link parsing), `lib/core/audio/ogg_opus.dart`,
  `lib/core/protocol/flow_tlv.dart`, `lib/core/net/stream_parsers.dart`,
  `lib/core/update/update_helpers.dart`, `lib/core/native/cursor_text.dart`,
  `lib/core/native/insertion.dart`, `lib/core/translate/selection_translate.dart`,
  `lib/core/imstyle/im_style.dart`, `lib/core/text/context_formatter.dart`,
  `lib/core/text/mask_for_log.dart`, `lib/core/audio/wav_encoder.dart`.
- Behaviour, layout and design tokens throughout `lib/` and `macos/Runner/` follow the reference
  client, and many code comments refer to it as "the original".
- `lib/core/config/text_operation_config.dart` lists the bundle identifier of a Genspark browser
  among the browsers it recognises (an app-compatibility entry).

## Third-party material

- Platform runner files in `macos/`, `windows/` and `linux/` come from the Flutter project
  template (© The Flutter Authors, BSD 3-Clause licence).
- Dart packages are used under their own licences; see `pubspec.yaml` and `pubspec.lock`.
- The Audar Capture logo and icons in `assets/` and the platform icon sets are AudarAI assets.

## Licence status

No licence has been applied yet. AudarAI intends to release independently owned code under the
Apache License 2.0 after a rights review of the material listed above.
