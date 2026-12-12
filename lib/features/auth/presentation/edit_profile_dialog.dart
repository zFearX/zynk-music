import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/zynk_theme.dart';
import '../../../core/widgets/user_avatar.dart';
import '../controller/auth_controller.dart';

Future<void> showEditProfileDialog(BuildContext context, WidgetRef ref) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _EditProfileDialog(),
  );
}

class _EditProfileDialog extends ConsumerStatefulWidget {
  const _EditProfileDialog();

  @override
  ConsumerState<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends ConsumerState<_EditProfileDialog> {
  late final TextEditingController _nameCtrl;
  String? _photoUrl;
  bool _clearPhoto = false;
  bool _isProcessingImage = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authControllerProvider).user;
    _nameCtrl = TextEditingController(text: user?.displayName ?? '');
    _photoUrl = user?.photoUrl;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    setState(() => _isProcessingImage = true);
    try {
      final files = await FilePicker.pickFiles(type: FileType.image);
      if (files.isEmpty || files.first.path == null) return;
      final file = File(files.first.path!);
      final rawBytes = await file.readAsBytes();

      // Resize cleanly to a crisp 200px PNG data-URI so the custom avatar
      // displays instantly AND syncs to friends inside Zynk Jam rooms!
      final codec = await ui.instantiateImageCodec(
        rawBytes,
        targetWidth: 200,
      );
      final frame = await codec.getNextFrame();
      final byteData = await frame.image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      frame.image.dispose();
      codec.dispose();

      if (byteData != null) {
        final pngBytes = byteData.buffer.asUint8List();
        final dataUri = 'data:image/png;base64,${base64Encode(pngBytes)}';
        if (mounted) {
          setState(() {
            _photoUrl = dataUri;
            _clearPhoto = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Não foi possível carregar a foto: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessingImage = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeState = ref.watch(zynkThemeProvider);
    final user = ref.watch(authControllerProvider).user;
    final previewInitials = _nameCtrl.text.trim().isNotEmpty
        ? _nameCtrl.text.trim()[0].toUpperCase()
        : (user?.initials ?? 'ZM');

    return AlertDialog(
      title: const Text('Editar Perfil'),
      content: SizedBox(
        width: 390,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 6),
            Stack(
              alignment: Alignment.bottomRight,
              children: [
                ZynkUserAvatar(
                  photoUrl: _clearPhoto ? null : _photoUrl,
                  initials: previewInitials,
                  accent: themeState.accent,
                  radius: 50,
                  borderColor: themeState.accent.withValues(alpha: 0.55),
                  borderWidth: 2.5,
                ),
                Material(
                  color: themeState.accent,
                  shape: const CircleBorder(),
                  elevation: 4,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: _isProcessingImage ? null : _pickPhoto,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: _isProcessingImage
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.black,
                              ),
                            )
                          : const Icon(
                              Icons.camera_alt_rounded,
                              size: 18,
                              color: Colors.black,
                            ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.tonalIcon(
                  onPressed: _isProcessingImage ? null : _pickPhoto,
                  icon: const Icon(Icons.photo_library_rounded, size: 17),
                  label: const Text('Escolher nova foto'),
                ),
                if (!_clearPhoto && _photoUrl != null && _photoUrl!.isNotEmpty)
                  TextButton(
                    onPressed: () => setState(() {
                      _clearPhoto = true;
                      _photoUrl = null;
                    }),
                    child: const Text('Remover foto'),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _nameCtrl,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Nome de exibição',
                hintText: 'Como você aparece no app e no Zynk Jam',
                prefixIcon: Icon(Icons.person_rounded),
              ),
            ),
            if (user?.email != null) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Conta vinculada: ${user!.email}',
                  style: TextStyle(
                    fontSize: 12,
                    color: themeState.preset.textSecondary,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          onPressed: _isSaving
              ? null
              : () async {
                  final name = _nameCtrl.text.trim();
                  if (name.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Digite um nome de exibição.'),
                      ),
                    );
                    return;
                  }
                  setState(() => _isSaving = true);
                  await ref.read(authControllerProvider.notifier).updateProfile(
                        displayName: name,
                        photoUrl: _photoUrl,
                        clearPhoto: _clearPhoto,
                      );
                  if (context.mounted) {
                    Navigator.of(context).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Perfil atualizado!')),
                    );
                  }
                },
          style: FilledButton.styleFrom(
            backgroundColor: themeState.accent,
            foregroundColor: Colors.black,
          ),
          icon: const Icon(Icons.check_rounded, size: 18),
          label: const Text(
            'Salvar',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}
