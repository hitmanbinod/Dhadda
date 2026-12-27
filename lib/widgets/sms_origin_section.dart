import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../sync/capture_sort.dart';
import '../sync/sms.dart';
import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'form/form.dart';
import 'money_label.dart';
import 'section_header.dart';
import 'settings_row.dart';

final _walletSender = RegExp(
  r'e-?sewa|khalti|ime[\s_-]*pay',
  caseSensitive: false,
);
final _lastFour = RegExp(r'\d{4}$');
final _digits = RegExp(r'\p{Nd}[\p{Nd},.]*', unicode: true);

/// Entry details: where an entry made from a message came from. "From SMS"
/// when the message is still on this phone, else "Imported". Draws nothing for
/// a typed entry, or until the lookup has finished.
class SmsOriginSection extends StatefulWidget {
  const SmsOriginSection({
    super.key,
    required this.records,
    required this.hidden,
    required this.onWhatWasThis,
  });

  /// What the entry was made from.
  final List<CaptureRecord> records;

  /// Amounts are hidden: digits in the message are masked.
  final bool hidden;
  final VoidCallback onWhatWasThis;

  @override
  State<SmsOriginSection> createState() => _SmsOriginSectionState();
}

class _SmsOriginSectionState extends State<SmsOriginSection> {
  ({String sender, String body})? _sms;
  bool _looked = false;
  bool _open = false;
  int _lookup = 0;

  @override
  void initState() {
    super.initState();
    _find();
  }

  @override
  void didUpdateWidget(SmsOriginSection old) {
    super.didUpdateWidget(old);
    if (!listEquals(
      [for (final r in old.records) r.id],
      [for (final r in widget.records) r.id],
    )) {
      _find();
    }
  }

  Future<void> _find() async {
    final run = ++_lookup;
    ({String sender, String body})? found;
    for (final record in widget.records) {
      found = await SmsReader.original(record);
      if (found != null) break;
    }
    if (!mounted || run != _lookup) return;
    setState(() {
      _sms = found;
      _looked = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.records.isEmpty || !_looked) return const SizedBox.shrink();
    final colors = AppColors.of(context);
    final sms = _sms;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: DesignTokens.detailsReceiptTop),
        SectionHeader(sms == null ? 'Imported' : 'From SMS'),
        const SizedBox(height: Spacing.md),
        FormGroupCard(
          children: [
            if (sms != null) _bankRow(colors, sms),
            FormRow(
              key: const Key('sms-origin-what'),
              icon: AppIcons.question,
              onTap: widget.onWhatWasThis,
              child: _linkRow(colors, 'What was this?', AppIcons.chevronRight),
            ),
            if (sms != null) _original(colors, sms.body),
          ],
        ),
      ],
    );
  }

  TextStyle _rowStyle(Color color) => AppType.body.copyWith(
    fontSize: DesignTokens.formDetailLabelSize,
    color: color,
  );

  Widget _bankRow(AppColors colors, ({String sender, String body}) sms) {
    final wallet = _walletSender.hasMatch(sms.sender);
    final ending = _lastFour.stringMatch(ownAccountIn(sms.body));
    final name = senderTitle(sms.sender);
    return FormRow(
      icon: renderPaymentIcon(wallet ? 'wallet' : 'bank'),
      child: Row(
        children: [
          Text(
            wallet ? 'Wallet' : 'Bank',
            style: _rowStyle(colors.textSecondary),
          ),
          const SizedBox(width: DesignTokens.formRowGap),
          Expanded(
            child: Text(
              ending == null ? name : '$name ••$ending',
              textAlign: TextAlign.end,
              style: _rowStyle(
                colors.textPrimary,
              ).copyWith(fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  Widget _linkRow(AppColors colors, String label, IconData trailing) => Row(
    children: [
      Expanded(child: Text(label, style: _rowStyle(colors.textSecondary))),
      const SizedBox(width: DesignTokens.formRowGap),
      Icon(trailing, size: AppIconSize.row, color: colors.textSecondary),
    ],
  );

  /// The row and, under it, the message in full.
  Widget _original(AppColors colors, String body) {
    final text = widget.hidden ? body.replaceAll(_digits, '••••') : body;
    final style = _rowStyle(colors.textPrimary);
    final message = !_open
        ? const SizedBox(width: double.infinity)
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Divider(
                height: 1,
                thickness: 1,
                indent: DesignTokens.formRowDividerIndent,
                color: colors.hairline,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  DesignTokens.formRowDividerIndent,
                  Spacing.sm,
                  Spacing.lg,
                  Spacing.md,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SelectableText.rich(
                      maskedSpan(text, style.fontSize ?? 14),
                      key: const Key('sms-origin-text'),
                      style: style,
                    ),
                    const SizedBox(height: Spacing.sm),
                    Text(
                      'Read from your phone’s messages. Dhadda keeps no copy.',
                      style: AppType.caption.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: _open,
          child: FormRow(
            key: const Key('sms-origin-original'),
            icon: AppIcons.sms,
            onTap: () {
              Haptics.selection();
              setState(() => _open = !_open);
            },
            child: _linkRow(
              colors,
              'Original SMS',
              _open ? AppIcons.chevronUp : AppIcons.chevronDown,
            ),
          ),
        ),
        // A zero-length AnimatedSize would re-dirty its own layout.
        if (MediaQuery.maybeDisableAnimationsOf(context) ?? false)
          message
        else
          AnimatedSize(
            alignment: Alignment.topCenter,
            duration: Motion.base,
            curve: Motion.ease,
            child: message,
          ),
      ],
    );
  }
}

/// What the owner says an imported entry was.
enum SmsAnswer { moved, shared }

/// "What was this?": moved between the owner's own accounts, or (expenses
/// only) shared with someone.
Future<SmsAnswer?> showWhatWasThis(
  BuildContext context, {
  required String subtitle,
  required bool income,
  required bool split,
}) {
  return showModalBottomSheet<SmsAnswer>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.of(context).surface2,
    barrierColor: SheetStyle.scrimOf(context),
    shape: SheetStyle.shape(context),
    builder: (sheet) {
      void pick(SmsAnswer answer) => Navigator.of(sheet).pop(answer);
      return FormSheetShell(
        title: 'What was this?',
        subtitle: subtitle,
        footer: null,
        children: [
          SettingsCard(
            children: [
              Semantics(
                enabled: !split,
                child: SettingsRow(
                  key: const Key('sms-what-moved'),
                  icon: AppIcons.movedMoney,
                  iconColor: split ? AppColors.of(sheet).textSecondary : null,
                  title: 'Moved between my accounts',
                  titleMaxLines: 3,
                  subtitle: split
                      ? 'Remove the split first'
                      : 'Takes it out of ${income ? 'income' : 'spending'}. '
                            'Undo is offered.',
                  trailing: split ? null : const SettingsChevron(),
                  onTap: split ? null : () => pick(SmsAnswer.moved),
                ),
              ),
              if (!income)
                SettingsRow(
                  key: const Key('sms-what-shared'),
                  icon: AppIcons.split,
                  title: 'Shared with someone',
                  titleMaxLines: 3,
                  subtitle: 'Opens Split',
                  trailing: const SettingsChevron(),
                  onTap: () => pick(SmsAnswer.shared),
                ),
            ],
          ),
        ],
      );
    },
  );
}
