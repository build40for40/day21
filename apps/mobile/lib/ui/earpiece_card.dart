import 'package:flutter/material.dart';

import '../services.dart';
import '../voice/model_downloader.dart';

/// Offers the speech model download, so they can talk back on calls.
class EarpieceCard extends StatefulWidget {
  const EarpieceCard({super.key, required this.controller});

  final MissionController controller;

  @override
  State<EarpieceCard> createState() => _EarpieceState();
}

class _EarpieceState extends State<EarpieceCard> {
  bool? _ready;
  DownloadProgress? _progress;
  String? _error;

  @override
  void initState() {
    super.initState();
    final voice = widget.controller.services.voice;
    if (voice == null) {
      _ready = true;
    } else {
      voice.isReady().then((ready) {
        if (mounted) setState(() => _ready = ready);
      });
    }
  }

  Future<void> _download() async {
    final voice = widget.controller.services.voice;
    if (voice == null) return;
    setState(() => _error = null);
    try {
      await for (final progress in voice.prepare()) {
        if (mounted) setState(() => _progress = progress);
      }
      if (mounted) setState(() => _ready = true);
    } on Object catch (e) {
      if (mounted) setState(() => _error = 'Download failed. Try again.');
      debugPrint('Earpiece download failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final voice = widget.controller.services.voice;
    if (_ready != false || voice == null) return const SizedBox.shrink();
    final progress = _progress;
    final mb = (voice.downloadBytes / 1e6).round();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Get the earpiece so you can talk back on calls. '
              'Best on Wi-Fi.',
            ),
            const SizedBox(height: 8),
            if (progress != null && !progress.done)
              LinearProgressIndicator(value: progress.fraction)
            else
              TextButton.icon(
                onPressed: _download,
                icon: const Icon(Icons.download),
                label: Text('Download ($mb MB)'),
              ),
            if (_error != null) Text(_error!),
          ],
        ),
      ),
    );
  }
}
