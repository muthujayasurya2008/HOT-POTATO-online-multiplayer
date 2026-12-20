import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

enum BombTone { red, orange, ghost }

/// Exact multi-layer SVG bomb illustration ported 1:1 from `src/App.tsx` `BombArt`.
class BombArt extends StatelessWidget {
  const BombArt({
    super.key,
    this.tone = BombTone.red,
    this.width,
    this.height,
  });

  final BombTone tone;
  final double? width;
  final double? height;

  String _buildSvg() {
    final List<String> palette;
    switch (tone) {
      case BombTone.ghost:
        palette = ['#ba98ff', '#7942de', '#1f123c', '#e9d8ff'];
      case BombTone.orange:
        palette = ['#ffad54', '#e3510b', '#441708', '#fff1b2'];
      case BombTone.red:
        palette = ['#ff6172', '#d70e33', '#440b20', '#ffe7a1'];
    }
    final light = palette[0];
    final deep = palette[1];
    final dark = palette[2];
    final spark = palette[3];

    return '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 560 340" fill="none">
  <defs>
    <radialGradient id="halo"><stop stop-color="$deep" stop-opacity=".66"/><stop offset=".58" stop-color="$deep" stop-opacity=".24"/><stop offset="1" stop-color="$deep" stop-opacity="0"/></radialGradient>
    <radialGradient id="body" cx=".31" cy=".23" r=".83"><stop stop-color="$light"/><stop offset=".37" stop-color="$deep"/><stop offset=".8" stop-color="$dark"/><stop offset="1" stop-color="#110812"/></radialGradient>
    <linearGradient id="lock" x1="0" y1="0" x2="1" y2="1"><stop stop-color="#f6adb7"/><stop offset=".35" stop-color="#703444"/><stop offset=".65" stop-color="#22121c"/><stop offset="1" stop-color="#b85263"/></linearGradient>
    <linearGradient id="fuse" x1="0" y1="1" x2="1" y2="0"><stop stop-color="#51202a"/><stop offset=".58" stop-color="#e36845"/><stop offset="1" stop-color="$spark"/></linearGradient>
  </defs>
  <ellipse cx="313" cy="178" rx="239" ry="168" fill="url(#halo)"/>
  <g stroke="$light" opacity=".3" transform="rotate(-17 302 190)">
    <ellipse cx="302" cy="190" rx="218" ry="104" stroke-dasharray="3 9"/>
    <ellipse cx="302" cy="190" rx="194" ry="88"/>
    <ellipse cx="302" cy="190" rx="169" ry="73" opacity=".65"/>
    <path d="M85 190h434M302 87v206" opacity=".34"/>
  </g>
  <g stroke="$light" opacity=".48">
    <path d="M102 111v18m-9-9h18m347 139v16m-8-8h16M182 71v10m-5-5h10m308 38v12m-6-6h12"/>
    <circle cx="134" cy="234" r="3"/><circle cx="451" cy="194" r="3"/><circle cx="401" cy="286" r="2"/><circle cx="221" cy="294" r="3"/>
  </g>
  <ellipse cx="299" cy="278" rx="105" ry="16" fill="$deep" opacity=".38"/>
  <g transform="rotate(19 295 188)">
    <path d="M294 112c-5-26 37-31 30-60-3-13-14-17-21-17" stroke="$deep" opacity=".35" stroke-width="16"/>
    <path d="M294 112c-5-26 37-31 30-60-3-13-14-17-21-17" stroke="url(#fuse)" stroke-width="10" stroke-linecap="round"/>
    <path d="M294 112c-5-26 37-31 30-60-3-13-14-17-21-17" stroke="#fec387" stroke-width="2" stroke-dasharray="2 6"/>
    <circle cx="295" cy="197" r="102" fill="$deep" opacity=".25"/>
    <circle cx="295" cy="195" r="93" fill="url(#body)" stroke="$light" stroke-width="1.5"/>
    <path d="M219 149c18-27 38-39 66-43m-76 67a86 86 0 0 0 14 69m117 25a85 85 0 0 0 36-44" stroke="$light" stroke-width="2.5" stroke-linecap="round" opacity=".67"/>
    <path d="M226 140c8-10 18-17 31-23" stroke="#fff1e5" stroke-width="4" opacity=".72" stroke-linecap="round"/>
    <path d="M260 96c0-5 15-10 35-10s35 5 35 10v20c-1 7-15 12-35 12s-35-5-35-12Z" fill="url(#lock)" stroke="#ef8190" stroke-width="1.3"/>
    <ellipse cx="295" cy="96" rx="34" ry="9" fill="url(#lock)" stroke="#f698a0"/>
    <ellipse cx="295" cy="95" rx="12" ry="3.5" fill="#331321"/>
    <path d="M296 147 263 195h28l-4 42 39-55h-30l9-35Z" fill="$light" opacity=".55" stroke="$light" stroke-width="4" stroke-linejoin="round"/>
    <path d="M296 147 263 195h28l-4 42 39-55h-30l9-35Z" fill="#ffe1d4" stroke="#fff0e4" stroke-width="1.5" stroke-linejoin="round"/>
    <circle cx="303" cy="35" r="24" fill="$spark" opacity=".35"/>
    <path d="m303 10 4 19 22-6-16 14 13 15-19-8-6 17-3-19-22 3 18-12-12-16 17 10Z" fill="$spark"/>
    <circle cx="303" cy="35" r="5" fill="#fff"/>
  </g>
  <g fill="$spark">
    <circle cx="322" cy="31" r="2.4"/><circle cx="401" cy="49" r="2.6"/><circle cx="351" cy="19" r="1.8"/><circle cx="440" cy="90" r="2"/><circle cx="183" cy="134" r="1.7"/><circle cx="473" cy="213" r="1.5"/>
    <path d="m369 33 7-12 2 1-7 12Zm40 37 15-6 1 3-15 5ZM171 194l-13 4-1-2 13-4Zm210 109 9-5 1 2-9 5Z"/>
  </g>
</svg>
''';
  }

  @override
  Widget build(BuildContext context) {
    return SvgPicture.string(
      _buildSvg(),
      width: width,
      height: height,
      fit: BoxFit.contain,
    );
  }
}
