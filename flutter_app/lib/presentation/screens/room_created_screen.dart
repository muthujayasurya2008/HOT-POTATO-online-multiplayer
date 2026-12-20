import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/app_controller.dart';
import '../../domain/models/room_models.dart';
import '../widgets/ui_components.dart';

class RoomCreatedScreen extends StatelessWidget {
  const RoomCreatedScreen({super.key, required this.ctrl});

  final AppController ctrl;

  @override
  Widget build(BuildContext context) {
    final room = ctrl.room;
    if (room == null) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle(
          eyebrow: '02 / Room created',
          heading: 'Invite your friends!',
          description: 'Share the code to bring everyone into the lobby.',
        ),
        const SizedBox(height: 20),
        RoomCodeCard(
          room: room,
          onCopy: () {
            Clipboard.setData(ClipboardData(text: room.code));
            ctrl.showNotice('Room code copied.');
          },
          onShare: () {
            Share.share(
              'Join my HOT POTATO game! Room code: ${room.code}',
              subject: 'HOT POTATO Invite',
            );
          },
        ),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: AppColors.hot,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'Waiting for players… (${room.players.length} joined)',
              style: AppTypography.body(size: 14, color: AppColors.muted),
            ),
          ],
        ),
        const SizedBox(height: 18),
        HotButton(
          label: 'Open Waiting Lobby',
          icon: 'arrow',
          onPressed: () => ctrl.go(AppScreen.lobby),
        ),
      ],
    );
  }
}
