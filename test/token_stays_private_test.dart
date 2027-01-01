import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fathom/api/jellyfin_client.dart';
import 'package:flutter_test/flutter_test.dart';

/// Records what goes over the wire and answers as the test says.
class _Wire implements HttpClientAdapter {
  final int status;
  final List<RequestOptions> seen = [];
  _Wire(this.status);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    seen.add(options);
    return ResponseBody.fromBytes(utf8.encode(''), status);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  // The sign-in token opens the whole account. It must not sit in addresses
  // handed to the desktop (other programs read "now playing" details) or in
  // lines printed to a log people paste into bug reports.
  test('art addresses given to the system carry no sign-in token', () {
    for (final path in [
      'lib/state/mpris_integration.dart',
      'lib/state/smtc_integration.dart',
      'lib/screens/player_screen.dart',
      'lib/screens/exo_player_screen.dart',
    ]) {
      final src = File(path).readAsStringSync();
      final art = RegExp(r"Images/Primary'\s*\n\s*'\?[^\n]*").allMatches(src);
      expect(art, isNotEmpty, reason: '$path builds an art address');
      for (final m in art) {
        expect(m.group(0), isNot(contains('accessToken')), reason: path);
        expect(m.group(0)!.toLowerCase(), isNot(contains('apikey')),
            reason: path);
      }
    }
  });

  test('the cast log line hides the token', () {
    final src = File('lib/state/cast.dart').readAsStringSync();
    expect(src, contains(r'url=${redactUrl(url)}'));
    expect(RegExp(r"debugPrint\([^\n]*url=\$url").hasMatch(src), isFalse);
  });

  test('signing out ends the token on the server', () async {
    final wire = _Wire(204);
    final client = JellyfinClient(
      deviceId: 'd',
      httpClient: Dio()..httpClientAdapter = wire,
    );
    expect(await client.logout('http://jf.test:8096', 'tok-123'), isTrue);
    expect(wire.seen, hasLength(1));
    expect(wire.seen.single.method, 'POST');
    expect(wire.seen.single.uri.toString(),
        'http://jf.test:8096/Sessions/Logout');
    expect('${wire.seen.single.headers['Authorization']}', contains('tok-123'));
  });

  test('a server that refuses or is away never stops the sign-out', () async {
    final client = JellyfinClient(
      deviceId: 'd',
      httpClient: Dio()..httpClientAdapter = _Wire(401),
    );
    expect(await client.logout('http://jf.test:8096', 'gone'), isFalse);
  });

  test('removing an account calls the server after forgetting it', () {
    final src = File('lib/state/session_controller.dart').readAsStringSync();
    final body = src.substring(src.indexOf('Future<void> removeAccount'),
        src.indexOf('/// Replace the active'));
    expect(body.indexOf('_store.save'), greaterThan(0));
    expect(body.indexOf('.logout(session.baseUrl'),
        greaterThan(body.indexOf('_store.save')));
  });
}
