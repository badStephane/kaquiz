import 'package:material_ui/material_ui.dart';

import '../../../core/api/action_outcome.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/person_row.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../location/location_heartbeat.dart';
import '../data/friends_controller.dart';
import '../models/friend.dart';
import 'friend_status.dart';

/// The Amis tab: every friend with when they were last seen and how far
/// they are, a filter by name, and a way to remove one.
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({
    super.key,
    required this.controller,
    required this.heartbeat,
    required this.onAddFriend,
    required this.onShowOnMap,
    required this.bottomInset,
  });

  final FriendsController controller;

  /// The user's own position, for the distances.
  final LocationHeartbeat heartbeat;
  final VoidCallback onAddFriend;
  final ValueChanged<Friend> onShowOnMap;
  final double bottomInset;

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final _filter = TextEditingController();

  FriendsController get _controller => widget.controller;

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  void _open(Friend friend) {
    if (friend.location == null) {
      showAppSnack(context, '${_nameOf(friend)} n\'a pas encore partagé sa position.');
      return;
    }
    widget.onShowOnMap(friend);
  }

  Future<void> _confirmRemove(Friend friend) async {
    final isConfirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _RemoveSheet(friend: friend),
    );
    if (isConfirmed != true || !mounted) return;
    final outcome = await _controller.remove(friend.id);
    if (!mounted) return;
    final message = switch (outcome) {
      ActionOutcome.done || ActionOutcome.gone => '${_nameOf(friend)} ne fait plus partie de vos amis',
      ActionOutcome.offline => 'Impossible de joindre le serveur. Vérifiez votre connexion.',
      ActionOutcome.failed => 'Le retrait a échoué. Réessayez.',
      ActionOutcome.sessionExpired => null,
    };
    if (message != null) showAppSnack(context, message, isSuccess: outcome == ActionOutcome.done);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: Listenable.merge([_controller, widget.heartbeat, _filter]),
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(count: _controller.friends.length, isReady: _controller.status == FriendsStatus.ready, onAdd: widget.onAddFriend),
            if (_controller.friends.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: TextField(
                  controller: _filter,
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(hintText: 'Filtrer par nom', prefixIcon: Icon(Icons.search)),
                ),
              ),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    final padding = EdgeInsets.fromLTRB(20, 0, 20, widget.bottomInset + 16);
    return switch (_controller.status) {
      FriendsStatus.loading => _Skeletons(padding: padding),
      FriendsStatus.failed => StateMessage(
          title: 'Impossible de charger vos amis',
          detail: 'Le serveur ne répond pas. Réessayez dans un instant.',
          action: FilledButton(onPressed: _controller.retry, child: const Text('Réessayer')),
          padding: padding,
        ),
      FriendsStatus.ready => RefreshIndicator(onRefresh: _controller.refresh, child: _list(padding)),
    };
  }

  Widget _list(EdgeInsets padding) {
    final friends = _controller.friends;
    final query = _fold(_filter.text.trim());
    final shown = query.isEmpty ? friends : friends.where((f) => _fold(f.name).contains(query)).toList();
    if (friends.isEmpty) {
      return _scrollable(padding, StateMessage(
        title: 'Pas encore d\'amis',
        detail: 'Ajoutez un ami avec son adresse email. Dès qu\'il accepte, vous vous voyez sur la carte.',
        action: FilledButton(onPressed: widget.onAddFriend, child: const Text('Ajouter un ami')),
      ));
    }
    if (shown.isEmpty) {
      return _scrollable(padding, StateMessage(
        title: 'Aucun résultat',
        detail: 'Aucun ami ne correspond à « ${_filter.text.trim()} ».',
      ));
    }
    final me = widget.heartbeat.position;
    final now = widget.heartbeat.now();
    return ListView.separated(
      padding: padding,
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: shown.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, i) => i == shown.length
          ? const _TapHint()
          : _FriendCard(
              friend: shown[i],
              status: friendStatus(shown[i], me: me, now: now),
              isRemoving: _controller.isRemoving(shown[i].id),
              onTap: () => _open(shown[i]),
              onRemove: () => _confirmRemove(shown[i]),
            ),
    );
  }

  /// Keeps pull-to-refresh working on an empty list.
  Widget _scrollable(EdgeInsets padding, Widget child) => ListView(
        padding: padding,
        physics: const AlwaysScrollableScrollPhysics(),
        children: [const SizedBox(height: 48), child],
      );
}

String _nameOf(Friend friend) => friend.name.isEmpty ? 'Cet ami' : friend.name;

const _accents = {
  'à': 'a', 'â': 'a', 'ä': 'a', 'á': 'a', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', //
  'î': 'i', 'ï': 'i', 'í': 'i', 'ô': 'o', 'ö': 'o', 'ó': 'o', 'ù': 'u', 'û': 'u', //
  'ü': 'u', 'ú': 'u', 'ç': 'c', 'ñ': 'n', 'ÿ': 'y',
};

/// Lower case without accents, so "lea" finds "Léa".
String _fold(String text) => text.toLowerCase().split('').map((c) => _accents[c] ?? c).join();

class _Header extends StatelessWidget {
  const _Header({required this.count, required this.isReady, required this.onAdd});

  final int count;
  final bool isReady;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text('Amis', style: theme.textTheme.headlineLarge),
          if (isReady && count > 0) ...[
            const SizedBox(width: 8),
            Text(
              '$count',
              semanticsLabel: count == 1 ? '1 ami' : '$count amis',
              style: theme.textTheme.titleLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
          const Spacer(),
          FilledButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add),
            label: const Text('Ajouter'),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 48),
              backgroundColor: isDark ? AppColors.darkSurfaceHigh : AppColors.ink,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _FriendCard extends StatelessWidget {
  const _FriendCard({
    required this.friend,
    required this.status,
    required this.isRemoving,
    required this.onTap,
    required this.onRemove,
  });

  final Friend friend;
  final String status;
  final bool isRemoving;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: PersonRow(
            name: friend.name,
            avatarUrl: friend.avatar,
            detail: status,
            trailing: isRemoving
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: 'Retrait en cours'),
                    ),
                  )
                : IconButton(
                    onPressed: onRemove,
                    tooltip: 'Retirer ${_nameOf(friend)}',
                    icon: const Icon(Icons.delete_outline),
                  ),
          ),
        ),
      ),
    );
  }
}

class _TapHint extends StatelessWidget {
  const _TapHint();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text(
        'Touchez un ami pour le voir sur la carte.',
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
    );
  }
}

/// Grey rows while the first `GET /friends` runs.
class _Skeletons extends StatelessWidget {
  const _Skeletons({required this.padding});

  static const _rows = 3;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final grey = Theme.of(context).colorScheme.surfaceContainerHigh;
    Widget bar(double width) => Container(
          width: width,
          height: 14,
          decoration: BoxDecoration(color: grey, borderRadius: BorderRadius.circular(7)),
        );
    return Semantics(
      label: 'Chargement des amis',
      child: ListView.separated(
        padding: padding,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: _rows,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, i) => Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(width: 52, height: 52, decoration: BoxDecoration(color: grey, shape: BoxShape.circle)),
                const SizedBox(width: 14),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [bar(140.0 + 30 * (i % 2)), const SizedBox(height: 8), bar(90)],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Retirer Awa Diop ?": answers true to remove.
class _RemoveSheet extends StatelessWidget {
  const _RemoveSheet({required this.friend});

  final Friend friend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: UserAvatar(name: friend.name, avatarUrl: friend.avatar, size: 64)),
            const SizedBox(height: 16),
            Text('Retirer ${_nameOf(friend)} ?', textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
            const SizedBox(height: 12),
            Text(
              'Vous ne verrez plus sa position, et cette personne ne verra plus la vôtre. '
              'Pour la revoir, il faudra renvoyer une demande.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.error,
                foregroundColor: theme.colorScheme.onError,
              ),
              child: const Text('Retirer'),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => Navigator.pop(context, false),
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.surfaceContainerHigh,
                foregroundColor: theme.colorScheme.onSurface,
              ),
              child: const Text('Annuler'),
            ),
          ],
        ),
      ),
    );
  }
}
