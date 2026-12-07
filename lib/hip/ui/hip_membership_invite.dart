import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../control/hip_invites.dart';
import '../control/hip_membership.dart';
import 'hip_text.dart';
import 'hip_theme.dart';

String hipInviteTrialStatus(BuildContext context, DateTime end) {
  final text = HipText.of(context);
  final date = MaterialLocalizations.of(
    context,
  ).formatMediumDate(end.toLocal());
  return text.pick('邀请试用 · $date 到期', 'Invite trial · Ends $date');
}

String _title(HipText text) => text.pick('输入邀请码', 'Enter invite code');

String _subtitle(HipText text) =>
    text.pick('免费试用，不会自动续订。', 'Free trial without auto-renewal.');

class HipInviteEntry extends StatelessWidget {
  const HipInviteEntry({super.key, required this.membership});

  final HipMembership membership;

  @override
  Widget build(BuildContext context) {
    final text = HipText.of(context);
    final title = Theme.of(context).textTheme.titleMedium;
    final detail = Theme.of(context).textTheme.bodySmall;
    return Material(
      color: Color.alphaBlend(
        HipColors.jade.withValues(alpha: HipColors.isDark ? .12 : .08),
        HipColors.surface,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: HipColors.jade.withValues(alpha: .26)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const ValueKey('membership-invite-entry'),
        onTap: membership.busy
            ? null
            : () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                showDragHandle: true,
                backgroundColor: HipColors.surface,
                constraints: const BoxConstraints(maxWidth: 480),
                builder: (_) => _InviteCodeSheet(membership),
              ),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 13, 14, 13),
          child: Row(
            children: [
              const _InviteMark(),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _title(text),
                      style: title?.copyWith(
                        color: HipColors.text,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _subtitle(text),
                      style: detail?.copyWith(color: HipColors.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 15,
                color: HipColors.jadeText,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InviteMark extends StatelessWidget {
  const _InviteMark();

  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 44,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(14),
      color: HipColors.jade.withValues(alpha: HipColors.isDark ? .23 : .15),
    ),
    child: Icon(
      Icons.confirmation_number_outlined,
      color: HipColors.jadeText,
      size: 23,
    ),
  );
}

class _InviteCodeSheet extends StatefulWidget {
  const _InviteCodeSheet(this.membership);

  final HipMembership membership;

  @override
  State<_InviteCodeSheet> createState() => _InviteCodeSheetState();
}

class _InviteCodeSheetState extends State<_InviteCodeSheet> {
  static final _formatter = TextInputFormatter.withFunction((_, value) {
    if (!value.composing.isCollapsed) return value;
    final selection = value.selection;
    return TextEditingValue(
      text: normalizeInviteCode(value.text),
      selection: selection.isValid
          ? TextSelection(
              baseOffset: normalizeInviteCode(
                value.text.substring(0, selection.baseOffset),
              ).length,
              extentOffset: normalizeInviteCode(
                value.text.substring(0, selection.extentOffset),
              ).length,
            )
          : selection,
    );
  });

  final _code = TextEditingController();
  bool _submitting = false;
  InviteResult? _result;

  bool get _canSubmit =>
      !_submitting && isValidInviteCode(normalizeInviteCode(_code.text));

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted || _submitting) return;
    final text = data?.text;
    if (text == null || text.trim().isEmpty) return;
    final code = normalizeInviteCode(text);
    _code.value = TextEditingValue(
      text: code,
      selection: TextSelection.collapsed(offset: code.length),
    );
    setState(
      () => _result = isValidInviteCode(code) ? null : InviteResult.invalid,
    );
  }

  Future<void> _redeem() async {
    if (!_canSubmit) return;
    setState(() {
      _submitting = true;
      _result = null;
    });
    final result = await widget.membership.redeemInvite(_code.text);
    if (!mounted) return;
    if (widget.membership.isPremium &&
        (result == InviteResult.active ||
            result == InviteResult.alreadyMember ||
            result == InviteResult.activeInvite)) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      _submitting = false;
      _result = result;
    });
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = HipText.of(context);
    final type = Theme.of(context).textTheme;
    final material = MaterialLocalizations.of(context);
    final feedback = switch (_result) {
      InviteResult.invalid => text.pick(
        '此邀请码无法使用。',
        'This invite code cannot be used.',
      ),
      InviteResult.alreadyRedeemed => text.pick(
        '你已兑换过此邀请码。',
        'You have already redeemed this code.',
      ),
      InviteResult.alreadyMember => text.pick(
        '你已开通会员。',
        'Your membership is already active.',
      ),
      InviteResult.activeInvite ||
      InviteResult.pending ||
      InviteResult.active => text.pick(
        '正在处理你的邀请，请稍后用同一个邀请码重试。',
        'Your invite is being processed. Try the same code again shortly.',
      ),
      InviteResult.rateLimited => text.pick(
        '尝试次数过多，请稍后再试。',
        'Too many attempts. Try again later.',
      ),
      InviteResult.inactive || InviteResult.unavailable => text.pick(
        '暂时无法兑换邀请码，请稍后再试。',
        'Invite redemption is unavailable. Try again later.',
      ),
      null => null,
    };
    const radius = BorderRadius.all(Radius.circular(18));
    final border = OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(color: HipColors.line),
    );
    final brand = HipColors.jadeDeep;
    return SafeArea(
      top: false,
      child: AnimatedPadding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        child: SingleChildScrollView(
          padding: const EdgeInsetsDirectional.fromSTEB(22, 0, 22, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const _InviteMark(),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _title(text),
                      style: type.titleLarge?.copyWith(
                        color: HipColors.text,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    color: HipColors.muted,
                    tooltip: material.closeButtonTooltip,
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                _subtitle(text),
                style: type.bodyMedium?.copyWith(color: HipColors.muted),
              ),
              const SizedBox(height: 20),
              Semantics(
                label: _title(text),
                child: TextField(
                  key: const ValueKey('membership-invite-code'),
                  controller: _code,
                  autofocus: true,
                  readOnly: _submitting,
                  autocorrect: false,
                  enableSuggestions: false,
                  smartDashesType: SmartDashesType.disabled,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.done,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: HipColors.text,
                    fontFamily: 'monospace',
                    fontSize: 23,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 3,
                  ),
                  cursorColor: HipColors.jadeText,
                  inputFormatters: [_formatter],
                  decoration: InputDecoration(
                    hintText: '···· ····',
                    hintStyle: TextStyle(color: HipColors.muted),
                    hintTextDirection: TextDirection.ltr,
                    filled: true,
                    fillColor: HipColors.background,
                    contentPadding: const EdgeInsetsDirectional.fromSTEB(
                      16,
                      18,
                      10,
                      18,
                    ),
                    enabledBorder: border,
                    focusedBorder: border.copyWith(
                      borderSide: BorderSide(
                        color: HipColors.jadeText,
                        width: 1.5,
                      ),
                    ),
                    suffixIcon: IconButton(
                      tooltip: material.pasteButtonLabel,
                      onPressed: _submitting ? null : _paste,
                      icon: Icon(
                        Icons.content_paste_rounded,
                        size: 20,
                        color: HipColors.jadeText,
                      ),
                    ),
                  ),
                  onChanged: (_) => setState(() => _result = null),
                  onSubmitted: (_) => _redeem(),
                ),
              ),
              if (feedback != null) ...[
                const SizedBox(height: 10),
                Semantics(
                  liveRegion: true,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: HipColors.jade.withValues(alpha: .10),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        feedback,
                        style: type.bodySmall?.copyWith(color: HipColors.text),
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                key: const ValueKey('membership-invite-redeem'),
                onPressed: _canSubmit ? _redeem : null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  shape: const RoundedRectangleBorder(borderRadius: radius),
                  backgroundColor: brand,
                  foregroundColor: Colors.white,
                ),
                child: _submitting
                    ? const SizedBox.square(
                        dimension: 19,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(text.pick('兑换', 'Redeem')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
