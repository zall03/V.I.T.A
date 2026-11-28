import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../models/patient_triage.dart';
import '../../providers/triage_provider.dart';
import '../../widgets/transcript_accordion.dart';
import '../../widgets/vita_step_app_bar.dart';
import '../../widgets/vital_history_section.dart';
import '../profile/nurse_profile_screen.dart';
import '../triage_flow/triage_step2_voice_screen.dart';

class PatientDetailScreen extends StatefulWidget {
  final TriageProvider provider;
  final String patientId;

  const PatientDetailScreen({
    super.key,
    required this.provider,
    required this.patientId,
  });

  @override
  State<PatientDetailScreen> createState() => _PatientDetailScreenState();
}

class _PatientDetailScreenState extends State<PatientDetailScreen> {
  bool _loadingTranscript = false;
  String? _transcriptError;

  @override
  void initState() {
    super.initState();
    _loadTranscript();
  }

  Future<void> _loadTranscript() async {
    final patient = widget.provider.findById(widget.patientId);
    if (patient == null || patient.encounterId.isEmpty) return;
    setState(() {
      _loadingTranscript = true;
      _transcriptError = null;
    });
    try {
      await widget.provider.loadTranscript(patient.encounterId);
      if (!mounted) return;
      setState(() => _loadingTranscript = false);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingTranscript = false;
        _transcriptError = widget.provider.friendlyError(error);
      });
    }
  }

  Future<void> _cancelEncounter(PatientTriage patient) async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Batalkan Encounter'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Encounter ${patient.queueNumber} akan dibatalkan. Data yang sudah tersimpan tetap tersimpan sebagai riwayat.',
              style: const TextStyle(fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Alasan pembatalan',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Kembali'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFB42318),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Batalkan'),
          ),
        ],
      ),
    );
    final reason = controller.text.trim();
    controller.dispose();
    if (confirmed != true) return;
    if (reason.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Alasan pembatalan wajib diisi.')),
      );
      return;
    }
    try {
      await widget.provider.cancelEncounter(patient, reason);
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Encounter ${patient.queueNumber} dibatalkan.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.provider.friendlyError(error))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.provider,
      builder: (context, _) {
        final patient = widget.provider.findById(widget.patientId);
        if (patient == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Detail Pasien')),
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Data pasien tidak ditemukan.'),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: widget.provider.refresh,
                    child: const Text('Muat ulang'),
                  ),
                ],
              ),
            ),
          );
        }
        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: VitaStepAppBar(
            title: 'Detail Pasien ${patient.queueNumber}',
            centerTitle: true,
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
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primaryBlue,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '•  ${patient.priority.detailBadge}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '${patient.priority.categoryText} • ${patient.handlingStatus}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              patient.displayName,
                              style: const TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                                color: AppColors.navyDark,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${patient.gender} • ${patient.ageLabel} • ${patient.ageGroup.shortLabel}',
                              style: const TextStyle(
                                fontSize: 13.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primaryTint,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${patient.queueNumber} • ${patient.encounterStatus}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.navyDark,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Didaftarkan ${patient.arrivalTime}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const Divider(
                              height: 22,
                              color: AppColors.borderLight,
                            ),
                            const Text(
                              'Keluhan Utama',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              patient.chiefComplaint,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.navyDark,
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Encounter: ${patient.encounterId}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const Icon(
                            Icons.article_outlined,
                            size: 18,
                            color: AppColors.primaryDeep,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'TRANSKRIP ASLI',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.navyDark,
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _loadingTranscript
                                ? null
                                : _loadTranscript,
                            icon: const Icon(Icons.refresh_rounded, size: 16),
                            label: const Text('Muat ulang'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      if (_loadingTranscript)
                        const Padding(
                          padding: EdgeInsets.all(16),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (_transcriptError != null)
                        Text(
                          _transcriptError!,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFF7A271A),
                          ),
                        )
                      else if (patient.originalTranscript.trim().isEmpty)
                        const Text(
                          'Belum ada transkrip tersimpan.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                          ),
                        )
                      else
                        TranscriptAccordion(
                          transcript: patient.originalTranscript,
                        ),
                      const SizedBox(height: 20),
                      VitalHistorySection(patient: patient),
                    ],
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: AppColors.borderLight)),
                ),
                child: SafeArea(
                  top: false,
                  child: Column(
                    children: [
                      if (patient.encounterStatus == 'in_progress') ...[
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton.icon(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => TriageStep2VoiceScreen(
                                    provider: widget.provider,
                                    patient: patient,
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(
                              Icons.edit_note_rounded,
                              size: 20,
                            ),
                            label: const Text('Lanjutkan Dokumentasi'),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFB42318),
                            side: const BorderSide(color: Color(0xFFF3C4C4)),
                          ),
                          onPressed: () => _cancelEncounter(patient),
                          icon: const Icon(Icons.cancel_outlined, size: 19),
                          label: const Text('Batalkan Encounter'),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Dokumentasi klinis dikelola melalui alur triase. Data di layar ini berasal dari server.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
