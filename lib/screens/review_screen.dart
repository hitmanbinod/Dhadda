import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../format.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/top_bar_tokens.dart';
import '../theme/typography.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/empty_state.dart';
import '../widgets/hide_amounts_action.dart';
import '../widgets/insight_export.dart';
import '../widgets/page.dart' show kPageMaxWidth;
import '../widgets/page_top_bar.dart';
import '../widgets/review_sections.dart';
import '../widgets/safe_to_spend_card.dart' show planPeriod;
import '../widgets/top_bar_action.dart';

/// The width the shared picture is laid out at: the phone frame of the design.
const double kReviewImageWidth = 393;

/// One finished month of one account, on its own page.
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({
    super.key,
    required this.monthStart,
    this.account,
    this.onOpenDay,
  });

  /// Any day of the month under review, in the app calendar.
  final DateTime monthStart;

  /// An account id or 'all'; null follows the selected account.
  final String? account;

  /// Shows [day] of [account] in History. The page closes first.
  final void Function(String account, DateTime day)? onOpenDay;

  /// The month of the review page that is open, so that a reminder does not
  /// put a second one on top.
  static DateTime? showing;

  static Route<void> route({
    required DateTime monthStart,
    String? account,
    void Function(String account, DateTime day)? onOpenDay,
  }) => MaterialPageRoute(
    builder: (_) => ReviewScreen(
      monthStart: monthStart,
      account: account,
      onOpenDay: onOpenDay,
    ),
  );

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  final _scroll = ScrollController();
  bool _sharing = false;

  @override
  void initState() {
    super.initState();
    ReviewScreen.showing = widget.monthStart;
  }

  @override
  void dispose() {
    if (ReviewScreen.showing == widget.monthStart) ReviewScreen.showing = null;
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _share(ExpenseStore store, ReviewData data) async {
    if (_sharing) return;
    _sharing = true;
    final seed = store.accentSeed;
    try {
      final theme = AppTheme.build(
        seed == null ? null : Color(seed),
        Brightness.light,
        look: store.look,
        font: store.font,
      );
      final colors = theme.extension<AppColors>()!;
      final image = await InsightExporter.render(
        context,
        boundaryKey: GlobalKey(),
        width: kReviewImageWidth,
        background: colors.background,
        child: MediaQuery(
          // A picture is taken at once: every bar and figure at its value.
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: TextScaler.noScaling,
          ),
          child: Theme(
            data: theme,
            child: ReviewImage(data: data, hidden: store.hideBalance),
          ),
        ),
      );
      final bytes = await InsightExporter.png(image);
      image.dispose();
      final month = data.month.start;
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              bytes,
              name:
                  'dhadda-review-${month.year}'
                  '${month.month.toString().padLeft(2, '0')}.png',
              mimeType: 'image/png',
            ),
          ],
          subject: 'Dhadda ${data.title}',
          text: data.title,
        ),
      );
    } catch (_) {
      if (mounted) AppSnackBar.show(context, 'Could not create the report.');
    } finally {
      _sharing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    final colors = AppColors.of(context);
    // A reminder can open the app: the calendar and the entries come with the
    // first load.
    if (!store.loaded) return Scaffold(backgroundColor: colors.background);
    final account = widget.account ?? reviewAccount(store);
    final data = ReviewData.of(store, planPeriod(widget.monthStart), account);
    final width = MediaQuery.sizeOf(context).width;
    final hPad = math.max(Spacing.screen, (width - kPageMaxWidth) / 2);
    final onOpenDay = widget.onOpenDay;

    return Scaffold(
      backgroundColor: colors.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageTopBar(
            title: data.title,
            subtitle: '${data.accountName} \u00b7 ${data.range}',
            scrollController: _scroll,
            actions: [
              const HideAmountsAction(),
              if (!data.isEmpty)
                TopBarAction(
                  key: const Key('review-share'),
                  icon: AppIcons.share,
                  tooltip: 'Share',
                  onPressed: () => _share(store, data),
                ),
            ],
          ),
          Expanded(
            child: data.isEmpty
                ? EmptyStateFill(
                    icon: AppIcons.review,
                    title: 'Nothing to review',
                    message: 'No entries in ${data.monthName}.',
                  )
                : SingleChildScrollView(
                    controller: _scroll,
                    padding: EdgeInsets.fromLTRB(
                      hPad,
                      TopBarTokens.titleToFirstSection,
                      hPad,
                      MediaQuery.paddingOf(context).bottom + Spacing.section,
                    ),
                    child: ReviewSections(
                      data: data,
                      hidden: store.hideBalance,
                      onOpenDay: onOpenDay == null
                          ? null
                          : (day) {
                              Navigator.of(context).pop();
                              onOpenDay(account, day);
                            },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// The shared picture: the page's own cards between a name and a date.
class ReviewImage extends StatelessWidget {
  const ReviewImage({super.key, required this.data, required this.hidden});

  final ReviewData data;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final small = AppType.caption.copyWith(color: colors.textSecondary);
    // Its own Material, so text takes this theme's colour, not the app's.
    return Material(
      color: colors.background,
      child: Padding(
        padding: const EdgeInsets.all(Spacing.screen),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.accent,
                    borderRadius: BorderRadius.circular(
            AppShape.of(context).tileAt(Radii.icon, 32),
          ),
                  ),
                  child: Text(
                    'D',
                    style: AppType.title.copyWith(color: colors.onAccent),
                  ),
                ),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Dhadda',
                        style: AppType.title.copyWith(
                          color: colors.textPrimary,
                        ),
                      ),
                      Text(
                        '${data.title} \u00b7 ${data.accountName} \u00b7 '
                        '${data.range}',
                        style: small,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: Spacing.lg),
            ReviewSections(data: data, hidden: hidden),
            const SizedBox(height: Spacing.lg),
            Row(
              children: [
                Expanded(child: Text('Generated by Dhadda', style: small)),
                Text(dayStr(DateTime.now()), style: small),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
