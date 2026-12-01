import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mijnnoodpakket/core/l10n/strings.dart';
import 'package:mijnnoodpakket/features/pro/pro_providers.dart';
import 'package:mijnnoodpakket/features/wiki/wiki_tab_paywall.dart';

import 'fake_purchase.dart';

/// Een minimale schil met vijf "tabbladen": de knoppen wisselen het gekozen tabblad, zoals de navigatiebalk doet.
class _Harness extends StatefulWidget {
  const _Harness({required this.start});
  final int start;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  late int _i = widget.start;

  @override
  Widget build(BuildContext context) => WikiTabPaywall(
        selectedIndex: _i,
        child: Scaffold(
          body: Center(child: Text('tab $_i')),
          bottomNavigationBar: Row(children: [
            for (var k = 0; k < 5; k++)
              Expanded(child: TextButton(key: Key('go-$k'), onPressed: () => setState(() => _i = k), child: Text('naar $k'))),
          ]),
        ),
      );
}

Future<void> pump(WidgetTester t, {required bool pro, int start = 0}) async {
  t.view.physicalSize = const Size(1080, 2200);
  t.view.devicePixelRatio = 2.75;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      proUnlockedProvider.overrideWithValue(pro),
      purchaseServiceProvider.overrideWithValue(FakePurchaseService()),
    ],
    child: MaterialApp(
      locale: const Locale('nl', 'NL'),
      supportedLocales: const [Locale('nl', 'NL')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: _Harness(start: start),
    ),
  ));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('nl_NL'));

  testWidgets('zonder Pro: naar Wat nu? gaan opent de paywall met stappenplannen en noodhacks, en Bel 112 staat erin', (t) async {
    await pump(t, pro: false);
    expect(find.byKey(const Key('paywall-not-now')), findsNothing, reason: 'niet bij het opstarten');
    await t.tap(find.byKey(const Key('go-2')));
    await t.pumpAndSettle();
    expect(find.text('tab 2'), findsOneWidget);
    expect(find.byKey(const Key('paywall-not-now')), findsOneWidget);
    expect(find.text(S.paywallWikiTitle), findsOneWidget);
    expect(find.byKey(const Key('paywall-call-112')), findsOneWidget);
    expect(find.byTooltip(S.wikiCall112), findsOneWidget);
  });

  testWidgets('"Niet nu" sluit de paywall en laat het tabblad staan; opnieuw erheen gaan toont hem weer', (t) async {
    await pump(t, pro: false);
    await t.tap(find.byKey(const Key('go-2')));
    await t.pumpAndSettle();
    await t.tap(find.text(S.paywallNotNow));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('paywall-not-now')), findsNothing);
    expect(find.text('tab 2'), findsOneWidget);
    // Op hetzelfde tabblad blijven (opnieuw tikken) toont niets nieuws.
    await t.tap(find.byKey(const Key('go-2')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('paywall-not-now')), findsNothing);
    // Weggaan en terugkomen is weer een bewuste actie.
    await t.tap(find.byKey(const Key('go-0')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('paywall-not-now')), findsNothing);
    await t.tap(find.byKey(const Key('go-2')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('paywall-not-now')), findsOneWidget);
  });

  testWidgets('met Pro: geen paywall', (t) async {
    await pump(t, pro: true);
    await t.tap(find.byKey(const Key('go-2')));
    await t.pumpAndSettle();
    expect(find.text('tab 2'), findsOneWidget);
    expect(find.byKey(const Key('paywall-not-now')), findsNothing);
  });

  testWidgets('andere tabbladen openen nooit een paywall', (t) async {
    await pump(t, pro: false);
    for (final k in [1, 3, 4, 0]) {
      await t.tap(find.byKey(Key('go-$k')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('paywall-not-now')), findsNothing, reason: 'tab $k');
    }
  });

  testWidgets('starten op dat tabblad (bijvoorbeeld na herstellen) toont geen paywall: alleen een bewuste wissel', (t) async {
    await pump(t, pro: false, start: 2);
    expect(find.byKey(const Key('paywall-not-now')), findsNothing);
  });
}
