import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../app/providers.dart';
import '../../../app/ui/widgets.dart';
import '../../../core/utils/calendar_month.dart';
import '../../../core/utils/date_display.dart';
import '../../../core/utils/local_date.dart';
import '../../../l10n/app_localizations.dart';
import '../../categories/domain/category_style.dart';
import '../domain/monthly_achievements.dart';

/// Full-screen preview of the shareable 9:16 Instagram Story card for a
/// month's achievements, with Download (PNG) and Share actions.
class MonthlyRecapScreen extends ConsumerStatefulWidget {
  const MonthlyRecapScreen({super.key, this.initialAnchor});

  final LocalDate? initialAnchor;

  static Future<void> open(BuildContext context, {LocalDate? initialAnchor}) =>
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => MonthlyRecapScreen(initialAnchor: initialAnchor),
        ),
      );

  @override
  ConsumerState<MonthlyRecapScreen> createState() => _MonthlyRecapScreenState();
}

class _MonthlyRecapScreenState extends ConsumerState<MonthlyRecapScreen> {
  final _cardKey = GlobalKey();
  LocalDate? _anchor;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _anchor = widget.initialAnchor;
  }

  Future<Uint8List?> _capturePng() async {
    final boundary =
        _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;
    // 360x640 logical * 3.0 pixelRatio = crisp 1080x1920 Instagram Story PNG.
    final image = await boundary.toImage(pixelRatio: 3.0);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  }

  Future<void> _download(CalendarMonth month) async {
    if (_busy) return;
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final bytes = await _capturePng();
      if (bytes == null) return;
      final saved = await FilePicker.saveFile(
        fileName: 'trackie-${monthlyRecapFileSlug(month)}.png',
        bytes: bytes,
        mimeType: 'image/png',
        dialogTitle: l.recapDownload,
      );
      if (saved != null && mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Text(l.recapSaved),
            duration: const Duration(seconds: 2),
            persist: false,
          ));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share(CalendarMonth month) async {
    if (_busy) return;
    final l = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      final bytes = await _capturePng();
      if (bytes == null) return;
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/trackie-${monthlyRecapFileSlug(month)}.png');
      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path, mimeType: 'image/png')],
        text: l.recapShareCaption,
      ));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final location = ref.watch(locationProvider);
    final ethiopian =
        ref.watch(userProvider).value?.calendarType == 'ethiopian';
    final today = LocalDate.fromDateTime(tz.TZDateTime.now(location));
    final anchor = _anchor ?? today;
    final month = CalendarMonth.containing(anchor, ethiopian: ethiopian);
    final currentMonth = CalendarMonth.containing(today, ethiopian: ethiopian);
    final isCurrentOrFuture = !month.first.isBefore(currentMonth.first);
    final summary = ref.watch(monthlyAchievementProvider(month));

    return Scaffold(
      appBar: AppBar(title: Text(l.recapTitle)),
      body: SafeArea(
        child: Column(
          children: [
            // Month switcher.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  IconButton(
                    tooltip: l.previous,
                    onPressed: () =>
                        setState(() => _anchor = month.previous.first),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Expanded(
                    child: Text(
                      formatMonthTitle(context, month),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: l.next,
                    onPressed: isCurrentOrFuture
                        ? null
                        : () => setState(() => _anchor = month.next.first),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
            ),

            // Story preview (scaled cleanly to fit the viewport).
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                  child: switch (summary) {
                    AsyncData(:final value) => FittedBox(
                        fit: BoxFit.contain,
                        child: RepaintBoundary(
                          key: _cardKey,
                          child: _StoryCard(achievement: value),
                        ),
                      ),
                    AsyncError(:final error) => Text('$error'),
                    _ => const CircularProgressIndicator(),
                  },
                ),
              ),
            ),

            // Download & Share actions.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy || summary.value == null
                          ? null
                          : () => _download(month),
                      icon: const Icon(Icons.download_rounded),
                      label: Text(l.recapDownload),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _busy || summary.value == null
                          ? null
                          : () => _share(month),
                      icon: _busy
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.ios_share_rounded),
                      label: Text(l.recapShare),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 360×640 logical card (9:16) captured at 3x for a sharp 1080×1920 PNG.
/// Uses Trackie's real brand palette (warm paper #F6F4F0, white cards,
/// tangerine #EA6A3A, green #2E9E6C, blue #4C7DF0) and the real app logo.
class _StoryCard extends StatelessWidget {
  const _StoryCard({required this.achievement});

  final MonthlyAchievement achievement;

  static const _paper = Color(0xFFF6F4F0);
  static const _card = Color(0xFFFFFFFF);
  static const _border = Color(0xFFE6E2DB);
  static const _ink = Color(0xFF1B1B1D);
  static const _muted = Color(0xFF6E6C68);
  static const _chipBg = Color(0xFFEFECE7);
  static const _track = Color(0xFFE8E5DF);
  static const _tangerine = Color(0xFFEA6A3A);
  static const _tangerineSoft = Color(0xFFFFE6DA);
  static const _tangerineInk = Color(0xFF5A1F08);
  static const _green = Color(0xFF2E9E6C);
  static const _blue = Color(0xFF4C7DF0);

  String _badgeLabel(AppLocalizations l, MonthlyBadge b) => switch (b) {
        MonthlyBadge.highCompletion => l.recapBadgeStrong,
        MonthlyBadge.streakBuilder => l.recapBadgeStreak,
        MonthlyBadge.goalCrusher => l.recapBadgeGoals,
        MonthlyBadge.deepFocus => l.recapBadgeFocus,
        MonthlyBadge.consistent => l.recapBadgeConsistent,
      };

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final a = achievement;
    final rate = a.completionRate;
    final monthTitle = formatMonthTitle(context, a.month);
    final focusText = formatDuration(l, Duration(minutes: a.totalMinutes));
    final topColor = a.topCategoryColor == null
        ? _tangerine
        : CategoryStyle.color(a.topCategoryColor!);

    return Container(
      width: 360,
      height: 640,
      color: _paper,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Clean tangerine brand rule along the top edge.
          Container(height: 8, color: _tangerine),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(26, 26, 26, 26),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Real Trackie logo + period label.
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.asset(
                          'assets/branding/trackie-icon-1024.png',
                          width: 34,
                          height: 34,
                          filterQuality: FilterQuality.high,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Text(
                        'Trackie',
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          color: _ink,
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: _chipBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          l.recapMonthlyLabel,
                          style: const TextStyle(
                            fontFamily: 'Manrope',
                            color: _muted,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Text(
                    monthTitle,
                    style: const TextStyle(
                      fontFamily: 'Manrope',
                      color: _ink,
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.8,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Hero completion card.
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 20),
                    decoration: BoxDecoration(
                      color: _card,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _border),
                    ),
                    child: Column(
                      children: [
                        ProgressRing(
                          value: rate ?? 0,
                          size: 120,
                          stroke: 11,
                          color: _tangerine,
                          trackColor: _track,
                          child: Text(
                            rate == null ? '–' : '${(rate * 100).round()}%',
                            style: const TextStyle(
                              fontFamily: 'Manrope',
                              color: _ink,
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.8,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          l.recapTasksDone(a.done),
                          style: const TextStyle(
                            fontFamily: 'Manrope',
                            color: _ink,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          l.recapActiveDays(a.activeDays),
                          style: const TextStyle(
                            fontFamily: 'Manrope',
                            color: _muted,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 2x2 stat grid using Trackie's real palette.
                  Row(
                    children: [
                      Expanded(
                        child: _StoryStat(
                          icon: Icons.local_fire_department_rounded,
                          color: _tangerine,
                          value: l.insightsDays(a.bestStreak),
                          label: l.insightsBestLabel,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _StoryStat(
                          icon: Icons.timer_rounded,
                          color: _blue,
                          value: focusText,
                          label: l.recapFocusTime,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _StoryStat(
                          icon: Icons.flag_rounded,
                          color: _green,
                          value: a.goalsTotal == 0
                              ? '–'
                              : '${a.goalsDone}/${a.goalsTotal}',
                          label: l.recapMonthlyGoals,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _StoryStat(
                          icon: Icons.label_rounded,
                          color: topColor,
                          value: a.topCategoryName ?? '–',
                          label: l.recapTopCategory,
                        ),
                      ),
                    ],
                  ),

                  if (a.badges.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final b in a.badges.take(3))
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: _tangerineSoft,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              _badgeLabel(l, b),
                              style: const TextStyle(
                                fontFamily: 'Manrope',
                                color: _tangerineInk,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],

                  const Spacer(),
                  const Divider(color: _border, height: 1),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text(
                        l.recapFooterTitle,
                        style: const TextStyle(
                          fontFamily: 'Manrope',
                          color: _ink,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        l.recapFooterSubtitle,
                        style: const TextStyle(
                          fontFamily: 'Manrope',
                          color: _muted,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StoryStat extends StatelessWidget {
  const _StoryStat({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final Color color;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _StoryCard._card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _StoryCard._border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, color: color, size: 17),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Manrope',
              color: _StoryCard._ink,
              fontSize: 16,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Manrope',
              color: _StoryCard._muted,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
