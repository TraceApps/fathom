import 'package:fathom/widgets/tv_focus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The TV interface on a computer: Esc is the remote's Back.
void main() {
  Future<int> pressEsc(WidgetTester tester,
      {required bool enabled, bool childTakesEsc = false}) async {
    var backs = 0;
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(MaterialApp(
      home: TvEscapeGoesBack(
        enabled: enabled,
        back: () async {
          backs++;
          return true;
        },
        child: Focus(
          focusNode: node,
          autofocus: true,
          onKeyEvent: (_, e) => childTakesEsc &&
                  e.logicalKey == LogicalKeyboardKey.escape
              ? KeyEventResult.handled
              : KeyEventResult.ignored,
          child: const SizedBox(),
        ),
      ),
    ));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    return backs;
  }

  testWidgets('Esc goes back once when nothing used it', (tester) async {
    expect(await pressEsc(tester, enabled: true), 1);
  });

  testWidgets('a control that uses Esc keeps it (the player hiding its bar)',
      (tester) async {
    expect(await pressEsc(tester, enabled: true, childTakesEsc: true), 0);
  });

  testWidgets('off outside the TV interface on a computer', (tester) async {
    expect(await pressEsc(tester, enabled: false), 0);
  });

  testWidgets('in a text field, Esc leaves the field, not the page',
      (tester) async {
    var backs = 0;
    final field = FocusNode();
    addTearDown(field.dispose);
    // Placed as the app places it: above the Navigator, so focus that
    // leaves a field (onto the page) is still below it.
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => TvEscapeGoesBack(
        enabled: true,
        back: () async {
          backs++;
          return true;
        },
        child: child!,
      ),
      home: Material(
        child: TextField(focusNode: field, autofocus: true),
      ),
    ));
    await tester.pump();
    expect(field.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(field.hasFocus, isFalse);
    expect(backs, 0);
    // The next Esc, out of the field, goes back.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(backs, 1);
  });
}
