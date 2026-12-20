String formatDurationLabel(int seconds) {
  if (seconds <= 0) return '0s';
  if (seconds % 60 == 0) return '${seconds ~/ 60} min';
  final m = seconds ~/ 60;
  final s = seconds % 60;
  if (m == 0) return '${s}s';
  return '${m}m ${s}s';
}

String formatClock(int totalSeconds) {
  final safe = totalSeconds < 0 ? 0 : totalSeconds;
  final m = (safe ~/ 60).toString().padLeft(2, '0');
  final s = (safe % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

String normalizeRoomCode(String raw) {
  final upper = raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  return upper.length > 6 ? upper.substring(0, 6) : upper;
}

String formatRelativeTime(int epochMs, {int? nowMs}) {
  final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
  final diffSec = ((now - epochMs) / 1000).round();
  if (diffSec < 60) return 'Just now';
  if (diffSec < 3600) return '${diffSec ~/ 60}m ago';
  if (diffSec < 86400) return '${diffSec ~/ 3600}h ago';
  if (diffSec < 604800) return '${diffSec ~/ 86400}d ago';
  final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
  final mm = dt.month.toString().padLeft(2, '0');
  final dd = dt.day.toString().padLeft(2, '0');
  return '${dt.year}-$mm-$dd';
}
