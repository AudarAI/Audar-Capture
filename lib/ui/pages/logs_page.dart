import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/log/logger.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/platform_services.dart';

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

  Color? _color(ColorScheme s, LogLevel l) => switch (l) {
        LogLevel.error => s.error,
        LogLevel.warn => Colors.orange,
        LogLevel.debug => s.onSurfaceVariant,
        LogLevel.info => null,
      };

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final records = _log.recent.toList().reversed.toList();
    final dir = _log.logDir;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(l.logsTitle, style: Theme.of(context).textTheme.headlineSmall),
        if (dir != null) ...[
          const SizedBox(height: 4),
          SelectableText(l.logsLocation(dir.path), style: Theme.of(context).textTheme.bodySmall),
        ],
        const SizedBox(height: 12),
        Wrap(spacing: 8, children: [
          OutlinedButton.icon(
            key: const Key('logs-copy'),
            icon: const Icon(Icons.copy, size: 18),
            label: Text(l.logsCopy),
            onPressed: () async {
              final text = _log.recent.map((r) => r.format()).join('\n');
              await Clipboard.setData(ClipboardData(text: text));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l.logsCopied)));
              }
            },
          ),
          if (dir != null)
            OutlinedButton.icon(
              icon: const Icon(Icons.folder_open, size: 18),
              label: Text(l.logsOpenFolder),
              onPressed: () => unawaited(widget.opener.open(Uri.directory(dir.path)).catchError((Object _) {})),
            ),
          TextButton(onPressed: () => setState(_log.clear), child: Text(l.logsClear)),
        ]),
        const SizedBox(height: 12),
        Expanded(
          child: records.isEmpty
              ? Text(l.logsEmpty)
              : ListView.builder(
                  itemCount: records.length,
                  itemBuilder: (context, i) => SelectableText(
                    records[i].format(),
                    style: TextStyle(fontFamily: 'monospace', fontSize: 12, color: _color(scheme, records[i].level)),
                  ),
                ),
        ),
      ]),
    );
  }
}
