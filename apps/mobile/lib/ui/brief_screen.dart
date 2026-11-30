import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../handlers/handlers.dart';
import '../services.dart';
import 'dossier_screen.dart';
import 'handler_picker_screen.dart';

/// "What needs doing in the next 24 hours?"
class BriefScreen extends StatefulWidget {
  const BriefScreen({super.key, required this.controller});

  final MissionController controller;

  @override
  State<BriefScreen> createState() => _BriefScreenState();
}

class _BriefScreenState extends State<BriefScreen> {
  final _text = TextEditingController();
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _brief() async {
    final text = _text.text.trim();
    if (text.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final dossier = await widget.controller.brief(text);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DossierScreen(
            controller: widget.controller,
            brief: text,
            dossier: dossier,
          ),
        ),
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.friendly);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pack = widget.controller.handler!;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text('${pack.name} is listening'),
        actions: [
          if (handlers.length > 1)
            TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      HandlerPickerScreen(controller: widget.controller),
                ),
              ),
              child: const Text('Swap handler'),
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'What needs doing in the next 24 hours?',
              style: text.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              'The one thing you really can\'t miss. Say when it has to be '
              'done by if you know.',
              style: text.bodyLarge,
            ),
            const SizedBox(height: 20),
            TextField(
              key: const Key('brief'),
              controller: _text,
              minLines: 3,
              maxLines: 6,
              maxLength: 1000,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText:
                    'Pick up Maya at 4. Fill the car up before the motorway '
                    'tomorrow morning.',
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _error!,
                  style: text.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
            FilledButton(
              onPressed: _busy ? null : _brief,
              child: _busy
                  ? const SizedBox.square(
                      dimension: 24,
                      child: CircularProgressIndicator(strokeWidth: 3),
                    )
                  : Text('Brief ${pack.name}'),
            ),
          ],
        ),
      ),
    );
  }
}
