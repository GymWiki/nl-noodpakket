import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/dialer.dart';
import '../../core/l10n/strings.dart';
import '../../core/ui.dart';
import '../pro/pro_models.dart';
import '../pro/pro_providers.dart';
import '../pro/pro_ui.dart';
import 'wiki_models.dart';

/// Opent een stappenplan van "Wat nu?", of de (niet blokkerende) paywall als het Pro vereist.
/// Na een aankoop opent de directe actie ("Open dit stappenplan") het aangetikte plan.
Future<void> openWikiPlan(BuildContext context, WidgetRef ref, String id) async {
  if (wikiPlanLocked(id, pro: ref.read(proUnlockedProvider))) {
    final r = await showPaywall(context, request: PaywallRequest.wiki(emergencyId: id));
    if (r == PaywallResult.action && context.mounted && ref.read(proUnlockedProvider)) context.push('/wiki/$id');
  } else {
    context.push('/wiki/$id');
  }
}

/// Rustige kaart bovenaan "Wat nu?" voor wie Pro niet heeft. Opent de paywall alleen na een tik.
class WikiProCard extends ConsumerWidget {
  const WikiProCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    return SoftCard(
      key: const Key('wiki-pro-card'),
      color: c.primaryContainer.withValues(alpha: 0.5),
      borderColor: Colors.transparent,
      // Je bent al op het tabblad: na een aankoop is er niets om naartoe te gaan.
      onTap: () => showPaywall(context, request: const PaywallRequest.wiki()),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const ProBadge(),
          const SizedBox(width: 10),
          Expanded(child: Semantics(header: true, child: Text(S.wikiProCardTitle, style: t.textTheme.titleMedium))),
        ]),
        const SizedBox(height: 6),
        Text(S.wikiProCardSub, style: t.textTheme.bodyMedium),
        const SizedBox(height: 10),
        Text(S.wikiProCardAction, style: t.textTheme.labelLarge?.copyWith(color: c.primary)),
      ]),
    );
  }
}

/// Wat je ziet als je een stappenplan van "Wat nu?" opent zonder Pro (bijvoorbeeld via een directe link):
/// titel, een rustige uitnodiging en altijd de knop Bel 112. Geen stappen.
class WikiLockedView extends StatelessWidget {
  const WikiLockedView({super.key, required this.emergency});
  final WikiEmergency emergency;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(emergency.titel, overflow: TextOverflow.ellipsis),
        actions: [IconButton(tooltip: S.wikiCall112, icon: const Icon(Icons.call_rounded), onPressed: () => openDialer(context, '112'))],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          const Align(alignment: Alignment.centerLeft, child: ProBadge()),
          const SizedBox(height: 12),
          Text(emergency.titel, style: t.textTheme.headlineMedium),
          const SizedBox(height: 12),
          Text(S.wikiLockedHint, style: t.textTheme.bodyLarge),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            onPressed: () => openDialer(context, '112'),
            icon: const Icon(Icons.call_rounded),
            label: const Text(S.wikiCall112),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            key: const Key('wiki-locked-pro'),
            onPressed: () => showPaywall(context, request: PaywallRequest.wiki(emergencyId: emergency.id)),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            child: const Text(S.wikiLockedAction),
          ),
        ],
      ),
    );
  }
}
