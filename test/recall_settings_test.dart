import 'package:aves/widgets/settings/recall.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const channel = MethodChannel('recall.app/settings');
  for (final bundled in [true, false]) {
    testWidgets('Recall settings render and open Telegram (bundled=$bundled)', (tester) async {
      final calls = <MethodCall>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'updates') return null;
        return {'state': bundled ? 'phone' : 'setup', 'online': false};
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      // Use the same Material implementation as the gallery.
      final section = RecallSection();
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) =>
        FutureBuilder(
          future: section.tiles(context),
          builder: (context, snapshot) => Column(children: [
            if (snapshot.hasData) for (final tile in snapshot.requireData) tile.build(context),
          ]),
        ),
      ))));
      await tester.pumpAndSettle();
      expect(find.byType(ListTile), findsNWidgets(3));
      expect(find.text('Local diagnostics'), findsOneWidget);
      await tester.tap(find.text('Updates'));
      await tester.pump();
      expect(calls.single.method, 'updates');
      await tester.tap(find.text('Telegram'));
      await tester.pumpAndSettle();
      expect(calls.any((call) => call.method == 'open'), isTrue);
      expect(find.text('API ID'), bundled ? findsNothing : findsOneWidget);
      expect(find.text('API hash'), bundled ? findsNothing : findsOneWidget);
      if (bundled) {
        await tester.enterText(find.byType(TextField), '+12025550123');
        await tester.tap(find.text('Sign in by phone'));
        await tester.pumpAndSettle();
        expect(calls.firstWhere((call) => call.method == 'phone').arguments['text'], '+12025550123');
        await tester.tap(find.text('Sign in with QR'));
        await tester.pumpAndSettle();
        expect(calls.any((call) => call.method == 'qr'), isTrue);
      }
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });
  }
}
