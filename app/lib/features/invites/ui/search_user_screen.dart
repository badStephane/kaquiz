import 'package:material_ui/material_ui.dart';

import '../../../core/api/action_outcome.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/validation/email.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/person_row.dart';
import '../data/invites_controller.dart';
import '../data/invites_repository.dart';
import '../models/invite.dart';
import 'invite_feedback.dart';

/// What the search shows under the field.
sealed class _Search {
  const _Search();
}

class _Idle extends _Search {
  const _Idle();
}

class _Searching extends _Search {
  const _Searching();
}

class _Found extends _Search {
  const _Found(this.user);
  final FoundUser user;
}

/// A message instead of a result: no account, own email, server down.
class _NoResult extends _Search {
  const _NoResult(this.message);
  final String message;
}

/// The Ajouter tab: find a user by their exact email, then send a request,
/// or act on the link that already exists.
class SearchUserScreen extends StatefulWidget {
  const SearchUserScreen({
    super.key,
    required this.repository,
    required this.controller,
    required this.onShowMap,
    required this.onSessionExpired,
    required this.bottomInset,
  });

  final InvitesRepository repository;
  final InvitesController controller;

  /// Opens the map, for a user who is already a friend.
  final VoidCallback onShowMap;
  final VoidCallback onSessionExpired;
  final double bottomInset;

  @override
  State<SearchUserScreen> createState() => _SearchUserScreenState();
}

class _SearchUserScreenState extends State<SearchUserScreen> {
  static const _invalidEmail = 'Adresse email invalide, par exemple nom@domaine.com';
  static const _noAccount =
      'Personne n\'utilise kaquiz avec cette adresse. Vérifiez l\'orthographe ou demandez-lui d\'installer l\'app.';
  static const _ownEmail = 'C\'est votre adresse. Saisissez celle d\'un ami.';
  static const _offline = 'Impossible de joindre le serveur. Vérifiez votre connexion.';
  static const _failed = 'La recherche a échoué. Réessayez.';

  final _email = TextEditingController();
  _Search _search = const _Idle();
  String? _fieldError;
  bool _isActing = false;

  /// Only the latest search may update the screen.
  int _searchId = 0;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    final email = _email.text.trim();
    if (!isValidEmail(email)) {
      setState(() {
        _fieldError = _invalidEmail;
        _search = const _Idle();
      });
      return;
    }
    final id = ++_searchId;
    setState(() {
      _fieldError = null;
      _search = const _Searching();
    });
    final result = await _lookUp(email);
    if (mounted && id == _searchId) setState(() => _search = result);
  }

  Future<_Search> _lookUp(String email) async {
    try {
      return _Found(await widget.repository.findByEmail(email));
    } on ApiException catch (e) {
      return switch (e.statusCode) {
        401 => _expire(),
        404 => const _NoResult(_noAccount),
        400 => const _NoResult(_ownEmail),
        null => const _NoResult(_offline),
        _ => const _NoResult(_failed),
      };
    }
  }

  _Search _expire() {
    widget.onSessionExpired();
    return const _Idle();
  }

  void _onChanged(String _) {
    if (_fieldError == null && _search is _Idle) return;
    _searchId++; // a search for the old text no longer applies
    setState(() {
      _fieldError = null;
      _search = const _Idle();
    });
  }

  void _clear() {
    _email.clear();
    _onChanged('');
  }

  Future<void> _send(FoundUser user) async {
    await _act(() async {
      try {
        await widget.controller.send(user.id);
        _show(_Found(user.withRelation(Relation.inviteSent)));
        _snack('Demande envoyée à ${_nameOf(user)}', isSuccess: true);
      } on ApiException catch (e) {
        switch (e.statusCode) {
          case 401:
            widget.onSessionExpired();
          case 409 || 404 || 400:
            await _find(); // the link changed meanwhile: show the current one
          case null:
            _snack(_offline);
          case _:
            _snack('L\'envoi a échoué. Réessayez.');
        }
      }
    });
  }

  Future<void> _accept(FoundUser user) async {
    await _act(() async {
      final outcome = await widget.controller.accept(user.id);
      switch (outcome) {
        case ActionOutcome.done:
          _show(_Found(user.withRelation(Relation.friend)));
          _snack('Vous êtes maintenant ami avec ${_nameOf(user)}', isSuccess: true);
        case ActionOutcome.gone:
          await _find();
        case _:
          if (messageFor(outcome) case final message?) _snack(message);
      }
    });
  }

  Future<void> _act(Future<void> Function() action) async {
    if (_isActing) return;
    setState(() => _isActing = true);
    await action();
    if (mounted) setState(() => _isActing = false);
  }

  void _show(_Search search) {
    if (mounted) setState(() => _search = search);
  }

  void _snack(String message, {bool isSuccess = false}) {
    if (mounted) showAppSnack(context, message, isSuccess: isSuccess);
  }

  static String _nameOf(FoundUser user) => user.name.isEmpty ? user.email : user.name;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(20, 24, 20, widget.bottomInset + 16),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          Text('Ajouter un ami', style: theme.textTheme.headlineLarge),
          const SizedBox(height: 24),
          Text('Adresse email de votre ami', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          _EmailField(controller: _email, error: _fieldError, onChanged: _onChanged, onSubmit: _find, onClear: _clear),
          const SizedBox(height: 24),
          ..._result(theme),
        ],
      ),
    );
  }

  List<Widget> _result(ThemeData theme) => switch (_search) {
        _Idle() => const [_Hint()],
        _Searching() => const [
            Center(child: CircularProgressIndicator(semanticsLabel: 'Recherche en cours')),
          ],
        _NoResult(:final message) => [
            Semantics(
              liveRegion: true,
              child: Text(message, style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ),
          ],
        _Found(:final user) => [
            Text('1 RÉSULTAT', style: theme.textTheme.labelSmall),
            const SizedBox(height: 12),
            _ResultCard(
              user: user,
              isActing: _isActing,
              onSend: () => _send(user),
              onAccept: () => _accept(user),
              onShowMap: widget.onShowMap,
            ),
            const SizedBox(height: 24),
            const _Hint(),
          ],
      };
}

class _EmailField extends StatelessWidget {
  const _EmailField({
    required this.controller,
    required this.error,
    required this.onChanged,
    required this.onSubmit,
    required this.onClear,
  });

  final TextEditingController controller;
  final String? error;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmit;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return TextField(
      controller: controller,
      onChanged: onChanged,
      onSubmitted: (_) => onSubmit(),
      keyboardType: TextInputType.emailAddress,
      textInputAction: TextInputAction.search,
      autocorrect: false,
      enableSuggestions: false,
      autofillHints: const [AutofillHints.email],
      decoration: InputDecoration(
        hintText: 'nom@domaine.com',
        errorText: error,
        errorMaxLines: 2,
        helperText: 'Recherche exacte : saisissez l\'adresse complète.',
        prefixIcon: IconButton(
          onPressed: onSubmit,
          tooltip: 'Rechercher',
          icon: Icon(Icons.search, color: colors.primary),
        ),
        suffixIcon: ValueListenableBuilder(
          valueListenable: controller,
          builder: (context, value, _) => value.text.isEmpty
              ? const SizedBox.shrink()
              : IconButton(onPressed: onClear, tooltip: 'Effacer', icon: const Icon(Icons.close)),
        ),
      ),
    );
  }
}

/// The found user, with the one action their relation allows.
class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required this.user,
    required this.isActing,
    required this.onSend,
    required this.onAccept,
    required this.onShowMap,
  });

  final FoundUser user;
  final bool isActing;
  final VoidCallback onSend;
  final VoidCallback onAccept;
  final VoidCallback onShowMap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isFriend = user.relation == Relation.friend;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PersonRow(
              name: user.name,
              avatarUrl: user.avatar,
              detail: user.email,
              trailing: isFriend ? _Badge(label: 'Ami', color: theme.colorScheme.primary) : null,
            ),
            const SizedBox(height: 16),
            _action(theme),
          ],
        ),
      ),
    );
  }

  Widget _action(ThemeData theme) => switch (user.relation) {
        Relation.none => FilledButton.icon(
            onPressed: isActing ? null : onSend,
            icon: const Icon(Icons.send_outlined),
            label: const Text('Envoyer une demande'),
          ),
        Relation.inviteReceived => FilledButton(
            onPressed: isActing ? null : onAccept,
            child: const Text('Accepter sa demande'),
          ),
        Relation.friend => FilledButton.tonal(
            onPressed: onShowMap,
            style: FilledButton.styleFrom(
              backgroundColor: theme.colorScheme.surfaceContainerHigh,
              foregroundColor: theme.colorScheme.onSurface,
            ),
            child: const Text('Voir sur la carte'),
          ),
        Relation.inviteSent => const FilledButton.tonal(onPressed: null, child: Text('Demande envoyée, en attente')),
      };
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
      child: Text(label, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color)),
    );
  }
}

/// Why a friend may not be found.
class _Hint extends StatelessWidget {
  const _Hint();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outline),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Votre ami doit s\'être connecté une première fois à kaquiz pour apparaître ici.',
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}
