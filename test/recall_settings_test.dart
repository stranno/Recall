import 'package:aves/theme/colors.dart';
import 'package:aves/widgets/settings/common/tile_leading.dart';
import 'package:provider/provider.dart';
import 'package:aves/widgets/settings/recall.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _TestPalette extends AvesColorsData {
  @override
  Color get neutral => Colors.white;
  @override
  Color fromHue(double hue) => HSLColor.fromAHSL(1, hue, .8, .6).toColor();
  @override
  Color? fromBrandColor(Color? color) => color;
}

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

  testWidgets('The cloud uses the gallery ring and compact icon size', (tester) async {
    final palette = _TestPalette();
    await tester.pumpWidget(MaterialApp(home: Provider<AvesColorsData>.value(
      value: palette, child: Scaffold(body: Builder(builder: RecallSection().icon)),
    )));
    final leading = tester.widget<SettingsTileLeading>(find.byType(SettingsTileLeading));
    expect(leading.color, palette.recall);
    expect(leading.color, isNot(palette.navigation));
    expect(tester.widget<Icon>(find.byIcon(Icons.cloud_outlined)).size, 18);
  });

  testWidgets('Catalog scans the saved topic only and shows its snapshot', (tester) async {
    var scanned = false;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      final args = call.arguments as Map;
      if (call.method == 'inventory') return [
        {'scope':'-1000000000012/7','title':'Travel', 'synced':scanned ? 1735800000000 : 0, 'photos':1},
      ];
      if (call.method == 'scanPage' || call.method == 'records') {
        expect(args['scope'], '-1000000000012/7');
        expect(args['account'], 45);
        if (call.method == 'records') return [
          {'name':'Trip.jpg','kind':'photos','sent':1735800000,'captured':0,'width':0,'bytes':3456},
        ];
        scanned = true;
        return {'done':true,'checked':1};
      }
      return {'state':'ready','account':45,'online':true};
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final section = RecallSection();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) =>
      FutureBuilder(future: section.tiles(context), builder: (context, snapshot) =>
        snapshot.hasData ? snapshot.requireData.first.build(context) : const SizedBox())))));
    await tester.pumpAndSettle();
    for (final name in ['Telegram','Remote catalog','Scan','Browse']) {
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
    }
    expect(find.text('Trip.jpg'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
