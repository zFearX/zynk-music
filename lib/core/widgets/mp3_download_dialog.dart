import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../features/player/controller/player_controller.dart';
import '../../services/downloads/mp3_download_service.dart';
import '../../services/downloads/device_youtube_downloader.dart';
import '../../services/sources/zynk_backend_service.dart';
import '../models/track.dart';

bool _downloadDialogOpen = false;

Future<void> copyMp3Diagnostics(BuildContext context) async {
  final diagnostic = await DeviceYoutubeDownloader.androidDiagnostics();
  await Clipboard.setData(ClipboardData(text: diagnostic));
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Diagnóstico copiado. Cole na conversa de suporte.'),
      ),
    );
  }
}

Future<void> showMp3DownloadDialog(
  BuildContext context,
  WidgetRef ref,
  Track track,
) async {
  if (_downloadDialogOpen) return;
  _downloadDialogOpen = true;
  final baseUrl = ref.read(backendUrlProvider);
  final backend = ref.read(zynkBackendServiceProvider);
  final player = ref.read(playerControllerProvider);
  try {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _Mp3DownloadDialog(
        track: track,
        baseUrl: baseUrl,
        backend: backend,
        videoId: player.currentTrack?.id == track.id
            ? player.activeYouTubeVideoId
            : null,
      ),
    );
  } finally {
    _downloadDialogOpen = false;
  }
}

class _Mp3DownloadDialog extends StatefulWidget {
  const _Mp3DownloadDialog({
    required this.track,
    required this.baseUrl,
    required this.backend,
    this.videoId,
  });
  final Track track;
  final String baseUrl;
  final ZynkBackendService backend;
  final String? videoId;
  @override
  State<_Mp3DownloadDialog> createState() => _Mp3DownloadDialogState();
}

class _Mp3DownloadDialogState extends State<_Mp3DownloadDialog> {
  final _service = Mp3DownloadService();
  String _message = 'Preparando download…';
  double? _progress;
  bool _finished = false;
  bool _saving = false;
  bool _diagnosticCopied = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _download());
  }

  Future<void> _download() async {
    try {
      final bytes = await _service.download(
        track: widget.track,
        baseUrl: widget.baseUrl,
        backend: widget.backend,
        activeVideoId: widget.videoId,
        onProgress: (message, progress) {
          if (mounted) {
            setState(() {
              _message = message;
              _progress = progress;
            });
          }
        },
      );
      if (!mounted) return;
      setState(() {
        _saving = true;
        _message = 'Escolha onde salvar o MP3…';
        _progress = null;
      });
      await DeviceYoutubeDownloader.recordAndroidStage('save_picker');
      final saved = await FilePicker.saveFile(
        dialogTitle: 'Salvar música em MP3',
        fileName: Mp3DownloadService.fileName(widget.track),
        bytes: bytes,
        mimeType: 'audio/mpeg',
        allowedExtensions: ['mp3'],
      );
      await DeviceYoutubeDownloader.recordAndroidStage(
        saved == null ? 'save_cancelled' : 'saved',
      );
      if (!mounted) return;
      setState(() {
        _finished = true;
        _saving = false;
        _message = saved == null
            ? 'Salvamento cancelado.'
            : 'MP3 salvo em:\n${saved.scheme == 'file' ? saved.toFilePath() : saved}';
      });
    } on DownloadCancelled {
      // Cancellation closes the dialog and the HTTP connection.
    } catch (error) {
      if (mounted) {
        setState(() {
          _finished = true;
          _saving = false;
          _message = error is DownloadFailure
              ? error.message
              : 'Não foi possível salvar o MP3: $error';
        });
      }
    } finally {
      _service.cancel();
    }
  }

  @override
  void dispose() {
    _service.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: const Text('Baixar MP3'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${widget.track.artist} — ${widget.track.title}'),
            const SizedBox(height: 16),
            if (!_finished) ...[
              LinearProgressIndicator(value: _progress),
              const SizedBox(height: 12),
            ],
            Text(_message),
          ],
        ),
      ),
      actions: [
        if (Platform.isAndroid)
          TextButton(
            onPressed: _saving
                ? null
                : () async {
                    final diagnostic =
                        await DeviceYoutubeDownloader.androidDiagnostics();
                    await Clipboard.setData(ClipboardData(text: diagnostic));
                    if (mounted) setState(() => _diagnosticCopied = true);
                  },
            child: Text(
              _diagnosticCopied ? 'Diagnóstico copiado' : 'Copiar diagnóstico',
            ),
          ),
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: Text(_finished ? 'Fechar' : 'Cancelar'),
        ),
      ],
    ),
  );
}
