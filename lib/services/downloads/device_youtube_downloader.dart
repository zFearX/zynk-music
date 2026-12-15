import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

abstract interface class YoutubeDeviceDownloader {
  bool get supported;
  Future<Uint8List> download(String videoId, void Function(double?) progress);
  void cancel();
}

class DeviceYoutubeDownloader implements YoutubeDeviceDownloader {
  static const _channel = MethodChannel('zynk/downloads');
  static Future<void> recordAndroidStage(String stage) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('recordStage', {'stage': stage});
    } on PlatformException {
      // Diagnostics must not interrupt saving.
    } on MissingPluginException {
      // Older installations do not expose diagnostics.
    }
  }

  static Future<String> androidDiagnostics() async {
    if (!Platform.isAndroid) {
      return 'Diagnóstico Android indisponível nesta plataforma.';
    }
    try {
      return await _channel.invokeMethod<String>('diagnostics') ??
          'Sem diagnóstico disponível.';
    } on PlatformException catch (error) {
      return 'Falha ao consultar diagnóstico: ${error.code}';
    } on MissingPluginException {
      return 'Esta versão não possui diagnóstico Android.';
    }
  }

  static const maxBytes = 32 * 1024 * 1024;
  final String _jobId = const Uuid().v4();
  Process? _process;
  bool _cancelled = false;
  @override
  bool get supported => Platform.isWindows || Platform.isAndroid;

  @override
  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    if (Platform.isAndroid) {
      unawaited(
        _channel
            .invokeMethod<void>('cancel', {'jobId': _jobId})
            .catchError((_) {}),
      );
    }
    _killProcess();
  }

  void _killProcess() {
    final process = _process;
    if (process == null) return;
    unawaited(
      Process.run('taskkill', [
        '/PID',
        '${process.pid}',
        '/T',
        '/F',
      ], runInShell: false).catchError((_) {
        process.kill();
        return ProcessResult(0, 1, '', '');
      }),
    );
  }

  @override
  Future<Uint8List> download(
    String videoId,
    void Function(double?) progress,
  ) async {
    if (_cancelled) throw const DeviceDownloadCancelled();
    if (!RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(videoId)) {
      throw const DeviceDownloadException('Identificador de vídeo inválido.');
    }
    final tempRoot = await getTemporaryDirectory();
    Directory? work;
    try {
      File output;
      if (Platform.isAndroid) {
        _channel.setMethodCallHandler((call) async {
          if (call.method == 'progress' && !_cancelled) {
            final data = Map<Object?, Object?>.from(call.arguments as Map);
            if (data['jobId'] == _jobId) {
              progress(((data['percent'] as num?)?.toDouble() ?? 0) / 100);
            }
          }
        });
        final path = await _channel.invokeMethod<String>('download', {
          'videoId': videoId,
          'jobId': _jobId,
        });
        if (path == null) {
          throw const DeviceDownloadException(
            'O download não retornou um arquivo.',
          );
        }
        output = File(path);
        work = output.parent;
        if (_cancelled) throw const DeviceDownloadCancelled();
      } else if (Platform.isWindows) {
        final tools = p.join(p.dirname(Platform.resolvedExecutable), 'tools');
        for (final name in [
          'yt-dlp.exe',
          'ffmpeg.exe',
          'ffprobe.exe',
          'qjs.exe',
        ]) {
          if (!await File(p.join(tools, name)).exists()) {
            throw DeviceDownloadException(
              'Instalação incompleta: falta tools/$name. Extraia o pacote completo do Zynk Music.',
            );
          }
        }
        final root = await Directory(p.join(tempRoot.path, 'zynk-youtube'))
            .create(recursive: true);
        work = await root.createTemp('download-');
        final args = [
          '--ignore-config',
          '--no-playlist',
          '--no-cache-dir',
          '--newline',
          '--socket-timeout',
          '20',
          '--retries',
          '1',
          '--extractor-retries',
          '1',
          '--sleep-requests',
          '1.5',
          '--max-filesize',
          '$maxBytes',
          '--match-filter',
          'duration <= 1200 & !is_live',
          '--js-runtimes',
          'quickjs:${p.join(tools, 'qjs.exe')}',
          '--ffmpeg-location',
          tools,
          '-f',
          'bestaudio/best',
          '-x',
          '--audio-format',
          'mp3',
          '--audio-quality',
          '192K',
          '-o',
          p.join(work.path, 'audio.%(ext)s'),
          '--',
          'https://www.youtube.com/watch?v=$videoId',
        ];
        _process = await Process.start(
          p.join(tools, 'yt-dlp.exe'),
          args,
          runInShell: false,
        );
        if (_cancelled) {
          _killProcess();
          throw const DeviceDownloadCancelled();
        }
        final errors = StringBuffer();
        final stdout = _process!.stdout
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .listen((line) {
              final match = RegExp(r'(\d+(?:\.\d+)?)%').firstMatch(line);
              if (!_cancelled && match != null) {
                progress((double.parse(match.group(1)!) / 100).clamp(0, 1));
              }
            });
        final stderr = _process!.stderr.transform(utf8.decoder).listen((chunk) {
          if (errors.length < 16000) errors.write(chunk);
        });
        int code;
        try {
          code = await _process!.exitCode.timeout(
            const Duration(minutes: 4),
            onTimeout: () {
              _killProcess();
              throw const DeviceDownloadException(
                'O download demorou demais. Tente novamente.',
              );
            },
          );
        } finally {
          await stdout.cancel();
          await stderr.cancel();
          _process = null;
        }
        if (_cancelled) throw const DeviceDownloadCancelled();
        if (code != 0) {
          throw DeviceDownloadException(explainFailure(errors.toString()));
        }
        output = File(p.join(work.path, 'audio.mp3'));
      } else {
        throw const DeviceDownloadException(
          'Download local indisponível nesta plataforma.',
        );
      }
      final size = await output.length();
      if (size == 0 || size > maxBytes) {
        throw const DeviceDownloadException(
          'Áudio indisponível ou acima do limite de 32 MB.',
        );
      }
      await recordAndroidStage('reading_mp3');
      final bytes = await output.readAsBytes();
      await recordAndroidStage('mp3_read');
      return bytes;
    } on PlatformException catch (error) {
      if (_cancelled || error.code == 'cancelled') {
        throw const DeviceDownloadCancelled();
      }
      throw DeviceDownloadException(
        error.message ?? 'Falha no download no aparelho.',
      );
    } finally {
      _channel.setMethodCallHandler(null);
      if (work != null && await work.exists()) {
        final root = await tempRoot.resolveSymbolicLinks();
        final target = await work.resolveSymbolicLinks();
        if (p.isWithin(p.join(root, 'zynk-youtube'), target)) {
          await work.delete(recursive: true).catchError((_) => work!);
        }
      }
    }
  }

  static String explainFailure(String diagnostic) {
    if (RegExp(
      r'429|Too Many Requests',
      caseSensitive: false,
    ).hasMatch(diagnostic)) {
      return 'O YouTube limitou temporariamente esta conexão. Aguarde antes de tentar novamente.';
    }
    if (RegExp(
      r'Sign in|confirm you.re not a bot|403',
      caseSensitive: false,
    ).hasMatch(diagnostic)) {
      return 'O YouTube não autorizou o download nesta conexão. Não foi salvo arquivo incompleto.';
    }
    return 'Não foi possível baixar o áudio. Confira a conexão e a disponibilidade do vídeo.';
  }
}

class DeviceDownloadException implements Exception {
  const DeviceDownloadException(this.message);
  final String message;
  @override
  String toString() => message;
}

class DeviceDownloadCancelled implements Exception {
  const DeviceDownloadCancelled();
}
