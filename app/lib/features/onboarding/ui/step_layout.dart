import 'package:material_ui/material_ui.dart';

/// The frame of an onboarding step: the "ÉTAPE n SUR m" label, the
/// [content] at the top and the [actions] at the bottom. It scrolls when
/// the screen is too short.
class OnboardingStepLayout extends StatelessWidget {
  const OnboardingStepLayout({
    super.key,
    required this.step,
    required this.stepCount,
    required this.content,
    required this.actions,
  });

  static const _padding = EdgeInsets.fromLTRB(24, 24, 24, 8);

  final int step;
  final int stepCount;
  final List<Widget> content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: _padding,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight - _padding.vertical),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'ÉTAPE $step SUR $stepCount',
                      semanticsLabel: 'Étape $step sur $stepCount',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...content,
                    const Spacer(),
                    const SizedBox(height: 16),
                    ...actions,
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
