import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/settings_repository.dart';
import '../../core/errors/error_code.dart';
import '../../l10n/app_localizations.dart';
import '../../services/auth/audar_auth.dart';
import '../theme/tokens.dart';
import '../widgets/components.dart';

/// Shown instead of the app until signed in: the winged mark, the product
/// name, slogan and one-line description, a single sign-in button and a quiet
/// footer. While the browser sign-in is open, the button shows progress and
/// two links offer to reopen the page or cancel.
class LoginPage extends StatelessWidget {
  const LoginPage({super.key, required this.auth, required this.settings});
  final AudarAuth auth;
  final SettingsRepository settings;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    return Scaffold(
      backgroundColor: c.bg,
      body: ListenableBuilder(
        listenable: Listenable.merge([auth, settings]),
        builder: (context, _) {
          final signingIn = auth.status == AudarAuthStatus.signingIn;
          return Column(
            children: [
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 32,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const AudarLogo(size: 120),
                          const SizedBox(height: 28),
                          Text(
                            l.loginTitle,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 36,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.9,
                              height: 1.1,
                              color: c.ink,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            l.loginSubtitle,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 20,
                              letterSpacing: -0.2,
                              height: 1.3,
                              color: c.ink2,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            l.loginBrowserDesc,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 16,
                              height: 1.55,
                              color: c.muted,
                            ),
                          ),
                          if (settings.audarApiBaseEditable) ...[
                            const SizedBox(height: 18),
                            _ServerChip(
                              settings: settings,
                              enabled: !signingIn,
                            ),
                          ],
                          const SizedBox(height: 40),
                          _signInButton(context, l, c, signingIn),
                          const SizedBox(height: 14),
                          SizedBox(
                            height: 44,
                            child: Center(child: _status(l, c, signingIn)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 28),
                child: Text(
                  l.loginFooter,
                  key: const Key('login-footer'),
                  style: TextStyle(fontSize: AudarTokens.fsMd, color: c.muted2),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _signInButton(
    BuildContext context,
    AppLocalizations l,
    AudarColors c,
    bool signingIn,
  ) => SizedBox(
    width: 320,
    height: 50,
    child: FilledButton(
      key: const Key('login-browser'),
      onPressed: signingIn ? null : () => unawaited(auth.signIn()),
      style: FilledButton.styleFrom(
        backgroundColor: c.ink,
        foregroundColor: c.bg,
        disabledBackgroundColor: c.ink.withValues(alpha: 0.82),
        disabledForegroundColor: c.bg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w500,
          letterSpacing: -0.1,
        ),
      ),
      child: signingIn
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: c.bg),
                ),
                const SizedBox(width: 12),
                // Long translations or large system text sizes shorten the
                // label instead of overflowing the fixed-width button.
                Flexible(
                  child: Text(
                    l.loginSigningIn,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            )
          : Text(l.loginWithBrowser),
    ),
  );

  /// Below the button: reopen / cancel while signing in, or the last error.
  Widget _status(AppLocalizations l, AudarColors c, bool signingIn) {
    final error = auth.lastError;
    if (signingIn) {
      return Row(
        key: const Key('login-pending'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: _LinkButton(
              key: const Key('login-reopen'),
              label: l.loginReopen,
              onTap: () => unawaited(auth.reopenSignIn()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              '·',
              style: TextStyle(fontSize: AudarTokens.fsLg, color: c.muted2),
            ),
          ),
          Flexible(
            child: _LinkButton(
              key: const Key('login-cancel'),
              label: l.cancel,
              onTap: auth.cancelSignIn,
            ),
          ),
        ],
      );
    }
    if (error == null) return const SizedBox.shrink();
    return Text(
      error.code == ErrorCode.authExpired && error.message == 'session expired'
          ? l.audarSessionExpired
          : l.audarSignInFailed(
              error.message.isEmpty ? '${error.code}' : error.message,
            ),
      key: const Key('login-error'),
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: AudarTokens.fsMd, height: 1.5, color: c.rec),
    );
  }
}

/// Quiet text action under the sign-in button.
class _LinkButton extends StatelessWidget {
  const _LinkButton({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: c.muted,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: AudarTokens.fsMd,
          fontWeight: FontWeight.w400,
        ),
      ),
    );
  }
}

/// "Server: host ▾" pill. Settings are behind
/// the login, so this is where the Audar API origin is changed before signing in.
/// Development builds only; packaged builds don't show it.
class _ServerChip extends StatelessWidget {
  const _ServerChip({required this.settings, required this.enabled});
  final SettingsRepository settings;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final uri = Uri.tryParse(settings.audarApiBase);
    final host = uri == null || uri.host.isEmpty
        ? settings.audarApiBase
        : uri.host;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          l.loginServer,
          style: TextStyle(fontSize: AudarTokens.fsSm, color: c.muted),
        ),
        const SizedBox(width: 8),
        Material(
          color: c.bg,
          shape: StadiumBorder(side: BorderSide(color: c.hairlineStrong)),
          child: InkWell(
            key: const Key('login-server'),
            customBorder: const StadiumBorder(),
            onTap: enabled ? () => unawaited(_edit(context)) : null,
            child: Container(
              height: 24,
              constraints: const BoxConstraints(maxWidth: 260),
              padding: const EdgeInsets.fromLTRB(9, 0, 8, 0),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.dns_outlined, size: 13, color: c.muted),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      host,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: AudarTokens.fsSm,
                        fontWeight: FontWeight.w500,
                        color: c.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.expand_more_rounded, size: 14, color: c.muted),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _edit(BuildContext context) async {
    final value = await showDialog<String>(
      context: context,
      builder: (context) => _ServerDialog(initial: settings.audarApiBase),
    );
    if (value != null) settings.audarApiBase = value;
  }
}

/// Edits the Audar API origin; pops the new value, or null on cancel.
class _ServerDialog extends StatefulWidget {
  const _ServerDialog({required this.initial});
  final String initial;

  @override
  State<_ServerDialog> createState() => _ServerDialogState();
}

class _ServerDialogState extends State<_ServerDialog> {
  late final _ctl = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l.loginServer),
      content: SizedBox(
        width: 380,
        child: TextField(
          key: const Key('login-server-field'),
          controller: _ctl,
          autofocus: true,
          style: const TextStyle(fontSize: AudarTokens.fsBase),
          decoration: InputDecoration(labelText: l.audarApiBase),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          key: const Key('login-server-save'),
          onPressed: () => Navigator.pop(context, _ctl.text),
          child: Text(l.save),
        ),
      ],
    );
  }
}
