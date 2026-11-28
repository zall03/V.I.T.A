import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vita_mobile/core/theme/app_theme.dart';
import 'package:vita_mobile/providers/triage_provider.dart';
import 'package:vita_mobile/screens/auth/login_screen.dart';

class TestTriageProvider extends TriageProvider {
  @override
  Future<void> login(String id, String password) async {
    if (id != 'synthetic-nurse' || password != 'synthetic-password') {
      throw StateError('invalid test credentials');
    }
  }
}

void main() {
  testWidgets(
    'Password login opens empty server worklist without demo records',
    (WidgetTester tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final provider = TestTriageProvider();
      tester.view.physicalSize = const Size(540, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: LoginScreen(provider: provider),
        ),
      );

      // 1. Login via Fingerprint Modal
      expect(
        find.text('Masuk Cepat dengan Sidik Jari (1–Sentuh)'),
        findsOneWidget,
      );
      await tester.ensureVisible(
        find.text('Masuk Cepat dengan Sidik Jari (1–Sentuh)'),
      );
      await tester.tap(find.text('Masuk Cepat dengan Sidik Jari (1–Sentuh)'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Biometrik dibatalkan/tidak tersedia atau sesi berakhir. Login password dan aktifkan biometrik terlebih dahulu.',
        ),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField).at(0), 'synthetic-nurse');
      await tester.enterText(
        find.byType(TextField).at(1),
        'synthetic-password',
      );
      await tester.ensureVisible(find.text('Mulai Shift'));
      await tester.tap(find.text('Mulai Shift'));
      await tester.pumpAndSettle();
      expect(find.text('Papan Antrean Ruang Tunggu'), findsOneWidget);
      expect(find.text('Belum ada pasien di antrean'), findsOneWidget);

      // 2. Open Nurse Profile & toggle Edit Data
      await tester.tap(
        find.byType(CircleAvatar).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Profil Perawat IGD'), findsOneWidget);

      expect(find.text('DATA AKUN & FASILITAS'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Antrean IGD'));
      await tester.pumpAndSettle(const Duration(seconds: 5));

      // 3. Switch to Riwayat tab & open Arsip Riwayat #036
      await tester.tap(find.text('Riwayat'));
      await tester.pumpAndSettle();
      expect(find.text('Riwayat Triase'), findsWidgets);
      expect(find.text('Belum ada riwayat terverifikasi'), findsOneWidget);
      expect(find.text('#036'), findsNothing);
      expect(find.text('HTTP 201 Created ✓'), findsNothing);

      // 4. Open Triase Baru -> Step 1 -> Step 2 (Inline Edit Teks) -> Step 3
      await tester.tap(find.text('Triase Baru'));
      await tester.pumpAndSettle();
      expect(find.text('Informasi Awal Pasien'), findsOneWidget);
      expect(find.text('Daftarkan & Lanjut ke Transkrip'), findsOneWidget);
    },
  );
}
