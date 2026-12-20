import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/app_controller.dart';

class CountdownScreen extends StatelessWidget {
  const CountdownScreen({super.key, required this.ctrl});

  final AppController ctrl;

  @override
  Widget build(BuildContext context) {
    final count = ctrl.countdownSeconds;
    final label = count > 0 ? '$count' : 'GO!';
    final mode = ctrl.liveModeInfo;

    return Container(
      constraints: BoxConstraints(
        minHeight: MediaQuery.of(context).size.height * 0.62,
      ),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFF663140)),
        gradient: const RadialGradient(
          center: Alignment.center,
          radius: 0.9,
          colors: [Color(0xFF56142A), Color(0xFF14101B)],
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '${mode.name.toUpperCase()} / GET READY',
            textAlign: TextAlign.center,
            style: AppTypography.label(color: AppColors.hot),
          ),
          const SizedBox(height: 16),
          AnimatedSwitcher(
            duration: Duration(milliseconds: ctrl.prefs.animation ? 260 : 0),
            transitionBuilder: (child, anim) => ScaleTransition(
              scale: Tween<double>(begin: 0.72, end: 1.0).animate(
                CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
              ),
              child: FadeTransition(opacity: anim, child: child),
            ),
            child: Text(
              label,
              key: ValueKey(label),
              style: AppTypography.display(
                size: 148,
                color: const Color(0xFFFFE5E9),
                height: 0.95,
              ).copyWith(
                shadows: const [
                  Shadow(color: AppColors.hotGlow, blurRadius: 28),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            "Pass it before it's too late.",
            style: AppTypography.body(size: 15, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}
