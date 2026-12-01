import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/calm.dart';
import '../../core/dialer.dart';
import '../../core/l10n/strings.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../core/theme/category_palette.dart';
import '../../core/ui.dart';
import '../noodhacks/hacks_providers.dart';
import '../wiki/wiki_providers.dart';
import 'paywall_config.dart';
import 'pro_providers.dart';

/// Hoe de sheet gesloten is. [action] = de gebruiker koos de directe actie na de aankoop.
enum PaywallResult { dismissed, action }

/// Opent de rustige paywall als bottom sheet. Alleen aanroepen na een bewuste actie van de gebruiker.
/// Zacht schuiven; zonder animatie als de gebruiker "beweging verminderen" aan heeft.
Future<PaywallResult> showPaywall(
  BuildContext context, {
  PaywallRequest request = const PaywallRequest.general(),
}) async {
  final reduce = MediaQuery.of(context).disableAnimations;
  final r = await showModalBottomSheet<PaywallResult>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    sheetAnimationStyle: reduce
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            duration: Duration(milliseconds: 260),
            reverseDuration: Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
          ),
    builder: (_) => PaywallSheet(request: request),
  );
  return r ?? PaywallResult.dismissed;
}

PaywallData _paywallData(WidgetRef ref, PaywallRequest r) {
  final hacks = ref.watch(hacksProvider).value;
  final base = hackPaywallData(hacks, r.hackId);
  switch (r.context) {
    case PaywallContext.reminders:
      final items = ref.watch(allItemsProvider).value;
      final lead = ref.watch(settingsProvider.select((s) => s.value?.leadDays)) ?? 30;
      return reminderPaywallData(items, r.itemId, DateTime.now(), lead, trialHackCount: base.trialHackCount);
    case PaywallContext.vault:
      return PaywallData(trialHackCount: base.trialHackCount, vaultCount: r.vaultCount ?? 0);
    case PaywallContext.wiki:
      return wikiPaywallData(ref.watch(wikiProvider).value, r.emergencyId, base: base);
    case PaywallContext.hacks:
    case PaywallContext.general:
      return base;
  }
}

/// Tekst bij een uitkomst van de winkel. Annuleren is stil: geen melding.
String? proMessageText(ProMessage m) => switch (m) {
      ProMessage.thanks => S.proMsgThanks,
      ProMessage.restored => S.proMsgRestored,
      ProMessage.nothingToRestore => S.proMsgNothing,
      ProMessage.cancelled => null,
      ProMessage.pending => S.proMsgPending,
      ProMessage.unavailable => S.proMsgUnavailable,
      ProMessage.error => S.proMsgError,
      ProMessage.none => null,
    };

class PaywallSheet extends ConsumerStatefulWidget {
  const PaywallSheet({super.key, this.request = const PaywallRequest.general()});
  final PaywallRequest request;

  @override
  ConsumerState<PaywallSheet> createState() => _PaywallSheetState();
}

class _PaywallSheetState extends ConsumerState<PaywallSheet> {
  /// Na een geslaagde aankoop of herstelactie tonen we de bevestiging in hetzelfde blad.
  bool _done = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted && !ref.read(proUnlockedProvider)) ref.read(proControllerProvider.notifier).loadPrice();
    });
  }

  void _close([PaywallResult r = PaywallResult.dismissed]) => Navigator.of(context).pop(r);

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(proControllerProvider);
    final pro = ref.watch(proUnlockedProvider);
    final cfg = ref.watch(paywallConfigProvider);
    final content = buildPaywallContent(widget.request.context, _paywallData(ref, widget.request), cfg);

    ref.listen(proUnlockedProvider, (prev, now) {
      if (now && prev == false && mounted) setState(() => _done = true);
    });

    final done = _done || pro;
    final title = done
        ? (st.message == ProMessage.restored ? S.proDoneRestoredTitle : S.proDoneTitle)
        : content.title;
    return SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.screen),
          // Wie in nood op "Wat nu?" binnenkomt, kan direct 112 bellen, ook voordat de paywall is gesloten.
          child: _TitleBar(title: title, onClose: _close, showCall112: !done && widget.request.context == PaywallContext.wiki),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(Space.screen, Space.tight, Space.screen, Space.section),
            child: done
                ? _Done(request: widget.request, onClose: _close)
                : _Offer(content: content, state: st, onClose: _close),
          ),
        ),
      ]),
    );
  }
}

/// Titelbalk met een duidelijke sluitknop rechtsboven (minstens 48 dp). Blijft staan terwijl de inhoud scrolt.
class _TitleBar extends StatelessWidget {
  const _TitleBar({required this.title, required this.onClose, this.showCall112 = false});
  final String title;
  final VoidCallback onClose;
  final bool showCall112;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Semantics(header: true, child: Text(title, style: t.textTheme.headlineSmall)),
        ),
      ),
      if (showCall112)
        IconButton(
          key: const Key('paywall-call-112'),
          tooltip: S.wikiCall112,
          icon: const Icon(Icons.call_rounded),
          style: IconButton.styleFrom(minimumSize: const Size(48, 48), tapTargetSize: MaterialTapTargetSize.padded),
          onPressed: () => openDialer(context, '112'),
        ),
      IconButton(
        key: const Key('paywall-close'),
        tooltip: S.paywallClose,
        icon: const Icon(Icons.close_rounded),
        style: IconButton.styleFrom(minimumSize: const Size(48, 48), tapTargetSize: MaterialTapTargetSize.padded),
        onPressed: onClose,
      ),
    ]);
  }
}

(IconData, CategoryTint?) _rowStyle(PaywallRowData r) => switch (r.kind) {
      PaywallRowKind.generalHacks || PaywallRowKind.hackCount => (Icons.tips_and_updates_outlined, menuTint(MenuItemKind.hacks)),
      PaywallRowKind.hackSearch => (Icons.search_rounded, menuTint(MenuItemKind.hacksHave)),
      PaywallRowKind.hackCategory => (
          hackCategoryIconById(r.categoryId ?? ''),
          r.categoryId == null ? CategoryTint.grey : hackTint(r.categoryId!),
        ),
      PaywallRowKind.hackSafetyFree => (Icons.verified_user_outlined, CategoryTint.teal),
      PaywallRowKind.generalReminders || PaywallRowKind.reminderExample => (Icons.notifications_none_rounded, menuTint(MenuItemKind.expiring)),
      PaywallRowKind.reminderChoice => (Icons.tune_rounded, CategoryTint.blue),
      PaywallRowKind.reminderOnDevice => (Icons.phone_android_rounded, CategoryTint.grey),
      PaywallRowKind.generalVault || PaywallRowKind.vaultUsage => (Icons.folder_open_outlined, menuTint(MenuItemKind.vault)),
      PaywallRowKind.vaultKeep => (Icons.lock_outline_rounded, CategoryTint.teal),
      PaywallRowKind.vaultUnlimited => (Icons.all_inclusive_rounded, CategoryTint.blue),
      PaywallRowKind.wikiPlans => (Icons.format_list_numbered_rounded, menuTint(MenuItemKind.hacks)),
      PaywallRowKind.wikiStepMode => (Icons.touch_app_outlined, CategoryTint.teal),
      PaywallRowKind.wikiOffline => (Icons.cloud_off_outlined, CategoryTint.grey),
    };

class _FeatureRow extends StatelessWidget {
  const _FeatureRow(this.data);
  final PaywallRowData data;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final (icon, tint) = _rowStyle(data);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.only(bottom: Space.group),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconBadge(icon, size: 40, tint: tint),
          const SizedBox(width: Space.group),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(data.text, style: t.textTheme.bodyLarge),
                for (final d in data.details)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('• $d', style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                  ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Lange knoppen van gelijke grootte: de koopknop en "Niet nu" zijn even groot en even zichtbaar.
ButtonStyle _bigFilled(BuildContext c) =>
    FilledButton.styleFrom(minimumSize: const Size.fromHeight(56), textStyle: Theme.of(c).textTheme.titleMedium);
ButtonStyle _bigText(BuildContext c) =>
    TextButton.styleFrom(minimumSize: const Size.fromHeight(56), textStyle: Theme.of(c).textTheme.titleMedium);

class _Offer extends ConsumerWidget {
  const _Offer({required this.content, required this.state, this.onClose, this.showPreview = true});
  final PaywallContent content;
  final ProState state;

  /// Null bij het vaste paneel dat je niet kunt sluiten ([PaywallPanel]): dan is er geen "Niet nu".
  final void Function([PaywallResult])? onClose;

  /// De voorbeeldkaart van de stap-voor-stap weergave (alleen Wat nu?); het vaste paneel laat hem weg: daar is de pagina erachter het voorbeeld.
  final bool showPreview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = parts(context, ref);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [...p.top, ...p.buy, ...p.extras]);
  }

  /// De inhoud in drie delen: uitleg en voordelen, koopblok (knop, prijs, herstellen) en de rest. Het vaste paneel zet het
  /// koopblok vast onderaan, zodat de koopknop altijd in beeld is.
  ({List<Widget> top, List<Widget> buy, List<Widget> extras}) parts(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final ctl = ref.read(proControllerProvider.notifier);
    final store = ref.watch(storeNameProvider);
    final apple = ref.watch(storeIsAppleProvider);

    final ready = state.priceStatus == PriceStatus.ready && state.price != null;
    final pending = state.message == ProMessage.pending;
    final canBuy = ready && !state.busy && !pending;
    final label = ready
        ? S.paywallUnlock(state.price!)
        : state.priceStatus == PriceStatus.loading
            ? S.paywallPriceLoading
            : S.paywallUnlockNoPrice;

    // Eén rustige melding: de uitkomst van de winkel, of dat de winkel niet bereikbaar is.
    final noticeText = proMessageText(state.message) ??
        (state.priceStatus == PriceStatus.unavailable ? S.proMsgUnavailable : null);
    final canRetry = state.message == ProMessage.error ||
        state.message == ProMessage.unavailable ||
        (state.message == ProMessage.none && state.priceStatus == PriceStatus.unavailable);

    final top = <Widget>[
      Text(content.subtitle, style: t.textTheme.bodyLarge),
      const SizedBox(height: Space.section),
      if (showPreview && content.previewTitle != null && (content.previewSteps ?? 0) > 0) ...[
        _WikiPreview(title: content.previewTitle!, steps: content.previewSteps!),
        const SizedBox(height: Space.section),
      ],
      for (final r in content.rows) _FeatureRow(r),
      if (noticeText != null) ...[
        Semantics(
          liveRegion: true,
          child: Text(noticeText, style: t.textTheme.bodyLarge),
        ),
        if (canRetry)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('paywall-retry'),
              style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: state.busy
                  ? null
                  : () => state.message == ProMessage.error ? ctl.buy() : ctl.loadPrice(),
              child: const Text(S.paywallRetry),
            ),
          ),
        const SizedBox(height: Space.group),
      ],
      if (state.busy && !pending)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.group),
          child: Text(S.paywallWaiting, style: t.textTheme.bodyMedium?.copyWith(color: c.onSurfaceVariant)),
        ),
    ];
    final buy = <Widget>[
      FilledButton(
        key: const Key('paywall-buy'),
        style: _bigFilled(context),
        onPressed: canBuy ? ctl.buy : null,
        child: Text(label, textAlign: TextAlign.center),
      ),
      const SizedBox(height: 8),
      Center(child: Text(S.paywallOneOff, style: t.textTheme.bodyMedium, textAlign: TextAlign.center)),
      const SizedBox(height: Space.group),
      if (onClose != null)
        TextButton(
          key: const Key('paywall-not-now'),
          style: _bigText(context),
          onPressed: () => onClose!(),
          child: const Text(S.paywallNotNow),
        ),
      TextButton(
        key: const Key('paywall-restore'),
        style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        onPressed: state.busy ? null : () => ctl.restore(),
        child: const Text(S.paywallRestore),
      ),
      const SizedBox(height: Space.tight),
      Text(S.paywallStoreNote(store), style: t.textTheme.bodyMedium?.copyWith(color: c.onSurfaceVariant)),
      if (content.familySharing && apple) ...[
        const SizedBox(height: Space.tight),
        Text(S.paywallFamilySharing, style: t.textTheme.bodyMedium?.copyWith(color: c.onSurfaceVariant)),
      ],
    ];
    final extras = <Widget>[
      if (content.showFreeBlock) ...[
        const SizedBox(height: Space.section),
        Semantics(header: true, child: Text(S.paywallFreeTitle, style: t.textTheme.titleMedium)),
        const SizedBox(height: Space.tight),
        for (final f in content.freeItems)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.only(top: 2), child: Icon(Icons.check_rounded, size: 20, color: c.secondary)),
              const SizedBox(width: 12),
              Expanded(child: Text(f, style: t.textTheme.bodyLarge)),
            ]),
          ),
      ],
      if (content.showSupportLine) ...[
        const SizedBox(height: Space.tight),
        Text(S.paywallSupport, style: t.textTheme.bodyMedium?.copyWith(color: c.onSurfaceVariant)),
      ],
    ];
    return (top: top, buy: buy, extras: extras);
  }
}

/// Rustige bevestiging na aankoop of herstel. Eén directe actie; nooit een vraag om een review.
class _Done extends StatelessWidget {
  const _Done({required this.request, required this.onClose});
  final PaywallRequest request;
  final void Function([PaywallResult]) onClose;

  String get _actionLabel => switch (request.context) {
        PaywallContext.hacks => request.hackId != null ? S.proDoneActionHack : S.proDoneActionHacks,
        PaywallContext.reminders => request.itemId != null ? S.proDoneActionReminders : S.proDoneActionBack,
        PaywallContext.vault => S.proDoneActionVault,
        PaywallContext.general => S.proDoneActionHacks,
        PaywallContext.wiki => request.emergencyId != null ? S.proDoneActionWiki : S.proDoneActionWikiTab,
      };

  @override
  Widget build(BuildContext context) {
    const can = [S.paywallGeneralHacks, S.paywallGeneralReminders, S.paywallGeneralVault];
    final t = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(S.proDoneSub, style: t.textTheme.bodyLarge),
      const SizedBox(height: Space.group),
      for (final s in can)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(Icons.check_rounded, size: 20, color: t.colorScheme.primary)),
            const SizedBox(width: 12),
            Expanded(child: Text(s, style: t.textTheme.bodyLarge)),
          ]),
        ),
      const SizedBox(height: Space.group),
      FilledButton(
        key: const Key('paywall-done-action'),
        style: _bigFilled(context),
        onPressed: () => onClose(PaywallResult.action),
        child: Text(_actionLabel, textAlign: TextAlign.center),
      ),
      TextButton(
        key: const Key('paywall-done-close'),
        style: _bigText(context),
        onPressed: () => onClose(),
        child: const Text(S.proDoneClose),
      ),
    ]);
  }
}

/// Voorbeeldkaart van de stap-voor-stap weergave: laat zien wat Pro geeft zonder de inhoud van het plan te tonen.
/// Alleen titel en aantal stappen komen uit de data. Puur beeld: niet aantikbaar en niet voorgelezen.
class _WikiPreview extends StatelessWidget {
  const _WikiPreview({required this.title, required this.steps});
  final String title;
  final int steps;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    return ExcludeSemantics(
      child: Container(
        key: const Key('paywall-wiki-preview'),
        padding: const EdgeInsets.all(Space.tight + 4),
        decoration: BoxDecoration(
          color: c.primaryContainer.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(Radii.card),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            IconBadge(Icons.format_list_numbered_rounded, size: 36, tint: menuTint(MenuItemKind.hacks)),
            const SizedBox(width: 12),
            Expanded(child: Text(title, style: t.textTheme.titleMedium)),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Icon(Icons.check_box_outline_blank_rounded, size: 20, color: c.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(
              child: Text('${S.wikiStepOf(1, steps)} · ${S.wikiNow}', style: t.textTheme.titleSmall?.copyWith(color: c.primary)),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// Vaste paywall onderaan een scherm: geen kruisje, geen "Niet nu", niet te slepen en geen modale laag. Het scherm erboven blijft
/// zichtbaar (vervaagd door de aanroeper) en de navigatiebalk blijft werken, dus je kunt altijd naar een ander tabblad.
/// Wel altijd: de prijs uit de winkel, "Eenmalig, geen abonnement", "Aankoop herstellen" en voor Wat nu? een belknop voor 112.
class PaywallPanel extends ConsumerStatefulWidget {
  const PaywallPanel({super.key, required this.request, this.maxHeight});
  final PaywallRequest request;
  final double? maxHeight;

  @override
  ConsumerState<PaywallPanel> createState() => _PaywallPanelState();
}

class _PaywallPanelState extends ConsumerState<PaywallPanel> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted && !ref.read(proUnlockedProvider)) ref.read(proControllerProvider.notifier).loadPrice();
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final st = ref.watch(proControllerProvider);
    final cfg = ref.watch(paywallConfigProvider);
    final content = buildPaywallContent(widget.request.context, _paywallData(ref, widget.request), cfg);
    final parts = _Offer(content: content, state: st, showPreview: false).parts(context, ref);
    return Semantics(
      container: true,
      child: DecoratedBox(
        key: const Key('paywall-panel'),
        decoration: BoxDecoration(
          color: t.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 28, offset: const Offset(0, -6))],
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: widget.maxHeight ?? double.infinity),
            child: SafeArea(
              top: false,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(Space.screen, Space.group, Space.screen, 0),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Semantics(header: true, child: Text(content.title, style: t.textTheme.headlineSmall)),
                      ),
                    ),
                    // Geen kruisje, wel altijd een directe route naar 112.
                    if (widget.request.context == PaywallContext.wiki)
                      IconButton(
                        key: const Key('paywall-call-112'),
                        tooltip: S.wikiCall112,
                        icon: const Icon(Icons.call_rounded),
                        style: IconButton.styleFrom(minimumSize: const Size(48, 48), tapTargetSize: MaterialTapTargetSize.padded),
                        onPressed: () => openDialer(context, '112'),
                      ),
                  ]),
                ),
                // Uitleg en voordelen scrollen; het koopblok (knop, prijs, herstellen) staat vast, dus de koopknop is altijd in beeld.
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(Space.screen, Space.tight, Space.screen, Space.tight),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [...parts.top, ...parts.extras]),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(Space.screen, Space.tight, Space.screen, Space.group),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: parts.buy),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
