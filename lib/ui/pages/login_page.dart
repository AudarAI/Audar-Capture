import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/settings_repository.dart';
import '../../core/errors/error_code.dart';
import '../../l10n/app_localizations.dart';
import '../../services/auth/audar_auth.dart';
import '../theme/tokens.dart';
import '../widgets/components.dart';

/// Shown instead of the app until signed in, modelled on the original's
/// `renderer/login.html`: logo, welcome title, a card with the sign-in method,
/// and a status area (spinner + browser hint, or the error). Audar only signs
/// in through the browser, so the original's QR/Google/Apple tabs are omitted;
/// its endpoint picker becomes the server line under the subtitle.
class LoginPage extends StatelessWidget {
  const LoginPage({super.key, required this.auth, required this.settings});
  final AudarAuth auth;
  final SettingsRepository settings;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = SpeaklyColors.of(context);
    return Scaffold(
      backgroundColor: c.bg,
      body: ListenableBuilder(
        listenable: Listenable.merge([auth, settings]),
        builder: (context, _) {
          final signingIn = auth.status == AudarAuthStatus.signingIn;
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SpeaklyLogo(size: 104),
                    const SizedBox(height: 20),
                    Text(
                      l.loginTitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 30, fontWeight: FontWeight.w600, letterSpacing: -0.5, color: c.ink),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l.loginSubtitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15, height: 1.5, color: c.muted),
                    ),
                    if (settings.audarApiBaseEditable) ...[
                      const SizedBox(height: 10),
                      _ServerChip(settings: settings, enabled: !signingIn),
                    ],
                    const SizedBox(height: 18),
                    _card(context, l, c, signingIn),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _card(BuildContext context, AppLocalizations l, SpeaklyColors c, bool signingIn) {
    final error = auth.lastError;
    return Container(
      key: const Key('login-card'),
      width: 560,
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 18),
      decoration: BoxDecoration(
        color: c.bg,
        border: Border.all(color: c.hairline),
        borderRadius: BorderRadius.circular(SpeaklyTokens.radiusCard),
        boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 24, offset: Offset(0, 8))],
      ),
      child: Column(
        children: [
          Text(
            l.loginBrowserDesc,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: SpeaklyTokens.fsBase, height: 1.6, color: c.muted),
          ),
          const SizedBox(height: 16),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('login-browser'),
                onPressed: signingIn ? null : () => unawaited(auth.signIn()),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SpeaklyTokens.radiusCard)),
                  textStyle: Theme.of(context).textTheme.labelLarge!
                      .copyWith(fontSize: 17, fontWeight: FontWeight.w500),
                ),
                child: Text(l.loginWithBrowser),
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (signingIn)
            _signingIn(l, c)
          else if (error != null)
            Container(
              key: const Key('login-error'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: c.rec.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(SpeaklyTokens.radiusButton),
              ),
              child: Text(
                error.code == ErrorCode.authExpired && error.message == 'session expired'
                    ? l.audarSessionExpired
                    : l.audarSignInFailed(error.message.isEmpty ? '${error.code}' : error.message),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: SpeaklyTokens.fsMd, height: 1.5, color: c.rec),
              ),
            )
          else
            const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _signingIn(AppLocalizations l, SpeaklyColors c) => Column(
    key: const Key('login-pending'),
    children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2, color: c.ink)),
          const SizedBox(width: 10),
          Text(
            l.loginSigningIn,
            style: TextStyle(fontSize: SpeaklyTokens.fsMd, color: c.ink),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(color: c.panel2, borderRadius: BorderRadius.circular(SpeaklyTokens.radiusButton)),
        child: Column(
          children: [
            Text(
              l.loginBrowserHint,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: SpeaklyTokens.fsMd, height: 1.5, color: c.ink),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _LinkButton(
                  key: const Key('login-reopen'),
                  label: l.loginReopen,
                  onTap: () => unawaited(auth.reopenSignIn()),
                ),
                const SizedBox(width: 16),
                _LinkButton(key: const Key('login-cancel'), label: l.cancel, onTap: auth.cancelSignIn),
              ],
            ),
          ],
        ),
      ),
    ],
  );
}

/// Underlined text action (`.browser-hint-btn`).
class _LinkButton extends StatelessWidget {
  const _LinkButton({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = SpeaklyColors.of(context);
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: c.ink,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: SpeaklyTokens.fsBase,
          fontWeight: FontWeight.w400,
          decoration: TextDecoration.underline,
        ),
      ),
    );
  }
}

/// "Server: host ▾" pill (the original's `.ep-trigger`). Settings are behind
/// the login, so this is where the Audar API origin is changed before signing in.
/// Development builds only; packaged builds don't show it.
class _ServerChip extends StatelessWidget {
  const _ServerChip({required this.settings, required this.enabled});
  final SettingsRepository settings;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = SpeaklyColors.of(context);
    final uri = Uri.tryParse(settings.audarApiBase);
    final host = uri == null || uri.host.isEmpty ? settings.audarApiBase : uri.host;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          l.loginServer,
          style: TextStyle(fontSize: SpeaklyTokens.fsSm, color: c.muted),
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
                      style: TextStyle(fontSize: SpeaklyTokens.fsSm, fontWeight: FontWeight.w500, color: c.ink),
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
          style: const TextStyle(fontSize: SpeaklyTokens.fsBase),
          decoration: InputDecoration(labelText: l.audarApiBase),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        FilledButton(
          key: const Key('login-server-save'),
          onPressed: () => Navigator.pop(context, _ctl.text),
          child: Text(l.save),
        ),
      ],
    );
  }
}
