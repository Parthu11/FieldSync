import 'package:flutter/material.dart';

import '../../domain/visit.dart';
import '../../domain/visit_recorder.dart';
import '../widgets/shop_photo_field.dart';

class LogVisitScreen extends StatefulWidget {
  const LogVisitScreen({
    super.key,
    required this.recorder,
    required this.onSaved,
  });

  final VisitRecorder recorder;
  final VoidCallback onSaved;

  @override
  State<LogVisitScreen> createState() => _LogVisitScreenState();
}

class _LogVisitScreenState extends State<LogVisitScreen> {
  final _form = GlobalKey<FormState>();
  final _shopName = TextEditingController();
  final _note = TextEditingController();
  VisitOutcome? _outcome;
  String? _photoSource;
  bool _saving = false;
  bool _saveFailed = false;

  @override
  void dispose() {
    _shopName.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final onSaved = widget.onSaved;
    setState(() {
      _saving = true;
      _saveFailed = false;
    });
    FocusScope.of(context).unfocus();

    try {
      await widget.recorder.save(
        shopName: _shopName.text,
        outcome: _outcome!,
        note: _note.text,
        photoSource: _photoSource,
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveFailed = true;
        });
      }
      return;
    }

    if (mounted) Navigator.of(context).pop(true);
    onSaved();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(title: const Text('Log Visit')),
        body: SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Visit details', style: textTheme.headlineMedium),
                      const SizedBox(height: 24),
                      TextFormField(
                        controller: _shopName,
                        enabled: !_saving,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Shop name',
                          hintText: 'e.g. Green Corner Market',
                          prefixIcon: Icon(Icons.storefront_outlined),
                        ),
                        validator: (value) => (value?.trim().isEmpty ?? true)
                            ? 'Enter a shop name.'
                            : null,
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<VisitOutcome>(
                        initialValue: _outcome,
                        isExpanded: true,
                        items: [
                          for (final outcome in VisitOutcome.values)
                            DropdownMenuItem(
                              value: outcome,
                              child: Text(
                                outcome.label,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: _saving ? null : (value) => _outcome = value,
                        decoration: const InputDecoration(
                          labelText: 'Outcome',
                          prefixIcon: Icon(Icons.assignment_outlined),
                        ),
                        validator: (value) =>
                            value == null ? 'Select a visit outcome.' : null,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _note,
                        enabled: !_saving,
                        minLines: 4,
                        maxLines: 7,
                        textCapitalization: TextCapitalization.sentences,
                        keyboardType: TextInputType.multiline,
                        decoration: const InputDecoration(
                          labelText: 'Note (optional)',
                          hintText: 'Add details to remember or follow up on',
                          alignLabelWithHint: true,
                        ),
                      ),
                      const SizedBox(height: 16),
                      ShopPhotoField(
                        enabled: !_saving,
                        onChanged: (path) => _photoSource = path,
                      ),
                      if (_saveFailed) ...[
                        const SizedBox(height: 16),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            'Couldn’t save this visit on this device. Try again.',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check_rounded),
                  label: Text(_saving ? 'Saving…' : 'Save visit'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
