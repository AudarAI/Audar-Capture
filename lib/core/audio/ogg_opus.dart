import 'dart:convert';
import 'dart:typed_data';

import '../js_compat.dart';

const opusTagsVendor = 'audar-capture';
const _oggMagic = [0x4F, 0x67, 0x67, 0x53]; // "OggS"
const _flagBos = 0x02;
const _flagEos = 0x04;

final Uint32List _crcTable = () {
  final t = Uint32List(256);
  for (var i = 0; i < 256; i++) {
    var r = i << 24;
    for (var j = 0; j < 8; j++) {
      r = (r & 0x80000000) != 0 ? ((r << 1) ^ 0x04C11DB7) : (r << 1);
    }
    t[i] = r & 0xFFFFFFFF;
  }
  return t;
}();

/// Ogg CRC-32: poly 0x04C11DB7, init 0, unreflected, no final xor (SPEC A-1).
int oggCrc32(List<int> data) {
  var crc = 0;
  for (final b in data) {
    crc = ((crc << 8) & 0xFFFFFFFF) ^ _crcTable[((crc >>> 24) ^ b) & 0xFF];
  }
  return crc;
}

/// CRC of a page with its checksum field (bytes 22..25) treated as zero.
int computeOggPageCrc(Uint8List page) {
  final copy = Uint8List.fromList(page);
  copy.fillRange(22, 26, 0);
  return oggCrc32(copy);
}

Uint8List buildOpusHead(int channels, int inputSampleRate, int preSkip48k) {
  final b = Uint8List(19);
  b.setRange(0, 8, ascii.encode('OpusHead'));
  ByteData.sublistView(b)
    ..setUint8(8, 1)
    ..setUint8(9, channels)
    ..setUint16(10, preSkip48k, Endian.little)
    ..setUint32(12, inputSampleRate, Endian.little)
    ..setInt16(16, 0, Endian.little)
    ..setUint8(18, 0);
  return b;
}

Uint8List buildOpusTags([String vendor = opusTagsVendor]) {
  final v = utf8.encode(vendor);
  final b = Uint8List(8 + 4 + v.length + 4);
  b.setRange(0, 8, ascii.encode('OpusTags'));
  final view = ByteData.sublistView(b)..setUint32(8, v.length, Endian.little);
  b.setRange(12, 12 + v.length, v);
  view.setUint32(12 + v.length, 0, Endian.little);
  return b;
}

/// One Ogg page carrying exactly one packet.
Uint8List buildOggPage(
  List<int> data,
  int serial,
  int sequence,
  int granule,
  int headerType,
) {
  final lacing = <int>[
    for (var i = 0; i < data.length ~/ 255; i++) 255,
    data.length % 255,
  ];
  final headerLen = 27 + lacing.length;
  final page = Uint8List(headerLen + data.length);
  page.setRange(0, 4, _oggMagic);
  ByteData.sublistView(page)
    ..setUint8(4, 0)
    ..setUint8(5, headerType)
    ..setUint64(6, granule, Endian.little)
    ..setUint32(14, serial, Endian.little)
    ..setUint32(18, sequence, Endian.little)
    ..setUint8(26, lacing.length);
  page.setRange(27, headerLen, lacing);
  page.setRange(headerLen, page.length, data);
  ByteData.sublistView(page).setUint32(22, oggCrc32(page), Endian.little);
  return page;
}

/// Wraps raw Opus packets in an Ogg Opus file (SPEC A-2). [serial] is the
/// stream serial, passed in so output is reproducible.
Uint8List buildOggOpusFile(
  List<List<int>> packets, {
  int sampleRate = 24000,
  int channels = 1,
  num frameDurationMs = 120,
  int preSkip48k = 312,
  required int serial,
  String vendor = opusTagsVendor,
}) {
  final out = BytesBuilder(copy: false);
  var seq = 0;
  out.add(
    buildOggPage(
      buildOpusHead(channels, sampleRate, preSkip48k),
      serial,
      seq++,
      0,
      _flagBos,
    ),
  );
  out.add(buildOggPage(buildOpusTags(vendor), serial, seq++, 0, 0));
  final step = jsRound(48000 * frameDurationMs / 1000).toInt();
  var granule = preSkip48k;
  for (var i = 0; i < packets.length; i++) {
    granule += step;
    final flags = i == packets.length - 1 ? _flagEos : 0;
    out.add(buildOggPage(packets[i], serial, seq++, granule, flags));
  }
  return out.takeBytes();
}

class OpusInfo {
  const OpusInfo({
    required this.sampleRate,
    required this.channels,
    required this.preSkip48k,
    required this.frameDurationMs,
  });
  final int sampleRate;
  final int channels;
  final int preSkip48k;
  final int frameDurationMs;

  Map<String, Object?> toJson() => {
    'sampleRate': sampleRate,
    'channels': channels,
    'preSkip48k': preSkip48k,
    'frameDurationMs': frameDurationMs,
  };
}

class OggOpusParseResult {
  const OggOpusParseResult(this.frames, this.info);
  final List<Uint8List> frames;
  final OpusInfo? info;
}

bool _startsWith(Uint8List b, int offset, List<int> magic) {
  if (b.length - offset < magic.length) return false;
  for (var i = 0; i < magic.length; i++) {
    if (b[offset + i] != magic[i]) return false;
  }
  return true;
}

/// Reads packets and stream info back out of an Ogg Opus file (SPEC A-3).
/// Parsing stops quietly at a truncated page or a missing capture pattern.
OggOpusParseResult parseOggOpus(Uint8List ogg) {
  final frames = <Uint8List>[];
  OpusInfo? head;
  final audioGranules = <int>[];
  var off = 0;
  while (off + 27 <= ogg.length && _startsWith(ogg, off, _oggMagic)) {
    final view = ByteData.sublistView(ogg, off);
    final headerType = view.getUint8(5);
    final granule = view.getUint64(6, Endian.little);
    final nSeg = view.getUint8(26);
    if (off + 27 + nSeg > ogg.length) break;
    var dataLen = 0;
    for (var i = 0; i < nSeg; i++) {
      dataLen += ogg[off + 27 + i];
    }
    final start = off + 27 + nSeg;
    if (start + dataLen > ogg.length) break;
    final data = Uint8List.fromList(ogg.sublist(start, start + dataLen));
    off = start + dataLen;

    if ((headerType & _flagBos) != 0) {
      if (data.length >= 19 && _startsWith(data, 0, ascii.encode('OpusHead'))) {
        final d = ByteData.sublistView(data);
        head = OpusInfo(
          sampleRate: d.getUint32(12, Endian.little),
          channels: d.getUint8(9),
          preSkip48k: d.getUint16(10, Endian.little),
          frameDurationMs: 0,
        );
      }
      continue;
    }
    if (_startsWith(data, 0, ascii.encode('OpusTags'))) continue;
    if (data.isEmpty) continue;
    frames.add(data);
    if (granule > 0 && audioGranules.length < 2) audioGranules.add(granule);
  }
  OpusInfo? info;
  if (head != null) {
    final ms = audioGranules.length == 2
        ? jsRound((audioGranules[1] - audioGranules[0]) / 48).toInt()
        : 0;
    info = OpusInfo(
      sampleRate: head.sampleRate,
      channels: head.channels,
      preSkip48k: head.preSkip48k,
      frameDurationMs: ms,
    );
  }
  return OggOpusParseResult(frames, info);
}

bool isOggFile(Uint8List b) => b.length >= 4 && _startsWith(b, 0, _oggMagic);
bool isWavFile(Uint8List b) =>
    b.length >= 4 && _startsWith(b, 0, ascii.encode('RIFF'));
