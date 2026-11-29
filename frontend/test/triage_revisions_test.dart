import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vita_mobile/core/speech/on_device_speech.dart';
import 'package:vita_mobile/core/theme/app_theme.dart';
import 'package:vita_mobile/models/patient_triage.dart';
import 'package:vita_mobile/models/triage_enums.dart';
import 'package:vita_mobile/providers/triage_provider.dart';
import 'package:vita_mobile/screens/triage_flow/triage_step2_voice_screen.dart';
import 'package:vita_mobile/screens/triage_flow/triage_step3_verify_screen.dart';
import 'package:vita_mobile/widgets/waveform_visualizer.dart';

class _FakeSpeech implements OnDeviceSpeech {
  bool modelReady;
  Completer<void>? downloadCompleter;
  SpeechDownloadProgress? activeProgress;
  bool cancelled = false;
  bool recordingStarted = false;

  _FakeSpeech({this.modelReady = false});

  @override
  bool get isSupported => true;

  @override
  Future<bool> hasModel() async => modelReady;

  @override
  Future<void> downloadModel({SpeechDownloadProgress? onProgress}) async {
    activeProgress = onProgress;
    onProgress?.call(0.42, 65431142, 155189248);
    downloadCompleter = Completer<void>();
    await downloadCompleter!.future;
    if (cancelled) {
      throw const SpeechDownloadCancelledException();
    }
    modelReady = true;
    onProgress?.call(1.0, 155189248, 155189248);
  }

  @override
  void cancelDownload() {
    cancelled = true;
    if (downloadCompleter != null && !downloadCompleter!.isCompleted) {
      downloadCompleter!.complete();
    }
  }

  @override
  Future<void> startRecording() async {
    recordingStarted = true;
  }

  @override
  Future<String?> stopRecording() async => '/tmp/test.wav';

  @override
  Future<String> transcribe(String audioPath) async =>
      'Pasien nyeri dada, TD 140/90';

  @override
  Future<void> cancelRecording() async {}

  @override
  Future<void> cleanup() async {}

  @override
  void dispose() {}
}

PatientTriage _samplePatient() {
  return PatientTriage(
    id: 'enc-1',
    patientId: 'pat-1',
    encounterId: 'enc-1',
    queueNumber: '#042',
    name: 'Budi Santoso',
    ageYears: 45,
    gender: 'Laki-laki',
    ageGroup: IITTAgeGroup.adult,
    arrivalTime: 'Baru saja',
    priority: TriagePriority.unknown,
    objectiveTriggers: const [],
    chiefComplaint: '',
    vitals: VitalsData(
      systolicBp: 0,
      diastolicBp: 0,
      heartRate: 0,
      respiratoryRate: 0,
      spo2: 0,
      temperatureC: 0,
      avpu: '',
    ),
  );
}

void main() {
  testWidgets(
    'Manual editing of all vital signs dialogs updates values without controller dispose error',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(540, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final provider = TriageProvider();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: TriageStep3VerifyScreen(
            provider: provider,
            patient: _samplePatient(),
            extractedData: null,
            extractionId: null,
            transcript: 'Tes manual tanda vital',
          ),
        ),
      );

      // 1. Edit Tekanan Darah
      await tester.ensureVisible(find.text('Tekanan Darah'));
      await tester.tap(find.text('Tekanan Darah'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Sistolik'),
        '130',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Diastolik'),
        '85',
      );
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('130/85'), findsOneWidget);

      // 2. Edit Frekuensi Nadi
      await tester.ensureVisible(find.text('Frekuensi Nadi'));
      await tester.tap(find.text('Frekuensi Nadi'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Nadi'), '92');
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('92'), findsOneWidget);

      // 3. Edit Pernapasan (RR)
      await tester.ensureVisible(find.text('Pernapasan (RR)'));
      await tester.tap(find.text('Pernapasan (RR)'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'RR'), '20');
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('20'), findsOneWidget);

      // 4. Edit Saturasi O2 (SpO2)
      await tester.ensureVisible(find.text('Saturasi O2 (SpO2)'));
      await tester.tap(find.text('Saturasi O2 (SpO2)'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'SpO2'), '98');
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('98%'), findsOneWidget);

      // 5. Edit Suhu Tubuh (comma decimal) + test Batal flow too
      await tester.ensureVisible(find.text('Suhu Tubuh'));
      await tester.tap(find.text('Suhu Tubuh'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Suhu'), '37,5');
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('37,5 °C'), findsOneWidget);

      await tester.tap(find.text('Suhu Tubuh'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(find.text('37,5 °C'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Voice screen matches prototype UI and shows transparent model download progress',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(540, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final provider = TriageProvider();
      final fakeSpeech = _FakeSpeech(modelReady: false);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: TriageStep2VoiceScreen(
            provider: provider,
            patient: _samplePatient(),
            speech: fakeSpeech,
          ),
        ),
      );

      // Prototype elements exist
      expect(find.text('Rekam Suara Triase'), findsOneWidget);
      expect(find.byType(WaveformVisualizer), findsOneWidget);
      expect(find.text('Edit Teks'), findsOneWidget);
      expect(find.text('Ekstrak ke Form'), findsOneWidget);
      expect(find.byIcon(Icons.mic_none_rounded), findsOneWidget);

      // Toggle inline edit mode
      await tester.tap(find.text('Edit Teks'));
      await tester.pumpAndSettle();
      expect(find.text('✓ Simpan Teks'), findsOneWidget);
      await tester.tap(find.text('✓ Simpan Teks'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Teks'), findsOneWidget);

      // Tap mic -> consent dialog -> start download -> verify animated progress card
      await tester.tap(find.byIcon(Icons.mic_none_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Unduh model suara'), findsOneWidget);

      await tester.tap(find.text('Unduh'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Mengunduh Model Suara'), findsOneWidget);
      expect(find.text('42%'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is LinearProgressIndicator && w.value == 0.42,
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.downloading_rounded), findsWidgets);

      // Cancel download cleanly
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(fakeSpeech.cancelled, isTrue);
      expect(find.text('Mengunduh Model Suara'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
