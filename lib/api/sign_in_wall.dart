import 'package:dio/dio.dart';

/// A sign-in proxy (Authentik, Authelia, oauth2-proxy and the like) in front
/// of a whole site answers an API call with its own login: a redirect away,
/// and, once that is followed, the login's web page. Sonarr, Seerr, Jellyfin
/// and the rest never answer their API that way, so either one means the
/// proxy is in the way, which the person can fix (let the API through), where
/// "sent something unexpected" told them nothing.
class SignInWall implements Exception {
  const SignInWall(this.app);

  /// The app the request was for ("Sonarr"), or null for the Jellyfin server.
  final String? app;

  @override
  String toString() => 'A sign-in page answered instead of the server';
}

/// Turns the login page a followed redirect lands on into an error carrying
/// [SignInWall], before anything tries to read it as data. Only for requests
/// that expect data, and only when the redirects left the server for another
/// address: the proxies' logins live elsewhere, while a redirect that stays
/// (Jellyfin sending an address typed without its URL base to its own web
/// page) is the server itself. Requests for plain text or bytes are left alone.
class SignInWallGuard extends Interceptor {
  const SignInWallGuard(this.app);

  /// See [SignInWall.app].
  final String? app;

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    if (response.requestOptions.responseType == ResponseType.json &&
        response.redirects.isNotEmpty &&
        _otherOrigin(response.requestOptions.uri, response.realUri) &&
        _isHtml(response)) {
      handler.reject(
        DioException(
          requestOptions: response.requestOptions,
          response: response,
          type: DioExceptionType.badResponse,
          error: SignInWall(app),
        ),
        true,
      );
      return;
    }
    handler.next(response);
  }
}

/// Adds a [SignInWallGuard] for [app] to [dio] once, and returns it.
Dio guardSignInWall(Dio dio, String? app) {
  if (!dio.interceptors.any((i) => i is SignInWallGuard)) {
    dio.interceptors.add(SignInWallGuard(app));
  }
  return dio;
}

/// Whether [e] is a sign-in proxy answering instead of the server: the login
/// page [SignInWallGuard] caught, or a redirect left unfollowed (Dio follows
/// them only for GET) to another page. A redirect to the same path, or to it
/// under a URL base the address left out (Sonarr's answer to that), is not
/// one, nor is http to https.
bool isSignInWall(DioException e) {
  if (e.error is SignInWall) return true;
  final r = e.response;
  final code = r?.statusCode;
  if (r == null || code == null || code < 300 || code > 399) return false;
  final location = r.headers.value('location');
  if (location == null || location.isEmpty) return false;
  final from = e.requestOptions.uri;
  final to = from.resolve(location);
  return !to.path.endsWith(from.path);
}

/// Another server: another host, or another port on it. Moving from http to
/// https on the usual ports is the same server.
bool _otherOrigin(Uri a, Uri b) {
  if (a.host.toLowerCase() != b.host.toLowerCase()) return true;
  if (a.port == b.port) return false;
  return !(a.scheme == 'http' && a.port == 80 && b.scheme == 'https' && b.port == 443);
}

bool _isHtml(Response r) =>
    (r.headers.value(Headers.contentTypeHeader) ?? '').contains('text/html');
