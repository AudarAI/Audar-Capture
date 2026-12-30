import 'package:audar/services/edge/edge_server.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the launcher caps the MLX buffer cache before the server loads the model', () {
    final limit = edgeLauncherScript.indexOf('mx.set_cache_limit(');
    final server = edgeLauncherScript.indexOf('import uvicorn');
    expect(limit, greaterThan(0));
    expect(
      limit,
      lessThan(server),
      reason:
          'a limit set after loading would not cover the model\'s first passes',
    );
    expect(edgeLauncherScript, contains('1 << 30'));
  });

  test('a failure to set the limit does not stop the server', () {
    final tryAt = edgeLauncherScript.indexOf('try:');
    final limit = edgeLauncherScript.indexOf('mx.set_cache_limit(');
    final except = edgeLauncherScript.indexOf('except Exception');
    expect(tryAt < limit && limit < except, isTrue);
  });
}
