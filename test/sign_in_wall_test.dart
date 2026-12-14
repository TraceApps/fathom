// A sign-in proxy (Authentik, Authelia) in front of an app answers Fathom's
// API calls with its login: a redirect, and once that's followed, a web page.
// Every client has to say so in words a person can act on, and nothing else
// may be taken for one.
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fathom/api/arr_client.dart';
import 'package:fathom/api/bazarr_client.dart';
import 'package:fathom/api/download_clients.dart';
import 'package:fathom/api/error_text.dart';
import 'package:fathom/api/jellyfin_client.dart';
import 'package:fathom/api/seerr_client.dart';
import 'package:fathom/api/sign_in_wall.dart';
import 'package:fathom/l10n/l10n.dart';
import 'package:fathom/models/arr.dart';
import 'package:flutter_test/flutter_test.dart';

const _html = {
  Headers.contentTypeHeader: ['text/html; charset=utf-8'],
};
const _json = {
  Headers.contentTypeHeader: ['application/json'],
};

/// Answers every request the way [answer] says.
class _Server implements HttpClientAdapter {
  _Server(this.answer);
  final ResponseBody Function(RequestOptions o) answer;

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? body,
    Future<void>? cancelFuture,
  ) async => answer(o);

  @override
  void close({bool force = false}) {}
}

/// Authentik, as Dio sees it: a GET is redirected and lands on the login page;
/// anything else gets the redirect itself.
ResponseBody _authentik(RequestOptions o) => o.method == 'GET'
    ? _after(
        ResponseBody.fromString(
          '<html><title>authentik</title></html>',
          200,
          headers: _html,
        ),
        [
          RedirectRecord(
            302,
            'GET',
            Uri.parse('https://auth.example.com/application/o/authorize/'),
          ),
        ],
      )
    : ResponseBody.fromString(
        '',
        302,
        headers: {
          'location': ['https://auth.example.com/application/o/authorize/'],
        },
      );

/// [body], as if it came at the end of [redirects].
ResponseBody _after(ResponseBody body, List<RedirectRecord> redirects) =>
    body..redirects = redirects;

Dio _dio(ResponseBody Function(RequestOptions o) answer) =>
    Dio()..httpClientAdapter = _Server(answer);

Future<String> _said(Future<Object?> Function() call) async {
  try {
    await call();
  } catch (e) {
    return errorText(e);
  }
  fail('expected the call to fail');
}

void main() {
  const url = 'https://media.example.com';

  group('behind a sign-in proxy, each app says so', () {
    test('Sonarr, Radarr and Lidarr: reading and writing', () async {
      for (final kind in ArrKind.values) {
        final ArrClient c = switch (kind) {
          ArrKind.sonarr => SonarrClient(url, 'k', dio: _dio(_authentik)),
          ArrKind.radarr => RadarrClient(url, 'k', dio: _dio(_authentik)),
          ArrKind.lidarr => LidarrClient(url, 'k', dio: _dio(_authentik)),
        };
        final wall = tr.errAppSignInWall(kind.appName);
        expect(await _said(c.status), wall, reason: '${kind.appName} GET');
        expect(await _said(() => c.createTag('x')), wall,
            reason: '${kind.appName} POST');
      }
    });

    test('Prowlarr and Bazarr', () async {
      expect(
        await _said(ProwlarrClient(url, 'k', dio: _dio(_authentik)).status),
        tr.errAppSignInWall('Prowlarr'),
      );
      expect(
        await _said(BazarrClient(url, 'k', dio: _dio(_authentik)).version),
        tr.errAppSignInWall('Bazarr'),
      );
    });

    test('qBittorrent (its sign-in is a POST) and SABnzbd', () async {
      expect(
        await _said(QbitClient(url, 'u', 'p', dio: _dio(_authentik)).version),
        tr.errAppSignInWall('qBittorrent'),
      );
      expect(
        await _said(SabClient(url, 'k', dio: _dio(_authentik)).version),
        tr.errAppSignInWall('SABnzbd'),
      );
    });

    test('Seerr: a guarded call, and an error that reaches the screen bare',
        () async {
      final s = SeerrClient(url, 'k', dio: _dio(_authentik));
      expect(await _said(() => s.clearMediaData(1)),
          tr.errAppSignInWall('Seerr'));
      expect(await _said(() => s.person(1)), tr.errAppSignInWall('Seerr'));
    });

    test('Jellyfin sign-in', () async {
      final j = JellyfinClient(deviceId: 'd', httpClient: _dio(_authentik));
      expect(
        await _said(
          () => j.authenticateByName(baseUrl: url, username: 'a', password: 'b'),
        ),
        tr.errSignInWall,
      );
    });
  });

  group('nothing else is taken for a sign-in page', () {
    test('http sent on to https, landing on the data', () async {
      final c = SonarrClient(
        'http://media.example.com',
        'k',
        dio: _dio(
          (o) => _after(
            ResponseBody.fromString(
              jsonEncode({'appName': 'Sonarr', 'version': '4.0.20'}),
              200,
              headers: _json,
            ),
            [RedirectRecord(301, 'GET', Uri.parse('$url/api/v3/system/status'))],
          ),
        ),
      );
      expect((await c.status()).version, '4.0.20');
    });

    test('a POST redirected to the same path on https', () async {
      final e = DioException(
        requestOptions: RequestOptions(
          path: 'http://media.example.com/api/v3/tag',
          method: 'POST',
        ),
        response: Response(
          requestOptions: RequestOptions(path: ''),
          statusCode: 301,
          headers: Headers.fromMap({
            'location': ['$url/api/v3/tag'],
          }),
        ),
        type: DioExceptionType.badResponse,
      );
      expect(isSignInWall(e), isFalse);
      expect(arrAppErrorMessage('Sonarr', e), tr.errAppCode('Sonarr', '301'));
    });

    test('Jellyfin sending an address without its URL base to its own page',
        () async {
      final dio = guardSignInWall(
        _dio(
          (o) => _after(
            ResponseBody.fromString('<html>Jellyfin</html>', 200,
                headers: _html),
            [RedirectRecord(302, 'GET', Uri.parse('$url/jellyfin/web/'))],
          ),
        ),
        null,
      );
      final r = await dio.get<Object?>('$url/System/Info/Public');
      expect(r.data, '<html>Jellyfin</html>');
    });

    test('http sent on to the https sign-in-free web page of the same server',
        () async {
      final dio = guardSignInWall(
        _dio(
          (o) => _after(
            ResponseBody.fromString('<html></html>', 200, headers: _html),
            [RedirectRecord(301, 'GET', Uri.parse('$url/web/'))],
          ),
        ),
        null,
      );
      final r = await dio.get<Object?>('http://media.example.com/x');
      expect(r.data, '<html></html>');
    });

    test('a POST sent on under the URL base the address left out', () async {
      final c = SonarrClient(
        url,
        'k',
        dio: _dio(
          (o) => ResponseBody.fromString(
            '',
            307,
            headers: {
              'location': ['/sonarr/api/v3/tag'],
            },
          ),
        ),
      );
      expect(await _said(() => c.createTag('x')), tr.errAppCode('Sonarr', '307'));
    });

    test('a web page with no redirect in front of it', () async {
      final c = SonarrClient(
        url,
        'k',
        dio: _dio((o) => ResponseBody.fromString('<html></html>', 200,
            headers: _html)),
      );
      expect(await _said(c.status), isNot(tr.errAppSignInWall('Sonarr')));
    });

    test('a request for plain text is left alone', () async {
      final dio = guardSignInWall(
        _dio(
          (o) => _after(
            ResponseBody.fromString('<html>log</html>', 200, headers: _html),
            [RedirectRecord(302, 'GET', Uri.parse('$url/x'))],
          ),
        ),
        null,
      );
      final r = await dio.get<String>(
        '$url/log',
        options: Options(responseType: ResponseType.plain),
      );
      expect(r.data, '<html>log</html>');
    });

    test('a refused key is still a refused key', () async {
      final c = SonarrClient(
        url,
        'k',
        dio: _dio((o) => ResponseBody.fromString('', 401, headers: _json)),
      );
      expect(await _said(c.status), tr.errAppRejectedKey('Sonarr'));
    });
  });
}
