import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../data/auth_controller.dart';
import '../data/auth_failure.dart';
import '../../legal/ui/legal_notice.dart';
import 'sign_in_map_illustration.dart';

/// The message shown above the button after a failed sign-in.
String signInFailureMessage(AuthFailureReason reason) => switch (reason) {
  AuthFailureReason.network =>
    'Impossible de joindre le serveur. Vérifiez votre connexion et réessayez.',
  AuthFailureReason.invalidGoogleToken =>
    'Google n\'a pas pu confirmer votre identité. Réessayez.',
  AuthFailureReason.emailTaken =>
    'Cette adresse e-mail est déjà liée à un autre compte.',
  AuthFailureReason.googleUnavailable =>
    'Google est momentanément indisponible. Réessayez dans quelques instants.',
  AuthFailureReason.googleMisconfigured =>
    'La connexion Google n\'est pas configurée pour cette version de l\'app.',
  AuthFailureReason.unknown => 'La connexion a échoué. Réessayez.',
};

class SignInScreen extends StatelessWidget {
  const SignInScreen({super.key, required this.controller});

  static const _padding = EdgeInsets.fromLTRB(24, 16, 24, 24);
  static const _logoWidth = 116.0;
  static const _headlineSize = 34.0;

  final AuthController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: _padding,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight - _padding.vertical,
              ),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Semantics(
                        label: 'kaquiz',
                        header: true,
                        child: SvgPicture.asset(
                          isDark
                              ? 'assets/brand/kaquiz-logo-white.svg'
                              : 'assets/brand/kaquiz-horizontal.svg',
                          width: _logoWidth,
                          excludeFromSemantics: true,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    const SignInMapIllustration(),
                    const SizedBox(height: 28),
                    Text(
                      'Voyez où sont vos amis, en un coup d’œil.',
                      style: theme.textTheme.headlineLarge?.copyWith(
                        fontSize: _headlineSize,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Connectez-vous avec votre adresse email Google. '
                      'Seuls les amis que vous acceptez voient votre position.',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    const SizedBox(height: 24),
                    ListenableBuilder(
                      listenable: controller,
                      builder: (context, _) => _SignInAction(
                        isSigningIn: controller.status == AuthStatus.signingIn,
                        failure: controller.failure,
                        onSignIn: controller.signIn,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const LegalNotice(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SignInAction extends StatelessWidget {
  const _SignInAction({
    required this.isSigningIn,
    required this.failure,
    required this.onSignIn,
  });

  final bool isSigningIn;
  final AuthFailureReason? failure;
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final background = isDark ? AppColors.darkSurfaceHigh : AppColors.ink;
    final failure = this.failure;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (failure != null) ...[
          Text(
            signInFailureMessage(failure),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.error,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
        ],
        FilledButton.icon(
          onPressed: isSigningIn ? null : onSignIn,
          style: FilledButton.styleFrom(
            backgroundColor: background,
            foregroundColor: Colors.white,
            disabledBackgroundColor: background.withValues(alpha: 0.7),
            disabledForegroundColor: Colors.white70,
          ),
          icon: isSigningIn
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : _GoogleMark(isDark: isDark),
          label: const Text('Continuer avec Google'),
        ),
      ],
    );
  }
}

/// A plain "G" in a circle: the button's leading mark.
class _GoogleMark extends StatelessWidget {
  const _GoogleMark({required this.isDark});

  static const _size = 26.0;

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: _size,
        height: _size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isDark ? AppColors.ink : Colors.white,
        ),
        child: Text(
          'G',
          style: TextStyle(
            fontFamily: AppTheme.titleFont,
            fontWeight: FontWeight.w700,
            fontSize: 15,
            color: isDark ? Colors.white : AppColors.ink,
          ),
        ),
      ),
    );
  }
}
