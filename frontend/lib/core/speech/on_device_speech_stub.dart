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
  bool get isSupported => false;

  Future<bool> hasModel() async => false;

  Future<void> downloadModel({SpeechDownloadProgress? onProgress}) async {
    throw UnsupportedError('on_device_stt_unsupported');
  }

  void cancelDownload() {}

  Future<void> startRecording() async {
    throw UnsupportedError('on_device_stt_unsupported');
  }

  Future<String?> stopRecording() async => null;

  Future<String> transcribe(String audioPath) async {
    throw UnsupportedError('on_device_stt_unsupported');
  }

  Future<void> cancelRecording() async {}

  Future<void> cleanup() async {}

  void dispose() {}
}
