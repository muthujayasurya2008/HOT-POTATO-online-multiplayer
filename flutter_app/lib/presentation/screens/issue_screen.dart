import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/app_controller.dart';
import '../../domain/models/room_models.dart';
import '../widgets/app_icons.dart';
import '../widgets/ui_components.dart';

class IssueScreen extends StatelessWidget {
  const IssueScreen({super.key, required this.ctrl});

  final AppController ctrl;

  @override
  Widget build(BuildContext context) {
    final issue = ctrl.issue;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          eyebrow: 'Connection / Attention',
          heading: issue.heading,
          description: issue.detail,
        ),
        const SizedBox(height: 18),
        const PanelCard(
          padding: EdgeInsets.all(34),
          child: Center(
            child: AppIcon('shield', size: 58, color: AppColors.hot),
          ),
        ),
        const SizedBox(height: 18),
        HotButton(
          label: ctrl.issueBack == AppScreen.home
              ? 'Return Home'
              : 'Back to Connection',
          icon: 'arrow',
          onPressed: () => ctrl.go(ctrl.issueBack),
        ),
        const SizedBox(height: 10),
        HotButton(
          label: 'Join Another Room',
          variant: HotButtonVariant.secondary,
          onPressed: ctrl.openJoin,
        ),
      ],
    );
  }
}
