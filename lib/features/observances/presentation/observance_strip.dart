import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../app/providers.dart';
import '../../../app/ui/widgets.dart';
import '../../../core/utils/date_display.dart';
import '../../../core/utils/local_date.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/observances.dart';
import '../domain/prayer_times.dart';

/// Display name of an observance, with its day number and "approx." mark.
String observanceName(AppLocalizations l, Observance o) {
  final base = switch (o.id) {
    'enkutatash' => l.obsEnkutatash,
    'meskel' => l.obsMeskel,
    'genna' => l.obsGenna,
    'timket' => l.obsTimket,
    'adwa' => l.obsAdwa,
    'labour' => l.obsLabour,
    'patriots' => l.obsPatriots,
    'derg' => l.obsDerg,
    'siklet' => l.obsSiklet,
    'fasika' => l.obsFasika,
    'eidFitr' => l.obsEidFitr,
    'eidAdha' => l.obsEidAdha,
    'mawlid' => l.obsMawlid,
    'hosanna' => l.obsHosanna,
    'debreZeit' => l.obsDebreZeit,
    'erget' => l.obsErget,
    'peraklitos' => l.obsPeraklitos,
    'buhe' => l.obsBuhe,
    'filsetaFeast' => l.obsFilsetaFeast,
    'nenewe' => l.obsNenewe,
    'abiyTsom' => l.obsAbiyTsom,
    'hawaryat' => l.obsHawaryat,
    'filseta' => l.obsFilseta,
    'nebiyat' => l.obsNebiyat,
    'gahad' => l.obsGahad,
    'wedFri' => l.obsWedFri,
    'ramadan' => l.obsRamadan,
    'hijriNewYear' => l.obsHijriNewYear,
    'ashura' => l.obsAshura,
    'arafah' => l.obsArafah,
    _ => o.id,
  };
  final numbered = o.dayNumber == null || o.id == 'wedFri'
      ? base
      : l.obsDayNumber(base, o.dayNumber!);
  return o.approximate ? l.obsApproximate(numbered) : numbered;
}

String prayerName(AppLocalizations l, Prayer p) => switch (p) {
      Prayer.fajr => l.prayerFajr,
      Prayer.sunrise => l.prayerSunrise,
      Prayer.dhuhr => l.prayerDhuhr,
      Prayer.asr => l.prayerAsr,
      Prayer.maghrib => l.prayerMaghrib,
      Prayer.isha => l.prayerIsha,
    };

/// Colour and icon of an observance chip.
(Color, IconData) observanceStyle(ColorScheme scheme, Observance o) =>
    switch (o.kind) {
      ObservanceKind.holiday => (scheme.error, Icons.celebration_rounded),
      ObservanceKind.feast => (scheme.tertiary, Icons.auto_awesome_rounded),
      ObservanceKind.fast => (scheme.secondary, Icons.eco_rounded),
    };

/// Holidays, fasts and prayer times on [day], for the layers the user
/// turned on. Takes no space when there is nothing to show.
class ObservanceStrip extends ConsumerWidget {
  const ObservanceStrip({
    super.key,
    required this.day,
    this.padding = const EdgeInsets.fromLTRB(20, 8, 20, 0),
  });

  final LocalDate day;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layers = ref.watch(calendarLayersProvider);
    if (layers.isEmpty) return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final observances = observancesOn(day, layers);
    final showPrayer = layers.contains(CalendarLayer.prayer);
    if (observances.isEmpty && !showPrayer) return const SizedBox.shrink();

    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (observances.isNotEmpty)
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final o in observances)
                Builder(builder: (context) {
                  final (color, icon) = observanceStyle(scheme, o);
                  return Pill(icon: icon, label: observanceName(l, o), color: color);
                }),
            ]),
          if (showPrayer) ...[
            if (observances.isNotEmpty) const SizedBox(height: 6),
            _PrayerRow(day: day),
          ],
        ],
      ),
    );
  }
}

/// Prayer times for [day] as a horizontally scrolling row, with the next
/// prayer highlighted.
class _PrayerRow extends ConsumerWidget {
  const _PrayerRow({required this.day});
  final LocalDate day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final city = ref.watch(prayerCityProvider);
    final location = ref.watch(locationProvider);
    final times = PrayerTimes.calculate(day,
            latitude: city.latitude, longitude: city.longitude)
        .times;
    final now = DateTime.now().toUtc();
    final next = Prayer.values
        .where((p) => p != Prayer.sunrise && times[p]!.isAfter(now))
        .firstOrNull;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        Icon(Icons.mosque_rounded, size: 18, color: scheme.primary),
        const SizedBox(width: 8),
        for (final p in Prayer.values)
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Text.rich(
              TextSpan(children: [
                TextSpan(
                    text: '${prayerName(l, p)} ',
                    style: TextStyle(color: scheme.onSurfaceVariant)),
                TextSpan(
                  text: formatTime(context, tz.TZDateTime.from(times[p]!, location)),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: p == next ? scheme.primary : scheme.onSurface,
                  ),
                ),
              ]),
              style: theme.textTheme.labelMedium,
            ),
          ),
      ]),
    );
  }
}
