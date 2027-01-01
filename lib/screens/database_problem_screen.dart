import 'package:flutter/material.dart';
import '../theme/app_icons.dart';

import '../widgets/page.dart';

/// Shown instead of the app when the database file would not open.
///
/// The point is honesty: an empty expense tracker is indistinguishable from
/// deleted data, so the user is told what happened, that a copy of the file
/// was kept, and given an explicit choice. [onRetry] re-runs the load against a
/// fresh file (the honest first try after an interrupted upgrade);
/// [onRestore] brings back a copy or a backup file; [onStartEmpty] proceeds with whatever the load produces.
class DatabaseProblemScreen extends StatefulWidget {
  final String message;
  final VoidCallback onRetry;
  final VoidCallback onStartEmpty;

  /// Lets the owner pick a backup and restores it; done when it is over.
  final Future<void> Function(BuildContext context) onRestore;

  const DatabaseProblemScreen({
    super.key,
    required this.message,
    required this.onRetry,
    required this.onStartEmpty,
    required this.onRestore,
  });

  @override
  State<DatabaseProblemScreen> createState() => _DatabaseProblemScreenState();
}

class _DatabaseProblemScreenState extends State<DatabaseProblemScreen> {
  /// Two at once would both move the database.
  bool _restoring = false;

  Future<void> _restore() async {
    setState(() => _restoring = true);
    try {
      await widget.onRestore(context);
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: pageInsets(context, vertical: 48),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      AppIcons.warning,
                      size: 48,
                      color: theme.colorScheme.error,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Your data could not be opened',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      widget.message,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Nothing deleted',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _restoring ? null : widget.onRetry,
                      child: const Text('Try again'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      key: const Key('database-restore'),
                      onPressed: _restoring ? null : _restore,
                      child: const Text('Restore a backup'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _restoring ? null : widget.onStartEmpty,
                      child: const Text('Start with an empty tracker'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}