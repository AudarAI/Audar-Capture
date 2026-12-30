import 'dart:convert';

/// One parsed server-sent event from the screen-assistant stream.
class SseEvent {
  const SseEvent(this.type, this.data);
  final String type;
  final Object? data;
}

/// Splits complete `\n\n`-terminated frames off [buffer] (SPEC M-14).
/// Returns parsed events and the unconsumed remainder. `[DONE]` and non-JSON
/// payloads are skipped.
({List<SseEvent> events, String rest}) parseSseFrames(String buffer) {
  final parts = buffer.split('\n\n');
  final rest = parts.removeLast();
  final events = <SseEvent>[];
  for (final frame in parts) {
    final data = frame
        .split('\n')
        .where((l) => l.startsWith('data:'))
        .map(
          (l) =>
              l.substring(5).startsWith(' ') ? l.substring(6) : l.substring(5),
        )
        .join('\n');
    if (data.isEmpty || data == '[DONE]') continue;
    try {
      final parsed = jsonDecode(data);
      if (parsed is! Map) continue;
      final d = parsed['data'];
      events.add(
        SseEvent(
          parsed['type'] as String? ?? 'unknown',
          d is Map ? d : (d ?? parsed),
        ),
      );
    } on FormatException {
      continue;
    }
  }
  return (events: events, rest: rest);
}

enum ProxyKind { direct, http, https, socks4, socks5 }

/// First entry of a PAC-style `resolveProxy` result (SPEC M-15).
({ProxyKind kind, String? host, int? port}) parseProxyResult(String raw) {
  final first = raw.split(';').first.trim();
  final m = RegExp(
    r'^(PROXY|HTTPS|SOCKS|SOCKS4|SOCKS5)\s+(.+):(\d+)$',
    caseSensitive: false,
  ).firstMatch(first);
  if (m == null) return (kind: ProxyKind.direct, host: null, port: null);
  final kind = switch (m.group(1)!.toUpperCase()) {
    'PROXY' => ProxyKind.http,
    'HTTPS' => ProxyKind.https,
    'SOCKS5' => ProxyKind.socks5,
    _ => ProxyKind.socks4,
  };
  return (kind: kind, host: m.group(2), port: int.parse(m.group(3)!));
}
