import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/constants/app_colors.dart';
import '../../models/patient_triage.dart';
import '../../providers/triage_provider.dart';
import '../../widgets/vita_step_app_bar.dart';
import '../profile/nurse_profile_screen.dart';

class SatusehatFhirScreen extends StatefulWidget {
  final TriageProvider provider;
  final PatientTriage patient;

  const SatusehatFhirScreen({
    super.key,
    required this.provider,
    required this.patient,
  });

  @override
  State<SatusehatFhirScreen> createState() => _SatusehatFhirScreenState();
}

class _SatusehatFhirScreenState extends State<SatusehatFhirScreen> {
  bool _loading = true;
  bool _busy = false;
  String? _error;
  String _mode = 'sandbox';
  Map<String, dynamic> _summary = const {};
  List<Map<String, dynamic>> _resources = const [];
  List<Map<String, dynamic>> _outbox = const [];
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final status = await widget.provider.api.fhirStatus(
        widget.patient.encounterId,
      );
      final resources = await widget.provider.api.fhirResources(
        widget.patient.encounterId,
      );
      if (!mounted) return;
      setState(() {
        _mode = status['mode'] as String? ?? 'sandbox';
        _summary = Map<String, dynamic>.from(
          (status['summary'] as Map?) ?? const {},
        );
        _outbox = ((status['outbox'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _resources = resources
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        if (_selectedIndex >= _resources.length) _selectedIndex = 0;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = widget.provider.friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _runAction(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = widget.provider.friendlyError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _prepare() => _runAction(() async {
    await widget.provider.api.fhirPrepare(widget.patient.encounterId);
  });

  Future<void> _submit() => _runAction(() async {
    await widget.provider.api.fhirSubmit(widget.patient.encounterId);
  });

  Future<void> _retry() => _runAction(() async {
    await widget.provider.api.fhirRetry(widget.patient.encounterId);
  });

  void _copyJson(String jsonString) {
    Clipboard.setData(ClipboardData(text: jsonString));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Payload JSON FHIR R4 berhasil disalin.'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.patient;
    final preparedCount = (_summary['prepared'] as num?)?.toInt() ?? 0;
    final submittedCount = (_summary['submitted'] as num?)?.toInt() ?? 0;
    final failedCount = (_summary['failed'] as num?)?.toInt() ?? 0;

    final selected =
        _resources.isNotEmpty && _selectedIndex < _resources.length
        ? _resources[_selectedIndex]
        : null;
    final jsonString = selected == null
        ? '{}'
        : const JsonEncoder.withIndent('  ').convert(selected['payload']);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: VitaStepAppBar(
        title: 'SATUSEHAT FHIR R4',
        onProfileTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => NurseProfileScreen(provider: widget.provider),
            ),
          );
        },
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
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
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${p.queueNumber} • ${p.displayName}',
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.navyDark,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _mode == 'sandbox'
                                          ? const Color(0xFFE0F2FE)
                                          : const Color(0xFFFFF8E1),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      _mode == 'sandbox'
                                          ? 'SATUSEHAT SANDBOX'
                                          : 'SERVER BELUM SANDBOX',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: _mode == 'sandbox'
                                            ? AppColors.primaryDeep
                                            : const Color(0xFFB42318),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  _statusChip('Siap', preparedCount, AppColors.primaryBlue),
                                  _statusChip('Terkirim', submittedCount, const Color(0xFF047857)),
                                  _statusChip('Gagal', failedCount, const Color(0xFFB42318)),
                                ],
                              ),
                            ],
                          ),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF3F3),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFF3C4C4)),
                            ),
                            child: Text(
                              _error!,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: Color(0xFF7A271A),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        if (_resources.isEmpty)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.borderLight),
                            ),
                            child: const Text(
                              'Belum ada resource FHIR R4 yang disiapkan. Tekan "Siapkan Resource FHIR" untuk memetakan asesmen terverifikasi.',
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColors.textSecondary,
                                height: 1.4,
                              ),
                            ),
                          )
                        else ...[
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: List.generate(_resources.length, (i) {
                                final item = _resources[i];
                                final key = item['resource_key'] as String? ?? 'Resource';
                                final st = item['status'] as String? ?? 'prepared';
                                final active = i == _selectedIndex;
                                return Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: ChoiceChip(
                                    label: Text('$key ($st)'),
                                    selected: active,
                                    onSelected: (_) =>
                                        setState(() => _selectedIndex = i),
                                  ),
                                );
                              }),
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (selected != null) ...[
                            Container(
                              width: double.infinity,
                              decoration: BoxDecoration(
                                color: const Color(0xFF0F172A),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 10,
                                    ),
                                    decoration: const BoxDecoration(
                                      color: Color(0xFF112240),
                                      borderRadius: BorderRadius.vertical(
                                        top: Radius.circular(16),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '${selected['resource_key']} • ${selected['status']}'
                                            '${selected['remote_resource_id'] != null ? ' • ID: ${selected['remote_resource_id']}' : ''}',
                                            style: const TextStyle(
                                              fontFamily: 'Courier',
                                              fontSize: 11.5,
                                              color: Color(0xFFCBD5E1),
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        TextButton.icon(
                                          onPressed: () => _copyJson(jsonString),
                                          icon: const Icon(
                                            Icons.copy_rounded,
                                            size: 14,
                                            color: Color(0xFF38BDF8),
                                          ),
                                          label: const Text(
                                            'Salin',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Color(0xFF38BDF8),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: SelectableText(
                                      jsonString,
                                      style: const TextStyle(
                                        fontFamily: 'Courier',
                                        fontSize: 11.5,
                                        color: Color(0xFF93C5FD),
                                        height: 1.45,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                        if (_outbox.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          const Text(
                            'RIWAYAT PENGIRIMAN (OUTBOX)',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ..._outbox.take(6).map(
                            (o) => Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppColors.borderLight),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${o['status']} • percobaan ${o['attempts']}'
                                      '${o['remote_id'] != null ? ' • ${o['remote_id']}' : ''}'
                                      '${o['last_error_code'] != null ? ' • ${o['last_error_code']}' : ''}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(top: BorderSide(color: AppColors.borderLight)),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _busy ? null : _prepare,
                                icon: const Icon(Icons.build_circle_outlined, size: 18),
                                label: const Text('Siapkan FHIR'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primaryDeep,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: _busy || (_resources.isEmpty || (preparedCount == 0 && failedCount == 0))
                                    ? null
                                    : _submit,
                                icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                                label: const Text('Kirim SATUSEHAT'),
                              ),
                            ),
                          ],
                        ),
                        if (failedCount > 0) ...[
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _busy ? null : _retry,
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: const Text('Coba Ulang yang Gagal'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _statusChip(String label, int count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$label: $count',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
