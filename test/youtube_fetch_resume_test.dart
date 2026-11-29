import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:fathom/services/youtube_download.dart';

// A dropped connection partway through a chunk (a phone's screen going off,
// Wi-Fi handing over) used to fail the whole download. It picks up from the
// last byte written, and the file comes out whole.
void main() {
  late HttpServer server;
  late Directory dir;
  // 25 MB: three ranged chunks of up to 10 MB.
  final data = Uint8List.fromList(
      List<int>.generate(25 * 1024 * 1024, (i) => (i * 31 + 7) & 0xff));
  var requests = 0;
  var dropped = false;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('fathom_fetch');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      requests++;
      final m = RegExp(r'bytes=(\d+)-(\d+)').firstMatch(req.headers.value('range') ?? '');
      final from = int.parse(m!.group(1)!);
      final to = (int.parse(m.group(2)!)).clamp(0, data.length - 1);
      final res = req.response
        ..statusCode = 206
        ..headers.set('content-range', 'bytes $from-$to/${data.length}')
        ..contentLength = to - from + 1;
      // The second chunk's first try is cut off 3 MB in.
      if (!dropped && from == 10 * 1024 * 1024) {
        dropped = true;
        final socket = await res.detachSocket();
        socket.add(data.sublist(from, from + 3 * 1024 * 1024));
        await socket.flush();
        socket.destroy();
        return;
      }
      res.add(data.sublist(from, to + 1));
      await res.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    dir.deleteSync(recursive: true);
  });

  test('a connection dropped mid-chunk resumes where it stopped', () async {
    final target = '${dir.path}/out.bin';
    await YoutubeDownloader().debugFetch(
        'http://127.0.0.1:${server.port}/v', target, retries: 3);
    final got = File(target).readAsBytesSync();
    expect(dropped, isTrue);
    expect(got.length, data.length);
    expect(got, equals(data), reason: 'the bytes after the drop are not duplicated or lost');
    // Three chunks, plus the one retry.
    expect(requests, 4);
  }, timeout: const Timeout(Duration(minutes: 1)));
}
