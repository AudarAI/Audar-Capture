import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

/// Minimal duplex socket the flow client needs; lets tests plug in a fake.
abstract interface class FlowSocket {
  /// Binary frames as [Uint8List]; text frames as [String].
  Stream<Object> get messages;
  void send(Uint8List data);
  Future<void> close([int? code, String? reason]);
}

typedef FlowSocketConnector = Future<FlowSocket> Function(Uri url, Map<String, String> headers);

class IoFlowSocket implements FlowSocket {
  IoFlowSocket(this._ws);
  final WebSocket _ws;

  static Future<FlowSocket> connect(Uri url, Map<String, String> headers) async =>
      IoFlowSocket(await WebSocket.connect(url.toString(), headers: headers));

  @override
  Stream<Object> get messages => _ws.map((m) => m is List<int> && m is! Uint8List ? Uint8List.fromList(m) : m as Object);

  @override
  void send(Uint8List data) => _ws.add(data);

  @override
  Future<void> close([int? code, String? reason]) => _ws.close(code, reason);
}
