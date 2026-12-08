import 'package:material_ui/material_ui.dart';

import '../models/music_source.dart';

class SourceBadge extends StatelessWidget {
  const SourceBadge({
    super.key,
    required this.source,
    this.compact = false,
  });

  final MusicSource source;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = source.badgeColor;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 2 : 3.5,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(source.icon, size: compact ? 10 : 12, color: color),
          const SizedBox(width: 4),
          Text(
            source.label,
            style: TextStyle(
              color: color,
              fontSize: compact ? 10 : 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
