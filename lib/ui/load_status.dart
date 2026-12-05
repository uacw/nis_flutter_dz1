import 'package:material_ui/material_ui.dart';

import '../data/cat_api.dart';

class LoadStatus extends StatelessWidget {
  const LoadStatus({
    super.key,
    required this.failure,
    required this.onRetry,
    required this.loadingLabel,
  });

  final CatFailure? failure;
  final VoidCallback onRetry;
  final String loadingLabel;

  @override
  Widget build(BuildContext context) {
    final error = failure;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (error == null) ...[
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(loadingLabel, textAlign: TextAlign.center),
            ] else ...[
              Icon(
                Icons.cloud_off_outlined,
                size: 36,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 12),
              Text(error.message, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              Semantics(
                identifier: 'retry_button',
                child: FilledButton(
                  key: const ValueKey('retry_button'),
                  onPressed: onRetry,
                  child: const Text('Повторить'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
