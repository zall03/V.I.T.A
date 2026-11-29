import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/speech/on_device_speech.dart';
import '../../models/patient_triage.dart';
import '../../providers/triage_provider.dart';
import '../../widgets/vita_step_app_bar.dart';
import '../../widgets/waveform_visualizer.dart';
import '../profile/nurse_profile_screen.dart';
import 'triage_step3_verify_screen.dart';

class TriageStep2VoiceScreen extends StatefulWidget {
  final TriageProvider provider;
  final PatientTriage patient;
  final OnDeviceSpeech? speech;

  const TriageStep2VoiceScreen({
    super.key,
    required this.provider,
    required this.patient,
    this.speech,
  });

  @override
  State<TriageStep2VoiceScreen> createState() => _TriageStep2VoiceScreenState();
}

class _TriageStep2VoiceScreenState extends State<TriageStep2VoiceScreen>
    with SingleTickerProviderStateMixin {
  late final TextEditingController _transcriptController;
  late final OnDeviceSpeech _speech;
  late final bool _ownsSpeech;
  late final AnimationController _downloadPulseController;

  bool _extracting = false;
  String? _status;
  String? _error;

  bool _recording = false;
  bool _transcribing = false;
  bool _downloadingModel = false;
  double? _downloadProgress;
  int _downloadedBytes = 0;
  int? _downloadTotalBytes;
  bool _speechBusy = false;
  bool _isEditMode = false;

  int _elapsedSeconds = 0;
  Timer? _elapsedTimer;
  Timer? _recordingLimit;
  String _source = 'manual_text';

  @override
  void initState() {
    super.initState();
    _ownsSpeech = widget.speech == null;
    _speech = widget.speech ?? OnDeviceSpeech();
    _transcriptController = TextEditingController(
      text: widget.patient.originalTranscript,
    );
    _downloadPulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
  }

  @override
  void dispose() {
    _elapsedTimer?.cancel();
    _recordingLimit?.cancel();
    _downloadPulseController.dispose();
    if (_ownsSpeech) {
      _speech.dispose();
    }
    _transcriptController.dispose();
    super.dispose();
  }

  String _formatTime(int sec) {
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  String _formatMegabytes(int bytes) {
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1).replaceAll('.', ',')} MB';
  }

  String get _downloadPercentLabel {
    final progress = _downloadProgress;
    if (progress == null) return '...';
    return '${(progress * 100).round().clamp(0, 100)}%';
  }

  void _startElapsedTimer() {
    _elapsedTimer?.cancel();
    _elapsedSeconds = 0;
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _recording) {
        setState(() => _elapsedSeconds++);
      }
    });
  }

  void _stopElapsedTimer() {
    _elapsedTimer?.cancel();
    _elapsedTimer = null;
  }

  void _cancelModelDownload() {
    if (!_downloadingModel) return;
    _speech.cancelDownload();
  }

  Future<void> _toggleInlineEditMode() async {
    if (_extracting || _downloadingModel || _transcribing) return;
    if (_recording) {
      await _toggleMicrophone();
    }
    if (!mounted) return;
    setState(() {
      _isEditMode = !_isEditMode;
    });
    if (!_isEditMode) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Perubahan teks transkripsi disimpan.'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _toggleMicrophone() async {
    if (_speechBusy || _extracting || !_speech.isSupported) return;
    if (_isEditMode) {
      setState(() => _isEditMode = false);
    }
    setState(() {
      _speechBusy = true;
      _error = null;
    });
    try {
      if (_recording) {
        _recordingLimit?.cancel();
        _stopElapsedTimer();
        final path = await _speech.stopRecording();
        if (!mounted) return;
        setState(() {
          _recording = false;
          _transcribing = true;
        });
        if (path == null) throw StateError('recording_unavailable');
        final text = await _speech.transcribe(path);
        if (!mounted) return;
        if (text.isEmpty) throw StateError('empty_transcript');
        final combined = [_transcriptController.text.trim(), text]
            .where((part) => part.isNotEmpty)
            .join('\n');
        setState(() {
          _transcriptController.text = combined;
          _source = 'on_device_stt';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Transkripsi selesai. Ketuk "Ekstrak AI ke Form" untuk mengisi form.',
            ),
            duration: Duration(seconds: 3),
          ),
        );
      } else {
        if (!await _speech.hasModel()) {
          if (!mounted) return;
          final consent = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Unduh model suara'),
              content: const Text(
                'Model Base multilingual membutuhkan sekitar 150 MB unduhan dan ruang penyimpanan. Setelah terpasang, transkripsi berjalan lokal tanpa internet. Unduh sekarang?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Batal'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Unduh'),
                ),
              ],
            ),
          );
          if (consent != true) return;
          if (!mounted) return;
          setState(() {
            _downloadingModel = true;
            _downloadProgress = null;
            _downloadedBytes = 0;
            _downloadTotalBytes = null;
          });
          _downloadPulseController.repeat(reverse: true);
          try {
            await _speech.downloadModel(
              onProgress: (progress, receivedBytes, totalBytes) {
                if (!mounted) return;
                setState(() {
                  _downloadProgress = progress;
                  _downloadedBytes = receivedBytes;
                  _downloadTotalBytes = totalBytes;
                });
              },
            );
          } finally {
            _downloadPulseController.stop();
            _downloadPulseController.reset();
            if (mounted) {
              setState(() {
                _downloadingModel = false;
              });
            }
          }
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Model suara selesai diunduh. Mulai merekam...'),
              duration: Duration(seconds: 2),
            ),
          );
        }
        if (!mounted) return;
        await _speech.startRecording();
        if (!mounted) {
          await _speech.cancelRecording();
          return;
        }
        _startElapsedTimer();
        setState(() => _recording = true);
        _recordingLimit = Timer(const Duration(minutes: 2), () {
          if (mounted && _recording && !_speechBusy) _toggleMicrophone();
        });
      }
    } on SpeechDownloadCancelledException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unduhan model suara dibatalkan. Input manual tetap tersedia.'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Rekam/transkripsi gagal. Periksa izin mikrofon, unduhan model, dan ruang penyimpanan. Input manual tetap tersedia.',
        );
      }
    } finally {
      if (!_recording) {
        await _speech.cleanup();
      }
      if (mounted) {
        setState(() {
          _transcribing = false;
          _speechBusy = false;
        });
      }
    }
  }

  Future<void> _extractWithAi() async {
    if (_isEditMode) {
      setState(() => _isEditMode = false);
    }
    final transcript = _transcriptController.text.trim();
    if (transcript.isEmpty) {
      setState(() => _error = 'Isi atau rekam transkrip terlebih dahulu.');
      return;
    }
    setState(() {
      _extracting = true;
      _status = 'Menyimpan transkrip...';
      _error = null;
    });
    try {
      final result = await widget.provider.extractTranscript(
        widget.patient.encounterId,
        transcript,
        source: _source,
        onStatus: (status) {
          if (mounted) setState(() => _status = status);
        },
      );
      if (!mounted) return;
      final data = result['data'];
      final warnings = (result['warnings'] as List?)
              ?.whereType<String>()
              .toList() ??
          const <String>[];
      _openVerification(
        extractedData: data is Map ? Map<String, dynamic>.from(data) : null,
        extractionId: result['id'] as String?,
        transcript: transcript,
        extractionWarnings: warnings,
        extractionProvider: result['provider'] as String?,
      );
    } catch (error) {
      if (!mounted) return;
      final msg =
          '${widget.provider.friendlyError(error)} Anda tetap dapat mengisi form secara manual.';
      setState(() => _error = msg);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          duration: const Duration(seconds: 4),
        ),
      );
    } finally {
      if (mounted) setState(() => _extracting = false);
    }
  }

  Future<void> _openManualForm() async {
    if (_isEditMode) {
      setState(() => _isEditMode = false);
    }
    final transcript = _transcriptController.text.trim();
    if (transcript.isEmpty) {
      setState(() => _error = 'Isi atau rekam transkrip terlebih dahulu.');
      return;
    }
    setState(() {
      _extracting = true;
      _error = null;
    });
    try {
      await widget.provider.saveManualTranscript(
        widget.patient.encounterId,
        transcript,
        source: _source,
      );
      if (!mounted) return;
    } catch (error) {
      if (mounted) {
        setState(() => _error = widget.provider.friendlyError(error));
      }
      return;
    } finally {
      if (mounted) setState(() => _extracting = false);
    }
    _openVerification(
      extractedData: null,
      extractionId: null,
      transcript: transcript,
    );
  }

  void _openVerification({
    required Map<String, dynamic>? extractedData,
    required String? extractionId,
    required String transcript,
    List<String> extractionWarnings = const [],
    String? extractionProvider,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TriageStep3VerifyScreen(
          provider: widget.provider,
          patient: widget.patient,
          extractedData: extractedData,
          extractionId: extractionId,
          transcript: transcript,
          extractionWarnings: extractionWarnings,
          extractionProvider: extractionProvider,
        ),
      ),
    );
  }

  String _topRightStatus() {
    if (_downloadingModel) return '⬇ Mengunduh Model ($_downloadPercentLabel)';
    if (_recording) return '🎙 Sedang Merekam Suara...';
    if (_transcribing) return '⏳ Mentranskripsikan...';
    return '✨ Google Gemini NER';
  }

  String _cardBadgeText() {
    if (_isEditMode) return '• ✎ MODE EDIT TEKS';
    if (_downloadingModel) return '• UNDUH $_downloadPercentLabel';
    if (_recording) return '• REC ${_formatTime(_elapsedSeconds)}';
    if (_transcribing) return '• PROSES STT';
    if (_transcriptController.text.trim().isNotEmpty) {
      return _elapsedSeconds > 0
          ? '• SELESAI ${_formatTime(_elapsedSeconds)}'
          : '• SIAP EKSTRAK';
    }
    return '• SIAP REKAM';
  }

  String _micPrimaryLabel() {
    if (!_speech.isSupported) return 'Rekam Lokal Khusus Android';
    if (_downloadingModel) {
      return 'Mengunduh Model Suara ($_downloadPercentLabel)';
    }
    if (_transcribing) return 'Mentranskripsikan Suara...';
    if (_isEditMode) return 'Mikrofon Nonaktif (Ketuk untuk Rekam Ulang)';
    if (_recording) return 'Sedang Merekam Suara Perawat...';
    return 'Ketuk untuk Bicara';
  }

  String? _micSecondaryLabel() {
    if (!_speech.isSupported) {
      return 'Gunakan tombol Edit Teks di bawah untuk mengetik transkrip';
    }
    if (_downloadingModel) {
      return _downloadTotalBytes != null
          ? '${_formatMegabytes(_downloadedBytes)} / ${_formatMegabytes(_downloadTotalBytes!)}'
          : 'Menyiapkan unduhan model (~148 MB)...';
    }
    if (_transcribing) return 'Memproses audio dengan Whisper lokal';
    if (_isEditMode) return null;
    if (_recording) return 'Ketuk Mikrofon jika Selesai Bicara';
    return 'Ketuk lagi untuk menghentikan & mentranskripsikan';
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.patient;
    final hasTranscript = _transcriptController.text.trim().isNotEmpty;
    final actionsDisabled =
        _extracting || _recording || _speechBusy || _downloadingModel || _transcribing;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: VitaStepAppBar(
        title: 'Rekam Suara Triase',
        stepText: 'Langkah 2/4',
        progress: 0.50,
        onProfileTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => NurseProfileScreen(provider: widget.provider),
            ),
          );
        },
      ),
      body: Column(
        children: [
          // Top Offline STT + Gemini NER status bar (Prototype layout)
          Container(
            margin: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: AppColors.primaryTint,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.primaryBorder),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Flexible(
                  child: Text(
                    '🎙 Offline STT (Whisper Lokal)',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navyDark,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _topRightStatus(),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryBlue,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  // Patient Info Card (Prototype layout)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.borderLight),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.badge_outlined,
                                    size: 18,
                                    color: AppColors.primaryDeep,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'Pasien ${p.queueNumber} • ${p.displayName}',
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.navyDark,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primaryTint,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _isEditMode || hasTranscript
                                    ? '✓ Siap Ekstraksi'
                                    : 'Menunggu Rekaman',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primaryBlue,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${p.gender}, ${p.ageLabel}  •  ${p.handlingStatus}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_downloadingModel) ...[
                    const SizedBox(height: 12),
                    _buildDownloadProgressCard(),
                  ],
                  const SizedBox(height: 12),
                  // Transcription Card (Prototype layout + inline edit)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: _isEditMode
                          ? AppColors.primaryTintSoft
                          : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _isEditMode
                            ? AppColors.primaryBlue
                            : AppColors.borderLight,
                        width: _isEditMode ? 1.8 : 1,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Expanded(
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.record_voice_over_outlined,
                                    size: 19,
                                    color: AppColors.primaryDeep,
                                  ),
                                  SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      'Transkripsi Suara',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.navyDark,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: _isEditMode
                                    ? AppColors.primaryDeep
                                    : _recording
                                        ? const Color(0xFFD92D20)
                                        : AppColors.primaryBlue,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _cardBadgeText(),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        if (_isEditMode)
                          TextField(
                            controller: _transcriptController,
                            autofocus: true,
                            maxLines: 8,
                            minLines: 5,
                            enabled: !_extracting,
                            onChanged: (_) => setState(() {}),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textPrimary,
                              height: 1.5,
                            ),
                            decoration: const InputDecoration(
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.zero,
                              hintText:
                                  'Contoh: Pasien mengeluh nyeri dada sejak 30 menit, sesak napas. TD 150/95, nadi 118, RR 28, SpO2 89%, suhu 36,8 derajat.',
                              hintStyle: TextStyle(
                                color: AppColors.textSubtle,
                                fontSize: 14,
                              ),
                            ),
                          )
                        else
                          InkWell(
                            onTap: _toggleInlineEditMode,
                            borderRadius: BorderRadius.circular(8),
                            child: SizedBox(
                              width: double.infinity,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    hasTranscript
                                        ? _transcriptController.text
                                        : _recording
                                            ? 'Sedang mendengarkan suara perawat...'
                                            : 'Belum ada transkrip wawancara. Ketuk tombol mikrofon di bawah untuk mulai merekam, atau ketuk area ini untuk mengetik manual.',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: hasTranscript
                                          ? FontWeight.w500
                                          : FontWeight.normal,
                                      color: hasTranscript
                                          ? AppColors.textPrimary
                                          : AppColors.textSecondary,
                                      height: 1.5,
                                    ),
                                  ),
                                  if (_recording) ...[
                                    const SizedBox(height: 12),
                                    const Text(
                                      '[Sebutkan Keluhan Utama, Tensi, Nadi, RR, SpO2, Suhu...]',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.navyDark,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primaryTint,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Row(
                            children: [
                              Icon(
                                Icons.auto_awesome_rounded,
                                size: 15,
                                color: AppColors.primaryDeep,
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Tanda vital & keluhan akan diekstrak oleh AI saat menekan "Ekstrak ke Form" dan dapat diperiksa kembali di langkah berikutnya.',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.navyDark,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 16,
                              color: _isEditMode
                                  ? AppColors.primaryDeep
                                  : AppColors.textSecondary,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                _isEditMode
                                    ? '✓ Teks transkripsi sedang diedit • Klik \'Simpan Teks\' di bawah.'
                                    : 'Ketuk teks di atas jika ada kata yang ingin diperbaiki.',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: _isEditMode
                                      ? FontWeight.w700
                                      : FontWeight.normal,
                                  color: _isEditMode
                                      ? AppColors.primaryDeep
                                      : AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
              ),
            ),
          ),
          // Bottom PTT Panel (Prototype layout + Download progress ring)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: AppColors.borderLight)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  if (_isEditMode)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(
                        15,
                        (_) => Container(
                          width: 4,
                          height: 10,
                          margin: const EdgeInsets.symmetric(horizontal: 2.5),
                          decoration: BoxDecoration(
                            color: AppColors.border,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    )
                  else
                    WaveformVisualizer(
                      animate: _recording,
                      barCount: 15,
                      maxHeight: 34,
                      barWidth: 4,
                      spacing: 4,
                    ),
                  const SizedBox(height: 8),
                  Text(
                    _downloadingModel
                        ? 'Mengunduh model lokal untuk transkripsi offline...'
                        : _transcribing
                            ? 'Memproses audio (${_formatTime(_elapsedSeconds)})...'
                            : _isEditMode
                                ? '⏸ ${_formatTime(_elapsedSeconds)} • Mikrofon Nonaktif (Mode Edit)'
                                : '${_formatTime(_elapsedSeconds)} • Sensitivitas Mikrofon Optimal',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  _buildMicButton(),
                  const SizedBox(height: 10),
                  Text(
                    _micPrimaryLabel(),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navyDark,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  if (_micSecondaryLabel() != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      _micSecondaryLabel()!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  if (_extracting && _status != null) ...[
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            _status!,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primaryDeep,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF3F3),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFF3C4C4)),
                      ),
                      child: Text(
                        _error!,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF7A271A),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 5,
                        child: _isEditMode
                            ? SizedBox(
                                height: 48,
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    backgroundColor: AppColors.primaryTintSoft,
                                    side: const BorderSide(
                                      color: AppColors.primaryBlue,
                                      width: 1.5,
                                    ),
                                  ),
                                  onPressed: _extracting
                                      ? null
                                      : _toggleInlineEditMode,
                                  icon: const Icon(
                                    Icons.edit_note_rounded,
                                    size: 20,
                                    color: AppColors.navyDark,
                                  ),
                                  label: const Text(
                                    '✓ Simpan Teks',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.primaryDeep,
                                    ),
                                  ),
                                ),
                              )
                            : TextButton.icon(
                                onPressed: _extracting || _downloadingModel || _transcribing
                                    ? null
                                    : _toggleInlineEditMode,
                                icon: const Icon(
                                  Icons.edit_note_rounded,
                                  color: AppColors.navyDark,
                                  size: 20,
                                ),
                                label: const Text(
                                  'Edit Teks',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.navyDark,
                                  ),
                                ),
                              ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 5,
                        child: SizedBox(
                          height: 48,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primaryDeep,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: actionsDisabled ? null : _extractWithAi,
                            child: _extracting
                                ? const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      ),
                                      SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          'Mengekstrak...',
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  )
                                : const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.auto_awesome_rounded,
                                        size: 16,
                                      ),
                                      SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          'Ekstrak AI ke Form',
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: AppColors.textSecondary,
                    ),
                    onPressed: actionsDisabled ? null : _openManualForm,
                    icon: const Icon(Icons.assignment_outlined, size: 16),
                    label: const Text(
                      'Lewati AI, Isi Form Manual',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDownloadProgressCard() {
    final total = _downloadTotalBytes;
    final detailText = total != null
        ? '${_formatMegabytes(_downloadedBytes)} dari ${_formatMegabytes(total)}'
        : _downloadedBytes > 0
            ? '${_formatMegabytes(_downloadedBytes)} terunduh...'
            : 'Menghubungkan ke server model...';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primaryBlue, width: 1.4),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryBlue.withValues(alpha: 0.10),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AnimatedBuilder(
                animation: _downloadPulseController,
                builder: (context, child) {
                  final scale = 0.92 + (_downloadPulseController.value * 0.14);
                  return Transform.scale(scale: scale, child: child);
                },
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: const BoxDecoration(
                    color: AppColors.primaryTint,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.downloading_rounded,
                    size: 20,
                    color: AppColors.primaryDeep,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Mengunduh Model Suara',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navyDark,
                      ),
                    ),
                    Text(
                      'Whisper Base Multilingual (Offline)',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primaryTint,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _downloadPercentLabel,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primaryDeep,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: _downloadProgress,
              minHeight: 8,
              backgroundColor: AppColors.primaryTint,
              valueColor: const AlwaysStoppedAnimation<Color>(
                AppColors.primaryBlue,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  detailText,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  foregroundColor: const Color(0xFFB42318),
                ),
                onPressed: _cancelModelDownload,
                child: const Text(
                  'Batal',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMicButton() {
    final disabled = !_speech.isSupported || _extracting || _transcribing;

    if (_downloadingModel) {
      return SizedBox(
        width: 84,
        height: 84,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              width: 82,
              height: 82,
              child: CircularProgressIndicator(
                value: _downloadProgress,
                strokeWidth: 4.5,
                backgroundColor: AppColors.primaryTint,
                valueColor: const AlwaysStoppedAnimation<Color>(
                  AppColors.primaryBlue,
                ),
              ),
            ),
            AnimatedBuilder(
              animation: _downloadPulseController,
              builder: (context, child) {
                final scale = 0.94 + (_downloadPulseController.value * 0.08);
                return Transform.scale(scale: scale, child: child);
              },
              child: Container(
                width: 68,
                height: 68,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primaryDeep,
                ),
                child: const Icon(
                  Icons.downloading_rounded,
                  color: Colors.white,
                  size: 32,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return GestureDetector(
      onTap: disabled ? null : _toggleMicrophone,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: _recording ? 78 : 72,
        height: _recording ? 78 : 72,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: !_speech.isSupported
              ? AppColors.border
              : _isEditMode
                  ? Colors.white
                  : _recording
                      ? const Color(0xFFD92D20)
                      : AppColors.primaryDeep,
          border: _isEditMode && _speech.isSupported
              ? Border.all(color: AppColors.primaryDeep, width: 2.2)
              : null,
          boxShadow: _isEditMode || !_speech.isSupported
              ? null
              : [
                  BoxShadow(
                    color: (_recording
                            ? const Color(0xFFD92D20)
                            : AppColors.primaryBlue)
                        .withValues(alpha: _recording ? 0.42 : 0.22),
                    blurRadius: _recording ? 20 : 12,
                    spreadRadius: _recording ? 4 : 0,
                  ),
                ],
        ),
        child: _transcribing
            ? const Center(
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.8,
                    color: Colors.white,
                  ),
                ),
              )
            : Icon(
                _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                color: !_speech.isSupported
                    ? AppColors.textSecondary
                    : _isEditMode
                        ? AppColors.primaryDeep
                        : Colors.white,
                size: 32,
              ),
      ),
    );
  }
}
