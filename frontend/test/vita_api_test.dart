import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vita_mobile/core/api/vita_api.dart';
import 'package:vita_mobile/models/patient_triage.dart';
import 'package:vita_mobile/providers/triage_provider.dart';
import 'package:vita_mobile/screens/satusehat/satusehat_fhir_screen.dart';
import 'package:vita_mobile/screens/triage_flow/triage_step3_verify_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'), (_) async => null);
  test(
    'login uses backend credentials and protected identity endpoint',
    () async {
      final api = VitaApi(
        baseUrl: 'http://localhost:8080',
        client: MockClient((r) async {
          if (r.url.path.endsWith('/login')) {
            expect(jsonDecode(r.body), {
              'email': 'nurse@example.test',
              'password': 'synthetic-password',
            });
            return http.Response(
              '{"data":{"access_token":"access","refresh_token":"refresh"}}',
              200,
            );
          }
          expect(r.headers['Authorization'], 'Bearer access');
          return http.Response(
            '{"data":{"role":"nurse","name":"Synthetic Nurse"}}',
            200,
          );
        }),
      );
      expect(
        (await api.login('nurse@example.test', 'synthetic-password'))['role'],
        'nurse',
      );
      api.close();
    },
  );
  test('unauthenticated calls fail without network', () async {
    final api = VitaApi(baseUrl: 'http://localhost:8080');
    await expectLater(
      api.me(),
      throwsA(isA<ApiFailure>().having((e) => e.status, 'status', 401)),
    );
    api.close();
  });
  test('extractTranscript unwraps nested clinical data and populates Step 3', () async {
    final api = VitaApi(
      baseUrl: 'http://localhost:8080',
      client: MockClient((r) async {
        if (r.url.path.endsWith('/auth/login')) {
          return http.Response('{"data":{"access_token":"access","refresh_token":"refresh"}}', 200);
        }
        if (r.url.path.endsWith('/auth/me')) {
          return http.Response('{"data":{"id":"u1","role":"nurse","name":"Nurse"}}', 200);
        }
        if (r.url.path.endsWith('/facilities/me')) {
          return http.Response('{"data":{"id":"f1","name":"IGD"}}', 200);
        }
        if (r.url.path.endsWith('/encounters')) {
          return http.Response('{"data":[]}', 200);
        }
        if (r.url.path.endsWith('/transcriptions') && r.method == 'POST') {
          return http.Response('{"data":{"id":"tr-1"}}', 201);
        }
        if (r.url.path.endsWith('/extractions') && r.method == 'POST') {
          return http.Response('{"data":{"id":"ex-1","status":"pending"}}', 202);
        }
        if (r.url.path.endsWith('/extractions/ex-1')) {
          return http.Response(jsonEncode({
            'data': {
              'id': 'ex-1',
              'status': 'succeeded',
              'data': {
                'provider': 'gemini',
                'model_name': 'gemini-test',
                'warnings': ['periksa_ulang'],
                'data': {
                  'chief_complaint': 'Sesak napas',
                  'history_of_present_illness': 'Sejak tadi pagi',
                  'symptoms': [{'text': 'sesak napas', 'status': 'present', 'timing': null, 'source': 'patient_report'}],
                  'medical_history': [],
                  'allergies': {'status': 'unknown', 'items': []},
                  'medications': [],
                  'vital_signs': {
                    'systolic_bp': {'value': 130, 'unit': 'mmHg', 'availability': 'measured', 'observed_at': null, 'timing': null, 'source': 'observation'},
                    'diastolic_bp': {'value': 90, 'unit': 'mmHg', 'availability': 'measured', 'observed_at': null, 'timing': null, 'source': 'observation'},
                    'heart_rate': null,
                    'respiratory_rate': {'value': 30, 'unit': 'breaths/min', 'availability': 'measured', 'observed_at': null, 'timing': null, 'source': 'observation'},
                    'temperature': null,
                    'spo2': {'value': 89, 'unit': '%', 'availability': 'measured', 'observed_at': null, 'timing': null, 'source': 'observation'},
                  },
                },
              },
            },
          }), 200);
        }
        return http.Response('{"error":{"code":"not_found"}}', 404);
      }),
    );
    final provider = TriageProvider(api: api);
    await provider.login('nurse@example.test', 'synthetic-password');
    final extracted = await provider.extractTranscript('enc-1', 'Pasien sesak napas');
    expect(extracted['provider'], 'gemini');
    expect(extracted['warnings'], ['periksa_ulang']);
    expect((extracted['data'] as Map)['chief_complaint'], 'Sesak napas');
    provider.dispose();
  });

  testWidgets('TriageStep3VerifyScreen populates fields from extracted AI data', (tester) async {
    final provider = TriageProvider(api: VitaApi(baseUrl: 'http://localhost:8080'));
    final patient = PatientTriage.fromBackend(
      patient: {'id': 'p1', 'full_name': 'Budi', 'sex': 'male', 'identity_status': 'temporary'},
      encounter: {'id': 'enc-1', 'patient_id': 'p1', 'status': 'in_progress', 'version': 1},
    );
    await tester.pumpWidget(
      MaterialApp(
        home: TriageStep3VerifyScreen(
          provider: provider,
          patient: patient,
          extractedData: const {
            'chief_complaint': 'Sesak napas',
            'history_of_present_illness': 'Sejak tadi pagi',
            'symptoms': [
              {'text': 'sesak napas', 'status': 'present', 'timing': null, 'source': 'patient_report'},
            ],
            'medical_history': [],
            'allergies': {'status': 'unknown', 'items': []},
            'medications': [],
            'vital_signs': {
              'systolic_bp': {'value': 130, 'unit': 'mmHg', 'availability': 'measured', 'observed_at': null, 'timing': null, 'source': 'observation'},
              'diastolic_bp': {'value': 90, 'unit': 'mmHg', 'availability': 'measured', 'observed_at': null, 'timing': null, 'source': 'observation'},
              'heart_rate': null,
              'respiratory_rate': {'value': 30, 'unit': 'breaths/min', 'availability': 'measured', 'observed_at': null, 'timing': null, 'source': 'observation'},
              'temperature': null,
              'spo2': {'value': 89, 'unit': '%', 'availability': 'measured', 'observed_at': null, 'timing': null, 'source': 'observation'},
            },
          },
          extractionId: 'ex-1',
          transcript: 'Pasien sesak napas sejak tadi pagi.',
          extractionWarnings: const ['periksa_ulang'],
          extractionProvider: 'gemini',
        ),
      ),
    );
    expect(find.text('Sesak napas'), findsOneWidget);
    expect(find.text('Sejak tadi pagi'), findsOneWidget);
    expect(find.text('sesak napas'), findsOneWidget);
    expect(find.text('130/90'), findsOneWidget);
    expect(find.text('89%'), findsOneWidget);
    expect(find.text('30'), findsOneWidget);
    expect(find.textContaining('periksa_ulang'), findsOneWidget);
    provider.dispose();
  });

  testWidgets('SatusehatFhirScreen loads status and submits prepared resource', (tester) async {
    var submitted = false;
    final api = VitaApi(
      baseUrl: 'http://localhost:8080',
      client: MockClient((r) async {
        if (r.url.path.endsWith('/auth/login')) {
          return http.Response('{"data":{"access_token":"access","refresh_token":"refresh"}}', 200);
        }
        if (r.url.path.endsWith('/auth/me')) {
          return http.Response('{"data":{"id":"u1","role":"nurse","name":"Nurse"}}', 200);
        }
        if (r.url.path.endsWith('/facilities/me')) {
          return http.Response('{"data":{"id":"f1","name":"IGD"}}', 200);
        }
        if (r.url.path.endsWith('/encounters')) {
          return http.Response('{"data":[]}', 200);
        }
        if (r.url.path.endsWith('/fhir/status')) {
          return http.Response(jsonEncode({
            'data': {
              'mode': 'sandbox',
              'summary': {'prepared': submitted ? 0 : 1, 'submitted': submitted ? 1 : 0, 'failed': 0},
              'outbox': [],
            },
          }), 200);
        }
        if (r.url.path.endsWith('/fhir/resources')) {
          return http.Response(jsonEncode({
            'data': [
              {
                'id': 'r1',
                'resource_key': 'Encounter',
                'status': submitted ? 'submitted' : 'prepared',
                'remote_resource_id': submitted ? 'ss-enc-99' : null,
                'payload': {'resourceType': 'Encounter', 'status': 'finished'},
              },
            ],
          }), 200);
        }
        if (r.url.path.endsWith('/fhir/submit')) {
          submitted = true;
          return http.Response('{"data":{"mode":"sandbox","submissions":[]}}', 200);
        }
        return http.Response('{"error":{"code":"not_found"}}', 404);
      }),
    );
    final provider = TriageProvider(api: api);
    await provider.login('nurse@example.test', 'synthetic-password');
    final patient = PatientTriage.fromBackend(
      patient: {'id': 'p1', 'full_name': 'Budi', 'sex': 'male', 'identity_status': 'temporary'},
      encounter: {'id': 'enc-1', 'patient_id': 'p1', 'status': 'ready_for_triage', 'version': 2},
    );
    await tester.pumpWidget(
      MaterialApp(
        home: SatusehatFhirScreen(provider: provider, patient: patient),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Mode: SANDBOX'), findsOneWidget);
    expect(find.text('Siap: 1'), findsOneWidget);
    await tester.tap(find.text('Kirim SATUSEHAT'));
    await tester.pumpAndSettle();
    expect(find.text('Terkirim: 1'), findsOneWidget);
    provider.dispose();
  });
}
