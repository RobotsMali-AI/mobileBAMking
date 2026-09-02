import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/model_download_service.dart';

class ModelDownloadOverlay extends StatelessWidget {
  const ModelDownloadOverlay({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final models = context.watch<ModelDownloadService>();
    if (models.isReady) return child;

    final downloadedMb = models.downloadedBytes / (1024 * 1024);
    final totalMb = models.totalBytes / (1024 * 1024);
    final failed = !models.isLoading && models.error != null;
    final label = models.currentLabel ?? 'voice models';
    final message =
        failed
            ? 'Model download failed at $label. Tap to retry and check '
                '[MODEL] and [STORAGE:download] logs.'
            : '${models.operation} $label for first use — '
                '${downloadedMb.toStringAsFixed(0)} / '
                '${totalMb.toStringAsFixed(0)} MiB. Keep the app open.';

    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: Semantics(
              liveRegion: true,
              label: message,
              child: Card(
                margin: const EdgeInsets.all(12),
                color:
                    failed
                        ? Theme.of(context).colorScheme.errorContainer
                        : Theme.of(context).colorScheme.surfaceContainerHigh,
                child: InkWell(
                  onTap: failed ? () => unawaited(models.init()) : null,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              if (failed)
                                const Icon(Icons.cloud_off, size: 20)
                              else
                                const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              const SizedBox(width: 10),
                              Expanded(child: Text(message)),
                            ],
                          ),
                          if (!failed) ...[
                            const SizedBox(height: 10),
                            LinearProgressIndicator(
                              value:
                                  models.progress > 0
                                      ? models.progress.clamp(0, 1)
                                      : null,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
