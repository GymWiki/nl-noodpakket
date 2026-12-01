import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../pro/pro_models.dart';
import '../pro/pro_providers.dart';
import '../pro/pro_ui.dart';

/// Toont de paywall zodra iemand zonder Pro naar het tabblad "Wat nu?" gaat. Dat is een bewuste actie van de gebruiker
/// (een tik op het tabblad of op de knop op het dashboard). Nooit bij het opstarten: het eerste scherm telt niet mee.
/// De paywall is een sheet die je sluit met "Niet nu"; daarna zie je het tabblad zelf, met Bel 112 en de Eerste-uur kaart.
class WikiTabPaywall extends ConsumerStatefulWidget {
  const WikiTabPaywall({super.key, required this.selectedIndex, required this.child, this.wikiIndex = wikiTabIndex});

  /// Het tabblad dat nu is gekozen.
  final int selectedIndex;
  final Widget child;
  final int wikiIndex;

  @override
  ConsumerState<WikiTabPaywall> createState() => _WikiTabPaywallState();
}

class _WikiTabPaywallState extends ConsumerState<WikiTabPaywall> {
  bool _open = false;

  @override
  void didUpdateWidget(WikiTabPaywall old) {
    super.didUpdateWidget(old);
    final entered = old.selectedIndex != widget.selectedIndex && widget.selectedIndex == widget.wikiIndex;
    if (!entered || !showPaywallWhenEnteringWiki || _open) return;
    if (ref.read(proUnlockedProvider)) return;
    _open = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await showPaywall(context, request: const PaywallRequest.wiki());
      _open = false;
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
