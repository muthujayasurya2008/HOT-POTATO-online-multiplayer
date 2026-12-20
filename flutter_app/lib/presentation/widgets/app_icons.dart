import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Exact SVG icon paths copied 1:1 from `src/App.tsx` `glyphs`.
class AppIcons {
  const AppIcons._();

  static const Map<String, String> paths = {
    'bomb': 'M14.5 6.5 17 4m-2 4 2 2M17 4l2 2m.5-4v1m3 2h-1M18 14a7 7 0 1 1-14 0 7 7 0 0 1 14 0Z',
    'plus': 'M12 5v14M5 12h14',
    'arrow': 'M4 12h15m-6-6 6 6-6 6',
    'back': 'M20 12H5m6 6-6-6 6-6',
    'chevron': 'm9 6 6 6-6 6',
    'enter': 'M13 5h5a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2h-5m-9-7h11m-4-4 4 4-4 4',
    'settings': 'M10 3h4l.6 2.4 2 .9 2.2-1.2 2.1 2.1-1.2 2.2.9 2L23 12v2l-2.4.6-.9 2 1.2 2.2-2.1 2.1-2.2-1.2-2 .9L14 23h-4l-.6-2.4-2-.9-2.2 1.2-2.1-2.1 1.2-2.2-.9-2L1 14v-2l2.4-.6.9-2-1.2-2.2 2.1-2.1 2.2 1.2 2-.9L10 3Zm5 10a3 3 0 1 1-6 0 3 3 0 0 1 6 0Z',
    'user': 'M16 8a4 4 0 1 1-8 0 4 4 0 0 1 8 0ZM4 21v-2a5 5 0 0 1 5-5h6a5 5 0 0 1 5 5v2',
    'people': 'M15 20v-2a4 4 0 0 0-4-4H7a4 4 0 0 0-4 4v2m10-12a4 4 0 1 1-8 0 4 4 0 0 1 8 0Zm8 12v-2a4 4 0 0 0-3-4m-2-10a4 4 0 0 1 0 8',
    'bluetooth': 'm6 6 12 12-6 4V2l6 4L6 18',
    'eye': 'M2 12s4-6 10-6 10 6 10 6-4 6-10 6-10-6-10-6Zm13 0a3 3 0 1 1-6 0 3 3 0 0 1 6 0Z',
    'hidden': 'm3 3 18 18M9 6a11 11 0 0 1 3-.4c6 0 10 6.4 10 6.4a18 18 0 0 1-3 3.2M6 7.5A17 17 0 0 0 2 12s4 6 10 6a11 11 0 0 0 4-.8',
    'double': 'M8 7 10 4m7 6 2-4M11 8a6 6 0 1 0 2 8m8-1a5 5 0 1 1-10 0 5 5 0 0 1 10 0Z',
    'bolt': 'm13 2-9 12h7l-1 8 10-12h-7l1-8Z',
    'book': 'M12 7v14M3 4h5c2 0 4 1 4 3 0-2 2-3 4-3h5v14h-5c-2 0-4 1-4 3 0-2-2-3-4-3H3V4Z',
    'info': 'M22 12a10 10 0 1 1-20 0 10 10 0 0 1 20 0Zm-10-1v6m0-10v.1',
    'rules': 'M8 3h8l4 4v14H4V3h4Zm0 6h8m-8 4h8m-8 4h5',
    'copy': 'M8 8h12v13H8zM16 4H4v13',
    'share': 'M12 15V3m-4 4 4-4 4 4M5 12v8h14v-8',
    'clock': 'M22 12a10 10 0 1 1-20 0 10 10 0 0 1 20 0Zm-10-5v5l3 2',
    'check': 'm5 12 4 4L19 6',
    'shield': 'm12 2 8 4v5c0 5-4 8-8 11-4-3-8-6-8-11V6l8-4Z',
    'trophy': 'M7 3h10v7a5 5 0 0 1-10 0V3Zm0 2H3v2a4 4 0 0 0 4 4m10-6h4v2a4 4 0 0 1-4 4m-5 4v5m-4 0h8',
  };
}

class AppIcon extends StatelessWidget {
  const AppIcon(
    this.name, {
    super.key,
    this.size = 20,
    this.color,
  });

  final String name;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final path = AppIcons.paths[name] ?? AppIcons.paths['bomb']!;
    final resolved = color ?? IconTheme.of(context).color ?? Colors.white;
    final hex = '#${resolved.toARGB32().toRadixString(16).padLeft(8, '0').substring(2)}';
    final svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="$hex" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="$path"/></svg>';
    return SvgPicture.string(svg, width: size, height: size);
  }
}
