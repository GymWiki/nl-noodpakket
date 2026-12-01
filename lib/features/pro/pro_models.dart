import 'dart:convert';

/// Wat Pro ontgrendelt. [ProCatalog] is de enige plek die bepaalt wat Pro vereist.
enum ProFeature { hacks, emergencyPlans, replacementReminders, vaultUnlimited }

/// Stappenplannen op "Wat nu?" (de wiki met noodgevallen) zijn Pro, behalve deze id's. Eén plek om dat te regelen:
/// voeg een id toe om een plan gratis te maken. "Bel 112" staat op elk scherm en is nooit Pro.
const wikiFreeIds = {'eerste-uur'};

/// Positie van het tabblad "Wat nu?" in de navigatiebalk (Start, Pakket, Wat nu?, Mijn plan, Meer).
const wikiTabIndex = 2;

/// Krijgt iemand zonder Pro de paywall zodra hij naar het tabblad "Wat nu?" gaat? Zet op false om dat uit te zetten;
/// een stappenplan aantikken opent de paywall dan nog steeds.
const showPaywallWhenEnteringWiki = true;

/// Is dit stappenplan van "Wat nu?" vergrendeld? De titel en de lijst blijven voor iedereen zichtbaar.
bool wikiPlanLocked(String id, {required bool pro}) =>
    !ProCatalog.isAllowed(ProFeature.emergencyPlans, pro: pro) && !wikiFreeIds.contains(id);

/// Gratis aantal documenten in de kluis (documenten, niet pagina's).
const vaultFreeLimit = 3;

class ProCatalog {
  ProCatalog._();

  /// Product-id in Google Play Console en App Store Connect (niet-verbruikbaar).
  static const productId = 'pro_unlock';

  static const _required = {ProFeature.hacks, ProFeature.emergencyPlans, ProFeature.replacementReminders, ProFeature.vaultUnlimited};

  static bool requiresPro(ProFeature f) => _required.contains(f);
  static bool isAllowed(ProFeature f, {required bool pro}) => pro || !requiresPro(f);
}

/// Mag er een nieuw document bij? Bestaande documenten worden nooit geblokkeerd.
bool canAddVaultDocument({required int count, required bool pro}) =>
    ProCatalog.isAllowed(ProFeature.vaultUnlimited, pro: pro) || count < vaultFreeLimit;

/// Lokale kopie van het Pro-recht. Bij verlies (terugbetaling) wordt het pas
/// ingetrokken als de store op twee verschillende dagen bereikbaar was en het
/// product niet meer terugkwam; één trage of mislukte controle haalt niets weg.
class Entitlement {
  const Entitlement({this.unlocked = false, this.emptyDays = const []});
  final bool unlocked;
  final List<String> emptyDays;

  static const revokeAfterEmptyDays = 2;

  Entitlement grant() => const Entitlement(unlocked: true);

  /// Verwerkt de uitkomst van "aankoop herstellen" / een stille controle.
  Entitlement applyRestore({required bool reachable, required bool owns, required DateTime now}) {
    if (owns) return grant();
    if (!reachable || !unlocked) return this;
    final day = '${now.year}-${now.month}-${now.day}';
    final days = emptyDays.contains(day) ? emptyDays : [...emptyDays, day];
    if (days.length >= revokeAfterEmptyDays) return const Entitlement();
    return Entitlement(unlocked: true, emptyDays: days);
  }

  static const keyUnlocked = 'pro_unlocked';
  static const keyEmpty = 'pro_empty_days';

  factory Entitlement.fromRaw(Map<String, String> m) {
    var days = <String>[];
    try {
      days = [for (final e in jsonDecode(m[keyEmpty] ?? '[]') as List) e as String];
    } catch (_) {}
    return Entitlement(unlocked: m[keyUnlocked] == 'true', emptyDays: days);
  }

  Map<String, String> toRaw() => {keyUnlocked: '$unlocked', keyEmpty: jsonEncode(emptyDays)};
}
