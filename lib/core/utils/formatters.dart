String formatDuration(Duration duration) {
  final totalSeconds = duration.inSeconds.clamp(0, 86400);
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  final secStr = seconds.toString().padLeft(2, '0');
  if (hours > 0) {
    final minStr = minutes.toString().padLeft(2, '0');
    return '$hours:$minStr:$secStr';
  }
  return '$minutes:$secStr';
}

String formatMinutesReadable(int totalMinutes) {
  if (totalMinutes < 60) {
    return '$totalMinutes min';
  }
  final hours = totalMinutes ~/ 60;
  final mins = totalMinutes % 60;
  if (mins == 0) return '${hours}h';
  return '${hours}h ${mins}min';
}

String timeOfDayGreeting() {
  final hour = DateTime.now().hour;
  if (hour < 6) return 'Boa madrugada';
  if (hour < 12) return 'Bom dia';
  if (hour < 18) return 'Boa tarde';
  return 'Boa noite';
}

int deterministicAccentColor(String seed) {
  const palette = <int>[
    0xFF00E5FF,
    0xFF1DB954,
    0xFFFF3B5C,
    0xFF9D6BFF,
    0xFFFF8A00,
    0xFF38BDF8,
    0xFFEC4899,
    0xFF10B981,
    0xFFF59E0B,
    0xFF6366F1,
  ];
  var hash = 0;
  for (final code in seed.codeUnits) {
    hash = ((hash << 5) - hash) + code;
  }
  return palette[hash.abs() % palette.length];
}
