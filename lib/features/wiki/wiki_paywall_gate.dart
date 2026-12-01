import 'dart:ui' show ImageFilter, TileMode;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/strings.dart';
import '../pro/pro_providers.dart';
import '../pro/pro_ui.dart';
import '../pro/paywall_sheet.dart' show PaywallPanel;

/// Zonder Pro is het tabblad "Wat nu?" vervaagd en niet aanraakbaar, met onderaan een vast paneel dat je niet kunt wegklikken
/// (zie [PaywallPanel]). De app is gratis voor het bijhouden van het noodpakket; stappenplannen en noodhacks zijn Pro.
/// Het paneel zit in de pagina zelf, geen modale laag: de navigatiebalk blijft werken en je kunt altijd naar een ander tabblad.
/// Met Pro (of direct na de aankoop) verdwijnt alles en zie je de pagina.
class WikiPaywallGate extends ConsumerWidget {
  const WikiPaywallGate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(proUnlockedProvider, (prev, now) {
      if (now && prev == false) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content: Text(S.wikiGateThanks)));
      }
    });
    if (ref.watch(proUnlockedProvider)) return child;
    final scrim = Theme.of(context).colorScheme.surface.withValues(alpha: 0.4);
    return LayoutBuilder(
      builder: (context, c) => Stack(
        key: const Key('wiki-paywall-gate'),
        fit: StackFit.expand,
        children: [
          // De pagina eronder is alleen een achtergrond: vervaagd, niet aan te raken en niet voor de schermlezer.
          ExcludeSemantics(
            child: IgnorePointer(
              child: ImageFiltered(
                key: const Key('wiki-gate-blur'),
                imageFilter: ImageFilter.blur(sigmaX: 7, sigmaY: 7, tileMode: TileMode.decal),
                child: child,
              ),
            ),
          ),
          // Vangt tikken op zonder iets te sluiten.
          ModalBarrier(dismissible: false, color: scrim),
          Align(
            alignment: Alignment.bottomCenter,
            child: PaywallPanel(request: const PaywallRequest.wiki(), maxHeight: c.maxHeight * 0.78),
          ),
        ],
      ),
    );
  }
}
