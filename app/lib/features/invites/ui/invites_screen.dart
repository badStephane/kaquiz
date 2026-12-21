import 'package:material_ui/material_ui.dart';

import '../../../core/format/invite_time.dart';
import '../../../core/widgets/user_avatar.dart';
import '../data/invites_controller.dart';
import '../models/invite.dart';
import 'invite_feedback.dart';

/// The Demandes tab: requests received, to accept or decline, and requests
/// sent, waiting for an answer.
class InvitesScreen extends StatefulWidget {
  const InvitesScreen({super.key, required this.controller, required this.onAddFriend, required this.bottomInset});

  final InvitesController controller;

  /// Opens the Ajouter tab.
  final VoidCallback onAddFriend;

  /// Room left for the floating tab bar.
  final double bottomInset;

  @override
  State<InvitesScreen> createState() => _InvitesScreenState();
}

class _InvitesScreenState extends State<InvitesScreen> {
  bool _isShowingSent = false;

  InvitesController get _controller => widget.controller;

  Future<void> _answer(IncomingInvite invite, {required bool accept}) async {
    final name = invite.sender.name;
    final outcome = accept ? await _controller.accept(invite.sender.id) : await _controller.decline(invite.sender.id);
    if (!mounted) return;
    final message = switch (outcome) {
      InviteOutcome.done when accept => 'Vous êtes maintenant ami avec $name',
      InviteOutcome.done => 'Demande de $name refusée',
      _ => messageFor(outcome),
    };
    if (message != null) showInviteSnack(context, message, isSuccess: outcome == InviteOutcome.done);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
              child: Text('Demandes', style: theme.textTheme.headlineLarge),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _Segments(
                received: _controller.incoming.length,
                sent: _controller.outgoing.length,
                isShowingSent: _isShowingSent,
                onChanged: (showSent) => setState(() => _isShowingSent = showSent),
              ),
            ),
            const SizedBox(height: 16),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    final padding = EdgeInsets.fromLTRB(20, 0, 20, widget.bottomInset + 16);
    return switch (_controller.status) {
      InvitesStatus.loading => const Center(child: CircularProgressIndicator(semanticsLabel: 'Chargement des demandes')),
      InvitesStatus.failed => InviteMessage(
          title: 'Impossible de charger vos demandes',
          detail: 'Le serveur ne répond pas. Réessayez dans un instant.',
          action: FilledButton(onPressed: _controller.retry, child: const Text('Réessayer')),
          padding: padding,
        ),
      InvitesStatus.ready => RefreshIndicator(
          onRefresh: _controller.refresh,
          child: _isShowingSent ? _sentList(padding) : _receivedList(padding),
        ),
    };
  }

  Widget _receivedList(EdgeInsets padding) {
    final invites = _controller.incoming;
    if (invites.isEmpty) {
      return _scrollable(padding, const InviteMessage(
        title: 'Aucune demande reçue',
        detail: 'Quand quelqu\'un vous ajoute avec votre email, sa demande apparaît ici.',
      ));
    }
    final now = DateTime.now();
    return ListView.separated(
      padding: padding,
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: invites.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, i) => _ReceivedCard(
        invite: invites[i],
        when: 'Reçue ${whenSent(invites[i].createdAt, now)}',
        isBusy: _controller.isBusy(invites[i].sender.id),
        onAccept: () => _answer(invites[i], accept: true),
        onDecline: () => _answer(invites[i], accept: false),
      ),
    );
  }

  Widget _sentList(EdgeInsets padding) {
    final invites = _controller.outgoing;
    if (invites.isEmpty) {
      return _scrollable(padding, InviteMessage(
        title: 'Aucune demande envoyée',
        detail: 'Cherchez un ami par son adresse email pour lui envoyer une demande.',
        action: FilledButton(onPressed: widget.onAddFriend, child: const Text('Ajouter un ami')),
      ));
    }
    final now = DateTime.now();
    return ListView.separated(
      padding: padding,
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: invites.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, i) => _SentCard(
        invite: invites[i],
        when: 'Envoyée ${whenSent(invites[i].createdAt, now)}',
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

/// "Reçues · 2 | Envoyées · 1".
class _Segments extends StatelessWidget {
  const _Segments({required this.received, required this.sent, required this.isShowingSent, required this.onChanged});

  final int received;
  final int sent;
  final bool isShowingSent;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: colors.surfaceContainerHigh, borderRadius: BorderRadius.circular(18)),
      child: Row(
        children: [
          _Segment(label: 'Reçues · $received', isSelected: !isShowingSent, onTap: () => onChanged(false)),
          _Segment(label: 'Envoyées · $sent', isSelected: isShowingSent, onTap: () => onChanged(true)),
        ],
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({required this.label, required this.isSelected, required this.onTap});

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Semantics(
        button: true,
        selected: isSelected,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isSelected ? theme.colorScheme.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              label,
              style: theme.textTheme.titleSmall?.copyWith(
                color: isSelected ? theme.colorScheme.onSurface : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReceivedCard extends StatelessWidget {
  const _ReceivedCard({
    required this.invite,
    required this.when,
    required this.isBusy,
    required this.onAccept,
    required this.onDecline,
  });

  final IncomingInvite invite;
  final String when;
  final bool isBusy;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final name = invite.sender.name;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PersonRow(name: name, avatarUrl: invite.sender.avatar, detail: when),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: isBusy ? null : onAccept,
                    child: Text('Accepter', semanticsLabel: 'Accepter la demande de $name'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    onPressed: isBusy ? null : onDecline,
                    child: Text('Refuser', semanticsLabel: 'Refuser la demande de $name'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SentCard extends StatelessWidget {
  const _SentCard({required this.invite, required this.when});

  final OutgoingInvite invite;
  final String when;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: PersonRow(
          name: invite.recipient.name,
          avatarUrl: invite.recipient.avatar,
          detail: when,
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text('En attente', style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ),
        ),
      ),
    );
  }
}

/// An avatar, a name and a line below it.
class PersonRow extends StatelessWidget {
  const PersonRow({super.key, required this.name, required this.avatarUrl, required this.detail, this.trailing});

  final String name;
  final String avatarUrl;
  final String detail;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        UserAvatar(name: name, avatarUrl: avatarUrl),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name.isEmpty ? 'Sans nom' : name, style: theme.textTheme.titleMedium, overflow: TextOverflow.ellipsis),
              Text(
                detail,
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}
