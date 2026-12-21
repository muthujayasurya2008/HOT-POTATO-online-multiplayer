import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/app_controller.dart';
import '../../domain/models/room_models.dart';
import 'screens/auth_screens.dart';
import 'screens/connect_screen.dart';
import 'screens/countdown_screen.dart';
import 'screens/create_room_screen.dart';
import 'screens/game_screen.dart';
import 'screens/history_screen.dart';
import 'screens/home_screen.dart';
import 'screens/info_screens.dart';
import 'screens/issue_screen.dart';
import 'screens/join_room_screen.dart';
import 'screens/lobby_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/result_screen.dart';
import 'screens/room_created_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/splash_screen.dart';
import 'widgets/app_icons.dart';
import 'widgets/double_bomb_challenge_overlay.dart';
import 'widgets/result_announcements.dart';
import 'widgets/ui_components.dart';

class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.ctrl});

  final AppController ctrl;

  Widget _buildBody() {
    switch (ctrl.screen) {
      case AppScreen.splash:
        return SplashScreen(ctrl: ctrl);
      case AppScreen.login:
      case AppScreen.register:
      case AppScreen.forgot:
      case AppScreen.password:
        return AuthScreen(ctrl: ctrl);
      case AppScreen.home:
        return HomeScreen(ctrl: ctrl);
      case AppScreen.create:
        return CreateRoomScreen(ctrl: ctrl);
      case AppScreen.created:
        return RoomCreatedScreen(ctrl: ctrl);
      case AppScreen.join:
        return JoinRoomScreen(ctrl: ctrl);
      case AppScreen.lobby:
        return LobbyScreen(ctrl: ctrl);
      case AppScreen.countdown:
        return CountdownScreen(ctrl: ctrl);
      case AppScreen.game:
        return GameScreen(ctrl: ctrl);
      case AppScreen.result:
        return ResultScreen(ctrl: ctrl);
      case AppScreen.profile:
        return ProfileScreen(ctrl: ctrl);
      case AppScreen.history:
        return HistoryScreen(ctrl: ctrl);
      case AppScreen.settings:
        return SettingsScreen(ctrl: ctrl);
      case AppScreen.connect:
        return ConnectScreen(ctrl: ctrl);
      case AppScreen.issue:
        return IssueScreen(ctrl: ctrl);
      case AppScreen.help:
      case AppScreen.rules:
      case AppScreen.about:
        return InfoScreen(ctrl: ctrl);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screen = ctrl.screen;
    final resultData = ctrl.room?.lastResult;
    final activeAnnouncement =
        screen == AppScreen.result && resultData != null
            ? ctrl.announcementStage
            : ResultAnnouncementStage.none;
    final wide = screen == AppScreen.home || screen == AppScreen.splash;
    final showBack = !wide &&
        screen != AppScreen.countdown &&
        screen != AppScreen.game &&
        screen != AppScreen.result;
    final playing = ctrl.isPlaying;
    final showHeaderPill = MediaQuery.of(context).size.width >= 560 && !playing;

    return PopScope(
      canPop: screen == AppScreen.home || screen == AppScreen.login,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          if (activeAnnouncement != ResultAnnouncementStage.none) {
            ctrl.advanceAnnouncement();
          } else if (playing) {
            ctrl.leaveRoom(fromLiveMatch: true);
          } else {
            ctrl.goBack();
          }
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.ink,
        body: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  // Persistent header matching src/App.tsx
                  Container(
                    height: 70,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: const BoxDecoration(
                      color: AppColors.headerBg,
                      border: Border(bottom: BorderSide(color: AppColors.line)),
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1152),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            BrandMark(
                              onTap: () {
                                if (playing) {
                                  ctrl.leaveRoom(fromLiveMatch: true);
                                } else {
                                  ctrl.go(AppScreen.home);
                                }
                              },
                            ),
                            if (!playing)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (showHeaderPill) ...[
                                    InkWell(
                                      onTap: () => ctrl.openConnect(screen),
                                      borderRadius: BorderRadius.circular(12),
                                      child: Container(
                                        height: 44,
                                        padding: const EdgeInsets.symmetric(horizontal: 12),
                                        decoration: BoxDecoration(
                                          color: AppColors.connPillBg,
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(
                                            color: AppColors.connPillBorder,
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            AppIcon(
                                              'bluetooth',
                                              size: 16,
                                              color: ctrl.isConnected
                                                  ? AppColors.mint
                                                  : AppColors.orangeWarn,
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              ctrl.isConnected ? 'Server Live' : 'Offline',
                                              style: AppTypography.body(
                                                size: 13,
                                                weight: FontWeight.w700,
                                                color: ctrl.isConnected
                                                    ? AppColors.mint
                                                    : AppColors.orangeWarn,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  HotIconButton(
                                    icon: 'settings',
                                    tooltip: 'Settings',
                                    onPressed: () => ctrl.openSettings(screen),
                                  ),
                                  const SizedBox(width: 8),
                                  HotIconButton(
                                    icon: 'user',
                                    tooltip: 'Profile',
                                    backgroundColor: AppColors.profileBtnBg,
                                    borderColor: AppColors.profileBtnBorder,
                                    iconColor: AppColors.hotSoft,
                                    onPressed: () => ctrl.go(AppScreen.profile),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // Scrollable page content
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 22, 16, 32),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: wide ? 1152 : 688,
                          ),
                          child: AnimatedSwitcher(
                            duration: Duration(
                              milliseconds: ctrl.prefs.animation ? 220 : 0,
                            ),
                            child: Column(
                              key: ValueKey(screen),
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (showBack) ...[
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: HotButton(
                                      label: 'Back',
                                      icon: 'back',
                                      variant: HotButtonVariant.quiet,
                                      expand: false,
                                      onPressed: ctrl.goBack,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                ],
                                _buildBody(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Home footer
                  if (screen == AppScreen.home)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      decoration: const BoxDecoration(
                        border: Border(top: BorderSide(color: AppColors.line)),
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1152),
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            spacing: 12,
                            runSpacing: 4,
                            children: [
                              Text(
                                'HOT POTATO / Real-time party game',
                                style: AppTypography.body(size: 13, color: AppColors.muted),
                              ),
                              Text(
                                ctrl.isConnected
                                    ? 'Server connected · Live multiplayer'
                                    : 'Server offline · Configure in Settings',
                                style: AppTypography.body(size: 13, color: AppColors.muted),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),

              // Synchronized Double Bomb mini-game challenge overlay (when active)
              if (ctrl.activeChallenge != null && ctrl.room != null)
                Positioned.fill(
                  child: DoubleBombChallengeOverlay(
                    challenge: ctrl.activeChallenge!,
                    players: ctrl.room!.players,
                    viewerId: ctrl.user?.id ?? '',
                    serverClockOffsetMs: ctrl.serverClockOffsetMs,
                    onAction: ctrl.submitChallengeAction,
                    onDismiss: ctrl.dismissChallenge,
                  ),
                ),

              // Full-screen post-explosion / post-voting announcements
              if (activeAnnouncement != ResultAnnouncementStage.none &&
                  resultData != null)
                Positioned.fill(
                  child: AnimatedSwitcher(
                    duration: Duration(
                      milliseconds: ctrl.prefs.animation ? 280 : 0,
                    ),
                    child: activeAnnouncement ==
                            ResultAnnouncementStage.candidateReveal
                        ? CandidateRevealOverlay(
                            key: ValueKey('candidates_${resultData.matchId}'),
                            result: resultData,
                            animate: ctrl.prefs.animation,
                            onContinue: ctrl.advanceAnnouncement,
                          )
                        : DareGiverAnnouncementOverlay(
                            key: ValueKey('dare_${resultData.matchId}'),
                            result: resultData,
                            animate: ctrl.prefs.animation,
                            onContinue: ctrl.advanceAnnouncement,
                          ),
                  ),
                ),

              // Toast notice banner
              if (ctrl.notice.isNotEmpty)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 16,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 448),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: AppColors.noticeBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.noticeBorder),
                          boxShadow: const [
                            BoxShadow(
                              color: Colors.black54,
                              blurRadius: 20,
                              offset: Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Text(
                          ctrl.notice,
                          style: AppTypography.body(size: 14, color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
