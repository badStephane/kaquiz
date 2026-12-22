import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/app_feedback.dart';
import '../data/profile_controller.dart';
import '../models/me.dart';

/// Opens the sheet that edits the name friends see, and confirms once saved.
Future<void> showEditNameSheet(BuildContext context, ProfileController controller) async {
  final isSaved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _EditNameSheet(controller: controller),
  );
  if (isSaved == true && context.mounted) showAppSnack(context, 'Nom mis à jour', isSuccess: true);
}

class _EditNameSheet extends StatefulWidget {
  const _EditNameSheet({required this.controller});

  final ProfileController controller;

  @override
  State<_EditNameSheet> createState() => _EditNameSheetState();
}

class _EditNameSheetState extends State<_EditNameSheet> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.controller.me?.name ?? '');
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (widget.controller.isSavingName || !_form.currentState!.validate()) return;
    if (_name.text.trim() == widget.controller.me?.name) return Navigator.pop(context, false);
    setState(() => _error = null);
    final error = await widget.controller.rename(_name.text);
    if (!mounted) return;
    if (error == null) return Navigator.pop(context, true);
    setState(() => _error = error);
  }

  static String? _validate(String? value) =>
      (value ?? '').trim().isEmpty ? 'Entrez le nom que verront vos amis.' : null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      // Stays above the keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Modifier le profil', style: theme.textTheme.headlineSmall),
                const SizedBox(height: 8),
                Text(
                  'Votre photo est celle de votre compte Google.',
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 20),
                Text('Nom affiché', style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _name,
                  autofocus: true,
                  validator: _validate,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.name],
                  inputFormatters: [LengthLimitingTextInputFormatter(Me.maxNameLength)],
                  onFieldSubmitted: (_) => _save(),
                  decoration: const InputDecoration(
                    helperText: 'Vos amis le voient sur la carte. ${Me.maxNameLength} caractères max.',
                    helperMaxLines: 2,
                  ),
                ),
                if (_error case final error?) ...[
                  const SizedBox(height: 12),
                  Semantics(
                    liveRegion: true,
                    child: Text(error, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error)),
                  ),
                ],
                const SizedBox(height: 20),
                ListenableBuilder(
                  listenable: widget.controller,
                  builder: (context, _) => FilledButton(
                    onPressed: widget.controller.isSavingName ? null : _save,
                    child: widget.controller.isSavingName
                        ? const SizedBox.square(
                            dimension: 22,
                            child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: 'Enregistrement'),
                          )
                        : const Text('Enregistrer'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
