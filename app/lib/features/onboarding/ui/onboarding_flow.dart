import 'package:material_ui/material_ui.dart';

import '../../location/location_service.dart';
import '../../profile/data/profile_repository.dart';
import 'location_step.dart';
import 'profile_step.dart';

/// The two onboarding steps, shown once after the first sign-in: location
/// permission, then the profile.
class OnboardingFlow extends StatefulWidget {
  const OnboardingFlow({
    super.key,
    required this.permissions,
    required this.profile,
    required this.onDone,
    required this.onSessionExpired,
  });

  final LocationPermissions permissions;
  final ProfileRepository profile;
  final VoidCallback onDone;
  final VoidCallback onSessionExpired;

  @override
  State<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends State<OnboardingFlow> {
  bool _isOnProfile = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: _isOnProfile
          ? ProfileStep(
              key: const ValueKey('profile'),
              profile: widget.profile,
              onDone: widget.onDone,
              onSessionExpired: widget.onSessionExpired,
            )
          : LocationStep(
              key: const ValueKey('location'),
              permissions: widget.permissions,
              onNext: () => setState(() => _isOnProfile = true),
            ),
    );
  }
}
