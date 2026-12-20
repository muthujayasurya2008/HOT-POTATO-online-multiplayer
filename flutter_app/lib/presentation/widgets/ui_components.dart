import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../domain/models/game_mode.dart';
import '../../domain/models/room_models.dart';
import 'app_icons.dart';

Color parseHexColor(String hex, [Color fallback = AppColors.hot]) {
  try {
    final cleaned = hex.replaceAll('#', '').trim();
    if (cleaned.length == 6) {
      return Color(int.parse('FF$cleaned', radix: 16));
    }
    if (cleaned.length == 8) {
      return Color(int.parse(cleaned, radix: 16));
    }
  } catch (_) {}
  return fallback;
}

class PanelCard extends StatelessWidget {
  const PanelCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.borderColor = AppColors.line,
    this.backgroundColor = AppColors.surface,
    this.radius = 20,
    this.gradient,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color borderColor;
  final Color backgroundColor;
  final double radius;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: gradient == null ? backgroundColor : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor),
      ),
      child: child,
    );
  }
}

enum HotButtonVariant { primary, secondary, quiet }

class HotButton extends StatelessWidget {
  const HotButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.variant = HotButtonVariant.primary,
    this.expand = true,
  });

  final String label;
  final String? icon;
  final VoidCallback? onPressed;
  final HotButtonVariant variant;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null;
    Color bg;
    Color fg;
    Color border;

    switch (variant) {
      case HotButtonVariant.primary:
        bg = AppColors.hot;
        fg = AppColors.ink;
        border = AppColors.hot;
      case HotButtonVariant.secondary:
        bg = AppColors.raised;
        fg = Colors.white;
        border = AppColors.line;
      case HotButtonVariant.quiet:
        bg = Colors.transparent;
        fg = AppColors.muted;
        border = Colors.transparent;
    }

    final child = AnimatedOpacity(
      duration: const Duration(milliseconds: 140),
      opacity: disabled ? 0.5 : 1,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: border),
            ),
            child: Row(
              mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  AppIcon(icon!, size: 19, color: fg),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: AppTypography.body(
                      size: 14,
                      weight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return expand ? SizedBox(width: double.infinity, child: child) : child;
  }
}

class HotIconButton extends StatelessWidget {
  const HotIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.backgroundColor = AppColors.surface,
    this.borderColor = AppColors.line,
    this.iconColor = AppColors.muted,
  });

  final String icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Color backgroundColor;
  final Color borderColor;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: Center(child: AppIcon(icon, size: 20, color: iconColor)),
          ),
        ),
      ),
    );
  }
}

class StatusDot extends StatelessWidget {
  const StatusDot({
    super.key,
    required this.ok,
    required this.text,
  });

  final bool ok;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = ok ? AppColors.mint : AppColors.orangeWarn;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: color.withValues(alpha: 0.7), blurRadius: 8)],
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            text,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.body(size: 13, weight: FontWeight.w500, color: color),
          ),
        ),
      ],
    );
  }
}

class BrandMark extends StatelessWidget {
  const BrandMark({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.hot,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Center(
                child: AppIcon('bomb', size: 22, color: AppColors.ink),
              ),
            ),
            const SizedBox(width: 10),
            RichText(
              text: TextSpan(
                style: AppTypography.display(size: 28, letterSpacing: 0.7),
                children: const [
                  TextSpan(text: 'HOT'),
                  TextSpan(
                    text: ' POTATO',
                    style: TextStyle(color: AppColors.hot),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ModeIconBox extends StatelessWidget {
  const ModeIconBox({super.key, required this.mode});

  final GameModeInfo mode;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: mode.rgbColor.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: mode.rgbColor.withValues(alpha: 0.24)),
      ),
      child: Center(
        child: AppIcon(mode.iconName, size: 22, color: mode.color),
      ),
    );
  }
}

class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar({
    super.key,
    required this.name,
    required this.hexColor,
    this.size = 40,
  });

  final String name;
  final String hexColor;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = parseHexColor(hexColor);
    final initial = name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : '?';
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.withValues(alpha: 0.31)),
      ),
      child: Center(
        child: Text(
          initial,
          style: AppTypography.body(size: size * 0.42, weight: FontWeight.w700, color: c),
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle({
    super.key,
    required this.eyebrow,
    required this.heading,
    this.description,
  });

  final String eyebrow;
  final String heading;
  final String? description;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(eyebrow.toUpperCase(), style: AppTypography.label(color: AppColors.hot)),
        const SizedBox(height: 4),
        Text(
          heading.toUpperCase(),
          style: AppTypography.display(size: 46, height: 0.96),
        ),
        if (description != null && description!.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            description!,
            style: AppTypography.body(size: 15, color: AppColors.muted),
          ),
        ],
      ],
    );
  }
}

class RoomCodeCard extends StatelessWidget {
  const RoomCodeCard({
    super.key,
    required this.room,
    required this.onCopy,
    required this.onShare,
  });

  final RoomState room;
  final VoidCallback onCopy;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final mode = GameModeInfo.byId(room.setup.mode);
    final hostName = room.playerById(room.hostUserId)?.name ?? 'Host';

    return PanelCard(
      padding: const EdgeInsets.all(22),
      child: Column(
        children: [
          Text('ROOM CODE', style: AppTypography.label(color: AppColors.muted)),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              room.code,
              style: AppTypography.display(
                size: 72,
                color: AppColors.hot,
                letterSpacing: 10,
                height: 1.0,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              HotButton(
                label: 'Copy code',
                icon: 'copy',
                variant: HotButtonVariant.secondary,
                expand: false,
                onPressed: onCopy,
              ),
              HotButton(
                label: 'Share invite',
                icon: 'share',
                variant: HotButtonVariant.secondary,
                expand: false,
                onPressed: onShare,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.only(top: 14),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.line)),
            ),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 14,
              runSpacing: 6,
              children: [
                Text(
                  mode.name,
                  style: AppTypography.body(size: 13, color: mode.color, weight: FontWeight.w600),
                ),
                Text(
                  formatDurationLabel(room.setup.duration),
                  style: AppTypography.body(size: 13, color: AppColors.muted),
                ),
                Text(
                  'Host: $hostName',
                  style: AppTypography.body(size: 13, color: AppColors.muted),
                ),
                Text(
                  room.setup.privacy,
                  style: AppTypography.body(size: 13, color: AppColors.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PlayerGrid extends StatelessWidget {
  const PlayerGrid({
    super.key,
    required this.players,
    required this.viewerId,
    required this.hostId,
    this.onKick,
  });

  final List<RoomPlayer> players;
  final String viewerId;
  final String hostId;
  final void Function(String userId)? onKick;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoCols = constraints.maxWidth >= 460;
        final itemWidth = twoCols ? (constraints.maxWidth - 8) / 2 : constraints.maxWidth;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: players.map((p) {
            final isMe = p.id == viewerId;
            final isHost = p.id == hostId;
            return SizedBox(
              width: itemWidth,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.ink,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.line),
                ),
                child: Row(
                  children: [
                    PlayerAvatar(name: p.name, hexColor: p.color),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${p.name}${isMe ? ' (you)' : ''}',
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.body(size: 14, weight: FontWeight.w700),
                          ),
                          Text(
                            isHost ? 'Host' : (p.connected ? 'Player' : 'Reconnecting…'),
                            style: AppTypography.body(
                              size: 13,
                              color: p.connected ? AppColors.muted : AppColors.orangeWarn,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (onKick != null && !isMe && !isHost)
                      TextButton(
                        onPressed: () => onKick!(p.id),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.hotSoft,
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          minimumSize: Size.zero,
                        ),
                        child: const Text('Remove', style: TextStyle(fontSize: 12)),
                      ),
                    const SizedBox(width: 4),
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: p.connected ? AppColors.mint : AppColors.orange,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}

class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.label,
    required this.controller,
    this.textInputAction = TextInputAction.next,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController controller;
  final TextInputAction textInputAction;
  final VoidCallback? onSubmitted;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _show = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, style: AppTypography.body(size: 14, weight: FontWeight.w700)),
        const SizedBox(height: 8),
        TextField(
          controller: widget.controller,
          obscureText: !_show,
          textInputAction: widget.textInputAction,
          onSubmitted: widget.onSubmitted != null ? (_) => widget.onSubmitted!() : null,
          style: AppTypography.body(size: 16),
          decoration: InputDecoration(
            suffixIcon: IconButton(
              tooltip: _show ? 'Hide ${widget.label}' : 'Show ${widget.label}',
              onPressed: () => setState(() => _show = !_show),
              icon: AppIcon(_show ? 'hidden' : 'eye', size: 20, color: AppColors.muted),
            ),
          ),
        ),
      ],
    );
  }
}

class ToggleSwitchRow extends StatelessWidget {
  const ToggleSwitchRow({
    super.key,
    required this.title,
    required this.description,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String description;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTypography.body(size: 15, weight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(description, style: AppTypography.body(size: 13, color: AppColors.muted)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Switch(
              value: value,
              onChanged: onChanged,
              thumbColor: WidgetStateProperty.resolveWith((states) {
                return states.contains(WidgetState.selected)
                    ? AppColors.ink
                    : Colors.white;
              }),
              trackColor: WidgetStateProperty.resolveWith((states) {
                return states.contains(WidgetState.selected)
                    ? AppColors.hot
                    : AppColors.ink;
              }),
              trackOutlineColor: WidgetStateProperty.resolveWith((states) {
                return states.contains(WidgetState.selected)
                    ? AppColors.hot
                    : AppColors.muted;
              }),
            ),
          ],
        ),
      ),
    );
  }
}
