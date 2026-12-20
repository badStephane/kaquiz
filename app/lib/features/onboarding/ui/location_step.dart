import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../location/location_service.dart';
import 'step_layout.dart';

/// Onboarding step 1: explains why the app needs the position and asks for
/// it. Skipped when access is already granted; "Plus tard" moves on without.
class LocationStep extends StatefulWidget {
  const LocationStep({super.key, required this.permissions, required this.onNext});

  final LocationPermissions permissions;
  final VoidCallback onNext;

  @override
  State<LocationStep> createState() => _LocationStepState();
}

class _LocationStepState extends State<LocationStep> {
  late final AppLifecycleListener _lifecycle;
  LocationAccess? _access;
  bool _hasAsked = false;
  bool _isBusy = false;
  bool _hasFailed = false;
  bool _hasMovedOn = false;

  @override
  void initState() {
    super.initState();
    // Coming back from the settings may have granted access.
    _lifecycle = AppLifecycleListener(onResume: _check);
    _check();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _check() => _run(widget.permissions.check);

  Future<void> _onPrimary() async {
    final access = _access;
    if (access == LocationAccess.deniedForever || access == LocationAccess.serviceDisabled) {
      await _run(() async {
        await widget.permissions.openSettings(access!);
        return access;
      });
      return;
    }
    _hasAsked = true;
    await _run(widget.permissions.request);
  }

  Future<void> _run(Future<LocationAccess> Function() action) async {
    if (_hasMovedOn) return;
    setState(() {
      _isBusy = true;
      _hasFailed = false;
    });
    try {
      final access = await action();
      if (!mounted) return;
      if (access == LocationAccess.granted) {
        _next();
        return;
      }
      setState(() => _access = access);
    } catch (error, stack) {
      FlutterError.reportError(FlutterErrorDetails(exception: error, stack: stack, library: 'onboarding'));
      if (mounted) setState(() => _hasFailed = true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  void _next() {
    if (_hasMovedOn) return;
    _hasMovedOn = true;
    widget.onNext();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final message = _messageFor(_access);
    return OnboardingStepLayout(
      step: 1,
      stepCount: 2,
      content: [
        const Center(child: _LocationBadge()),
        const SizedBox(height: 28),
        Text('Partagez votre position avec vos amis', style: theme.textTheme.headlineMedium),
        const SizedBox(height: 12),
        Text(
          'Kaquiz a besoin de votre position pour l\'afficher à vos amis et pour vous montrer où ils sont.',
          style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 24),
        const _Point(icon: Icons.schedule, text: 'Envoyée toutes les 5 secondes, uniquement quand l\'app est ouverte.'),
        const _Point(icon: Icons.verified_user_outlined, text: 'Visible seulement par les amis que vous avez acceptés.'),
        const _Point(icon: Icons.my_location, text: 'Choisissez « Position exacte » pour une meilleure précision.'),
      ],
      actions: [
        if (message != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(height: 16),
        ],
        FilledButton(
          onPressed: _isBusy ? null : _onPrimary,
          child: Text(_primaryLabel(_access)),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _next,
          style: TextButton.styleFrom(minimumSize: const Size.fromHeight(AppTheme.buttonHeight)),
          child: const Text('Plus tard'),
        ),
      ],
    );
  }

  String? _messageFor(LocationAccess? access) {
    if (_hasFailed) return 'Impossible de demander la localisation. Réessayez.';
    return switch (access) {
      LocationAccess.deniedForever =>
        'La localisation est refusée pour kaquiz. Autorisez-la dans les réglages de votre téléphone.',
      LocationAccess.serviceDisabled => 'La localisation de votre téléphone est désactivée.',
      LocationAccess.denied when _hasAsked =>
        'Sans votre position, vos amis ne vous verront pas sur la carte. Vous pourrez l\'autoriser plus tard.',
      _ => null,
    };
  }

  static String _primaryLabel(LocationAccess? access) => switch (access) {
        LocationAccess.deniedForever => 'Ouvrir les réglages',
        LocationAccess.serviceDisabled => 'Activer la localisation',
        _ => 'Autoriser la localisation',
      };
}

/// The pin in a blue tile, inside two soft rings.
class _LocationBadge extends StatelessWidget {
  const _LocationBadge();

  static const _outer = 176.0;
  static const _inner = 122.0;
  static const _tile = 88.0;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: _outer,
        height: _outer,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.blue.withValues(alpha: 0.08)),
        child: Container(
          width: _inner,
          height: _inner,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.blue.withValues(alpha: 0.14)),
          child: Container(
            width: _tile,
            height: _tile,
            decoration: BoxDecoration(color: AppColors.blue, borderRadius: BorderRadius.circular(26)),
            child: const Icon(Icons.location_on_outlined, color: Colors.white, size: 36),
          ),
        ),
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: theme.colorScheme.primary),
          const SizedBox(width: 16),
          Expanded(child: Text(text, style: theme.textTheme.bodyLarge)),
        ],
      ),
    );
  }
}
