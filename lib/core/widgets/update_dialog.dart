import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme/zynk_theme.dart';
import '../../services/sources/zynk_backend_service.dart';
import 'zynk_logo.dart';

/// Tracks which remote version was already auto-prompted during this session
/// so the popup appears once per launch without nagging.
String? _promptedUpdateVersion;

bool shouldAutoPromptUpdate(AppVersionInfo? info) {
  if (info == null || !info.hasUpdate) return false;
  if (_promptedUpdateVersion == info.version) return false;
  _promptedUpdateVersion = info.version;
  return true;
}

Future<void> showAppUpdateDialog(
  BuildContext context,
  WidgetRef ref,
  AppVersionInfo info,
) async {
  final themeState = ref.read(zynkThemeProvider);
  final downloadUrl = info.downloadUrlForCurrentPlatform;
  final parsedLines = _parsePatchNotes(info.releaseNotes);

  await showDialog<void>(
    context: context,
    builder: (ctx) {
      return Dialog(
        backgroundColor: themeState.preset.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: themeState.accent.withValues(alpha: 0.35)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480, maxHeight: 560),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const ZynkLogo(size: 46, borderRadius: 13),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Nova atualização disponível!',
                            style: Theme.of(ctx)
                                .textTheme
                                .titleLarge
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              _VersionBadge(
                                label: 'v$kCurrentAppVersion',
                                color: themeState.preset.textSecondary,
                                filled: false,
                              ),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 6),
                                child: Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 14,
                                  color: themeState.preset.textSecondary,
                                ),
                              ),
                              _VersionBadge(
                                label: 'v${info.version}',
                                color: themeState.accent,
                                filled: true,
                              ),
                              if (info.publishedAt != null) ...[
                                const SizedBox(width: 8),
                                Text(
                                  DateFormat('dd/MM/yyyy')
                                      .format(info.publishedAt!.toLocal()),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: themeState.preset.textSecondary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                if (info.releaseTitle.isNotEmpty &&
                    info.releaseTitle.toLowerCase() !=
                        'zynk music v${info.version}'.toLowerCase()) ...[
                  Text(
                    info.releaseTitle,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                Text(
                  'O QUE MUDOU (PATCH NOTES)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                    color: themeState.accent,
                  ),
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: themeState.preset.background.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: themeState.preset.border),
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: parsedLines.map((item) {
                          if (item.isHeading) {
                            return Padding(
                              padding: const EdgeInsets.only(top: 8, bottom: 4),
                              child: Text(
                                item.text,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                  color: themeState.accent,
                                ),
                              ),
                            );
                          }
                          if (item.isBullet) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3.5),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Icon(
                                      Icons.check_circle_rounded,
                                      size: 15,
                                      color: themeState.accent,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      item.text,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        height: 1.4,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Text(
                              item.text,
                              style: TextStyle(
                                fontSize: 13.5,
                                height: 1.45,
                                color: themeState.preset.textPrimary
                                    .withValues(alpha: 0.9),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Suas playlists, curtidas e login continuam salvos ao atualizar.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: themeState.preset.textSecondary,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('Mais tarde'),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      onPressed: downloadUrl.isEmpty
                          ? null
                          : () {
                              launchUrl(
                                Uri.parse(downloadUrl),
                                mode: LaunchMode.externalApplication,
                              );
                              Navigator.of(ctx).pop();
                            },
                      style: FilledButton.styleFrom(
                        backgroundColor: themeState.accent,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                      ),
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: Text(
                        'Baixar v${info.version}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _PatchLine {
  const _PatchLine(
    this.text, {
    this.isHeading = false,
    this.isBullet = false,
  });

  final String text;
  final bool isHeading;
  final bool isBullet;
}

List<_PatchLine> _parsePatchNotes(String raw) {
  final lines = raw.split(RegExp(r'\r?\n'));
  final result = <_PatchLine>[];
  for (final line in lines) {
    final t = line.trim();
    if (t.isEmpty) continue;
    if (t.startsWith('#')) {
      final clean = t.replaceFirst(RegExp(r'^#+\s*'), '').trim();
      if (clean.isNotEmpty) result.add(_PatchLine(clean, isHeading: true));
    } else if (t.startsWith('- ') ||
        t.startsWith('* ') ||
        t.startsWith('• ') ||
        t.startsWith('+ ')) {
      final clean = t.substring(2).replaceAll('**', '').trim();
      if (clean.isNotEmpty) result.add(_PatchLine(clean, isBullet: true));
    } else {
      result.add(_PatchLine(t.replaceAll('**', '')));
    }
  }
  if (result.isEmpty) {
    result.add(
      const _PatchLine(
        'Correções de bugs e melhorias de desempenho.',
        isBullet: true,
      ),
    );
  }
  return result;
}

class _VersionBadge extends StatelessWidget {
  const _VersionBadge({
    required this.label,
    required this.color,
    required this.filled,
  });

  final String label;
  final Color color;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: filled ? color.withValues(alpha: 0.2) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: color.withValues(alpha: filled ? 0.55 : 0.35),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}
