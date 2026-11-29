import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:whisper_ggml/whisper_ggml.dart';

typedef SpeechDownloadProgress = void Function(
  double? progress,
  int receivedBytes,
  int? totalBytes,
);

class SpeechDownloadCancelledException implements Exception {
  const SpeechDownloadCancelledException();

  @override
  String toString() => 'SpeechDownloadCancelledException';
}

class OnDeviceSpeech {
  final _recorder = AudioRecorder();
  final _whisper = WhisperController();
  String? _audioPath;
  HttpClient? _downloadClient;
  bool _downloadCancelled = false;

  bool get isSupported => Platform.isAndroid;

  Future<bool> hasModel() async {
    final modelPath = await _whisper.getPath(WhisperModel.base);
    return File(modelPath).exists();
  }

  Future<void> downloadModel({SpeechDownloadProgress? onProgress}) async {
    final modelPath = await _whisper.getPath(WhisperModel.base);
    final destination = File(modelPath);
    if (await destination.exists()) {
      onProgress?.call(1.0, await destination.length(), await destination.length());
      return;
    }

    _downloadCancelled = false;
    final client = HttpClient();
    _downloadClient = client;
    final partFile = File('$modelPath.part');
    IOSink? sink;

    try {
      await destination.parent.create(recursive: true);
      if (await partFile.exists()) {
        await partFile.delete();
      }

      onProgress?.call(null, 0, null);
      final request = await client.getUrl(WhisperModel.base.modelUri);
      request.followRedirects = true;
      final response = await request.close();
      if (_downloadCancelled) {
        throw const SpeechDownloadCancelledException();
      }
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          'model_download_http_${response.statusCode}',
          uri: WhisperModel.base.modelUri,
        );
      }

      final contentLength =
          response.contentLength > 0 ? response.contentLength : null;
      sink = partFile.openWrite();
      var received = 0;
      var lastEmit = DateTime.fromMillisecondsSinceEpoch(0);

      await for (final chunk in response) {
        if (_downloadCancelled) {
          throw const SpeechDownloadCancelledException();
        }
        sink.add(chunk);
        received += chunk.length;

        final now = DateTime.now();
        if (now.difference(lastEmit).inMilliseconds >= 80 ||
            (contentLength != null && received >= contentLength)) {
          lastEmit = now;
          final progress = contentLength != null
              ? (received / contentLength).clamp(0.0, 1.0)
              : null;
          onProgress?.call(progress, received, contentLength);
        }
      }

      await sink.flush();
      await sink.close();
      sink = null;

      if (_downloadCancelled) {
        throw const SpeechDownloadCancelledException();
      }
      if (await destination.exists()) {
        await destination.delete();
      }
      await partFile.rename(modelPath);
      onProgress?.call(1.0, received, contentLength ?? received);
    } catch (error) {
      try {
        await sink?.close();
      } catch (_) {}
      try {
        if (await partFile.exists()) {
          await partFile.delete();
        }
      } catch (_) {}
      if (_downloadCancelled) {
        throw const SpeechDownloadCancelledException();
      }
      rethrow;
    } finally {
      client.close(force: _downloadCancelled);
      if (identical(_downloadClient, client)) {
        _downloadClient = null;
      }
    }
  }

  void cancelDownload() {
    _downloadCancelled = true;
    _downloadClient?.close(force: true);
    _downloadClient = null;
  }

  Future<void> startRecording() async {
    if (!await _recorder.hasPermission()) {
      throw StateError('microphone_permission_denied');
    }
    final directory = await getTemporaryDirectory();
    _audioPath =
        '${directory.path}/vita-${DateTime.now().microsecondsSinceEpoch}.wav';
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.wav,
        sampleRate: 16000,
        numChannels: 1,
      ),
      path: _audioPath!,
    );
  }

  Future<String?> stopRecording() async {
    return _recorder.stop();
  }

  Future<String> transcribe(String audioPath) async {
    final result = await _whisper.transcribe(
      model: WhisperModel.base,
      audioPath: audioPath,
      lang: 'id',
      noContext: true,
    );
    return result?.transcription.text.trim() ?? '';
  }

  Future<void> cancelRecording() async {
    await _recorder.cancel();
  }

  Future<void> cleanup() async {
    if (_audioPath != null) {
      final audio = File(_audioPath!);
      if (await audio.exists()) await audio.delete();
      _audioPath = null;
    }
  }

  void dispose() {
    cancelDownload();
    _recorder.dispose();
  }
}
