import 'package:material_ui/material_ui.dart';

import '../data/auth_controller.dart';
import '../data/auth_failure.dart';

/// The message shown under the button after a failed sign-in.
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

  final AuthController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                final isSigningIn = controller.status == AuthStatus.signingIn;
                final failure = controller.failure;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Kaquiz', style: theme.textTheme.headlineLarge),
                    const SizedBox(height: 8),
                    Text(
                      'Retrouvez vos amis sur la carte.',
                      style: theme.textTheme.bodyLarge,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 32),
                    FilledButton.icon(
                      onPressed: isSigningIn ? null : controller.signIn,
                      icon: isSigningIn
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.login),
                      label: const Text('Continuer avec Google'),
                    ),
                    if (failure != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        signInFailureMessage(failure),
                        style: TextStyle(color: theme.colorScheme.error),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
