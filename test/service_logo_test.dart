import 'dart:io';

import 'package:fathom/models/arr.dart';
import 'package:fathom/models/download_client.dart';
import 'package:fathom/widgets/service_logo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every app logo has its file, listed where it came from', () {
    final sources = File('assets/logos/SOURCES.md').readAsStringSync();
    for (final k in AppLogoKind.values) {
      expect(File('assets/logos/${k.name}.png').existsSync(), isTrue, reason: k.name);
      expect(sources, contains('${k.name}.png'), reason: k.name);
    }
    // Every Arr app and download client maps to one.
    for (final k in ArrKind.values) {
      arrLogoKind(k);
    }
    for (final k in DownloadClientKind.values) {
      downloadClientLogoKind(k);
    }
  });

  testWidgets('a logo takes the color around it, like an Icon', (t) async {
    await t.pumpWidget(const MaterialApp(
      home: IconTheme(
        data: IconThemeData(color: Colors.orange),
        child: AppLogo(AppLogoKind.radarr, size: 20),
      ),
    ));
    final img = t.widget<Image>(find.byType(Image));
    expect(img.color, Colors.orange);
    expect(img.colorBlendMode, BlendMode.srcIn);
    expect(img.width, 20);
  });
}
