import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/log/logger.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/platform_services.dart';
import '../theme/tokens.dart';
import '../widgets/components.dart';

/// Recent log records (newest first) plus copy / open-folder actions.
class LogsPage extends StatefulWidget {
  const LogsPage({super.key, this.log, this.opener = const SystemUrlOpener()});
  final AppLog? log;
  final UrlOpener opener;

  @override
  State<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends State<LogsPage> {
  AppLog get _log => widget.log ?? AppLog.instance;
  StreamSubscription<LogRecord>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = _log.records.listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }

  Color _color(AudarColors c, LogLevel l) => switch (l) {
    LogLevel.error => c.danger,
    LogLevel.warn => c.warn,
    LogLevel.debug => c.muted2,
    LogLevel.info => c.ink2,
  };

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final records = _log.recent.toList().reversed.toList();
    final dir = _log.logDir;
    const mono = TextStyle(
      fontFamily: AudarTokens.mono,
      fontFamilyFallback: AudarTokens.monoFallback,
      fontSize: AudarTokens.fsSm,
      height: 1.6,
    );
    return LayoutBuilder(
      builder: (context, box) {
        final side = math.max(
          28.0,
          (box.maxWidth - AudarTokens.contentMaxWidth) / 2,
        );
        return Padding(
          padding: EdgeInsets.fromLTRB(side, AudarTokens.s2, side, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHeader(
                title: l.logsTitle,
                subtitle: Text(l.logsSubtitle),
                actions: [
                  OutlinedButton.icon(
                    key: const Key('logs-copy'),
                    icon: const Icon(Icons.copy_rounded, size: 15),
                    label: Text(l.logsCopy),
                    onPressed: () async {
                      final text = _log.recent
                          .map((r) => r.format())
                          .join('\n');
                      await Clipboard.setData(ClipboardData(text: text));
                      if (context.mounted) {
                        ScaffoldMessenger.of(
                          context,
                        ).showSnackBar(SnackBar(content: Text(l.logsCopied)));
                      }
                    },
                  ),
                  if (dir != null)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.folder_open_rounded, size: 15),
                      label: Text(l.logsOpenFolder),
                      onPressed: () => unawaited(
                        widget.opener
                            .open(Uri.directory(dir.path))
                            .catchError((Object _) {}),
                      ),
                    ),
                  TextButton(
                    onPressed: () => setState(_log.clear),
                    child: Text(l.logsClear),
                  ),
                ],
              ),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: c.panel,
                    border: Border.all(color: c.hairline),
                    borderRadius: BorderRadius.circular(AudarTokens.radiusCard),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: records.isEmpty
                      ? Center(
                          child: Text(
                            l.logsEmpty,
                            style: TextStyle(
                              fontSize: AudarTokens.fsMd,
                              color: c.muted,
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          itemCount: records.length,
                          itemBuilder: (context, i) => SelectableText(
                            records[i].format(),
                            style: mono.copyWith(
                              color: _color(c, records[i].level),
                            ),
                          ),
                        ),
                ),
              ),
              if (dir != null) ...[
                const SizedBox(height: 10),
                SelectableText(
                  l.logsLocation(dir.path),
                  style: monoCaps(
                    c,
                    color: c.muted2,
                  ).copyWith(letterSpacing: 0),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
