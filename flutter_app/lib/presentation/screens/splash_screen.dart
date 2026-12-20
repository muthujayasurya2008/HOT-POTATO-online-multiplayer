import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/app_controller.dart';
import '../../domain/models/room_models.dart';
import '../widgets/bomb_art.dart';
import '../widgets/ui_components.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key, required this.ctrl});

  final AppController ctrl;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        minHeight: MediaQuery.of(context).size.height * 0.65,
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const BombArt(width: 340),
          RichText(
            textAlign: TextAlign.center,
            text: TextSpan(
              style: AppTypography.display(size: 68, height: 0.96),
              children: const [
                TextSpan(text: 'HOT '),
                TextSpan(
                  text: 'POTATO',
                  style: TextStyle(color: AppColors.hot),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            "PASS IT BEFORE IT'S TOO LATE!",
            textAlign: TextAlign.center,
            style: AppTypography.label(color: AppColors.muted),
          ),
          const SizedBox(height: 24),
          HotButton(
            label: 'Continue',
            expand: false,
            onPressed: () => ctrl.go(
              ctrl.isAuthenticated ? AppScreen.home : AppScreen.login,
            ),
          ),
        ],
      ),
    );
  }
}
