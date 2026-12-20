import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../profile/data/profile_repository.dart';
import '../../profile/models/me.dart';
import 'step_layout.dart';

/// Onboarding step 2: the name friends will see, taken from Google and
/// editable, and the email they find the user by. The avatar is the Google
/// picture: the API has no photo upload.
class ProfileStep extends StatefulWidget {
  const ProfileStep({
    super.key,
    required this.profile,
    required this.onDone,
    required this.onSessionExpired,
  });

  final ProfileRepository profile;
  final VoidCallback onDone;

  /// Called on a 401: the stored token is no longer valid.
  final VoidCallback onSessionExpired;

  @override
  State<ProfileStep> createState() => _ProfileStepState();
}

class _ProfileStepState extends State<ProfileStep> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  Me? _me;
  bool _hasLoadFailed = false;
  bool _isSaving = false;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _hasLoadFailed = false);
    try {
      final me = await widget.profile.fetchMe();
      if (!mounted) return;
      _name.text = me.name;
      setState(() => _me = me);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 401) return widget.onSessionExpired();
      setState(() => _hasLoadFailed = true);
    }
  }

  Future<void> _finish() async {
    final me = _me;
    if (me == null || _isSaving || !_form.currentState!.validate()) return;
    if (_name.text.trim() == me.name) return widget.onDone();

    setState(() {
      _isSaving = true;
      _saveError = null;
    });
    try {
      await widget.profile.updateName(_name.text);
      if (mounted) widget.onDone();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 401) return widget.onSessionExpired();
      setState(() {
        _isSaving = false;
        _saveError = _saveErrorFor(e);
      });
    }
  }

  static String _saveErrorFor(ApiException e) => switch (e.statusCode) {
        null => 'Impossible de joindre le serveur. Vérifiez votre connexion et réessayez.',
        400 => 'Ce nom n\'est pas accepté. ${Me.maxNameLength} caractères maximum.',
        _ => 'L\'enregistrement a échoué. Réessayez.',
      };

  static String? _validateName(String? value) =>
      (value ?? '').trim().isEmpty ? 'Entrez le nom que verront vos amis.' : null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final me = _me;
    return OnboardingStepLayout(
      step: 2,
      stepCount: 2,
      content: [
        Text('Comment vos amis vous reconnaîtront', style: theme.textTheme.headlineMedium),
        const SizedBox(height: 12),
        Text(
          'Votre nom et votre photo Google apparaissent sur la carte de vos amis.',
          style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 32),
        if (me != null)
          _ProfileForm(form: _form, name: _name, me: me, validateName: _validateName, onSubmit: _finish)
        else if (_hasLoadFailed)
          _LoadError(onRetry: _load)
        else
          const Center(child: CircularProgressIndicator(semanticsLabel: 'Chargement du profil')),
      ],
      actions: [
        if (_saveError case final error?) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
            ),
          ),
          const SizedBox(height: 12),
        ],
        FilledButton(
          onPressed: me == null || _isSaving ? null : _finish,
          child: _isSaving
              ? const SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: 'Enregistrement'),
                )
              : const Text('Terminer'),
        ),
      ],
    );
  }
}

class _ProfileForm extends StatelessWidget {
  const _ProfileForm({
    required this.form,
    required this.name,
    required this.me,
    required this.validateName,
    required this.onSubmit,
  });

  static const _avatarSize = 120.0;

  final GlobalKey<FormState> form;
  final TextEditingController name;
  final Me me;
  final FormFieldValidator<String> validateName;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = theme.textTheme.titleSmall;
    return Form(
      key: form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: ValueListenableBuilder(
              valueListenable: name,
              builder: (context, value, _) =>
                  UserAvatar(name: value.text, avatarUrl: me.avatar, email: me.email, size: _avatarSize),
            ),
          ),
          const SizedBox(height: 32),
          Text('Nom affiché', style: label),
          const SizedBox(height: 8),
          TextFormField(
            controller: name,
            validator: validateName,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.name],
            inputFormatters: [LengthLimitingTextInputFormatter(Me.maxNameLength)],
            onFieldSubmitted: (_) => onSubmit(),
            decoration: const InputDecoration(
              helperMaxLines: 2,
              helperText: 'Repris de votre compte Google. ${Me.maxNameLength} caractères max.',
            ),
          ),
          const SizedBox(height: 20),
          Text('Email', style: label),
          const SizedBox(height: 8),
          TextFormField(
            initialValue: me.email,
            readOnly: true,
            style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            decoration: InputDecoration(
              fillColor: theme.colorScheme.surfaceContainerHigh,
              helperMaxLines: 2,
              helperText: 'Vos amis vous trouvent avec cette adresse.',
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(
          'Impossible de charger votre profil. Vérifiez votre connexion.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: 16),
        OutlinedButton(onPressed: onRetry, child: const Text('Réessayer')),
      ],
    );
  }
}
