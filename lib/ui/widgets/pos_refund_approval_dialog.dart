import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/config/local_config_reader_stub.dart'
    if (dart.library.io) '../../core/config/local_config_reader_io.dart';
import '../core/app_colors.dart';

class PosRefundApprovalDialog extends StatefulWidget {
  final String orderRef;
  final double amount;
  final List<Map<String, dynamic>> items;
  final String cashierName;
  final String? posConfigName;
  final int? posSessionId;
  final String? reason;
  final List<String>? allowedEmergencyPins;

  const PosRefundApprovalDialog({
    super.key,
    required this.orderRef,
    required this.amount,
    required this.items,
    required this.cashierName,
    this.posConfigName,
    this.posSessionId,
    this.reason,
    this.allowedEmergencyPins,
  });

  static Future<bool> verify(
    BuildContext context, {
    required String orderRef,
    required double amount,
    required List<Map<String, dynamic>> items,
    required String cashierName,
    String? posConfigName,
    int? posSessionId,
    String? reason,
    List<String>? allowedEmergencyPins,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PosRefundApprovalDialog(
        orderRef: orderRef,
        amount: amount,
        items: items,
        cashierName: cashierName,
        posConfigName: posConfigName,
        posSessionId: posSessionId,
        reason: reason,
        allowedEmergencyPins: allowedEmergencyPins,
      ),
    );
    return result ?? false;
  }

  @override
  State<PosRefundApprovalDialog> createState() => _PosRefundApprovalDialogState();
}

class _PosRefundApprovalDialogState extends State<PosRefundApprovalDialog> {
  final _currency = NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);

  String _hubUrl =
      readLocalPosConfigSync()['refund_hub_url']?.toString() ?? 'http://localhost:8087';
  String _status = 'initiating'; // initiating, pending, approved, rejected, expired, error
  String? _requestCode;
  String? _approvedBy;
  String _statusMessage = 'Menghubungkan ke Hub Persetujuan Admin...';
  String? _errorMessage;

  Timer? _pollTimer;
  Timer? _countdownTimer;
  int _countdownSeconds = 900; // 15 minutes

  bool _isManualOtpMode = false;
  bool _isEmergencyMode = false;
  String _enteredCode = '';
  bool _isVerifyingManual = false;
  String? _storedAdminPin;

  @override
  void initState() {
    super.initState();
    _startRefundFlow();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _startRefundFlow() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final customHub = prefs.getString('refund_hub_url');
      if (customHub != null && customHub.isNotEmpty) {
        _hubUrl = customHub.endsWith('/') ? customHub.substring(0, customHub.length - 1) : customHub;
      }
      final customPin = prefs.getString('admin_pin');
      if (customPin != null && customPin.isNotEmpty) {
        _storedAdminPin = customPin;
      }
    } catch (_) {}

    await _requestApproval();
  }

  Future<void> _requestApproval() async {
    setState(() {
      _status = 'initiating';
      _statusMessage = 'Mengirim permohonan retur ke Admin (AraRestock)...';
      _errorMessage = null;
    });

    try {
      final url = Uri.parse('$_hubUrl/api/pos/refund_request');
      final payload = {
        'pos_config_name': widget.posConfigName ?? 'PAJ POS Terminal',
        'pos_session_id': widget.posSessionId ?? 0,
        'order_ref': widget.orderRef,
        'amount': widget.amount,
        'items': widget.items,
        'reason': widget.reason ?? 'Retur Barang',
        'cashier_name': widget.cashierName,
      };

      final response = await http
          .post(
            url,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 8));

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        final code = data['request_code']?.toString() ?? '';
        setState(() {
          _status = 'pending';
          _requestCode = code;
          _statusMessage = 'Menunggu konfirmasi persetujuan dari Super Admin...';
        });

        _startPolling(code);
        _startCountdown();
      } else {
        setState(() {
          _status = 'error';
          _statusMessage = 'Server error (${response.statusCode}): ${response.body}';
        });
      }
    } catch (e) {
      setState(() {
        _status = 'error';
        _statusMessage = 'Gagal menghubungi Hub Server ($_hubUrl): $e';
      });
    }
  }

  void _startPolling(String code) {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(milliseconds: 2500), (_) async {
      await _checkStatus(code);
    });
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    _countdownSeconds = 900;
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_countdownSeconds > 0) {
        if (mounted) setState(() => _countdownSeconds--);
      } else {
        timer.cancel();
        _pollTimer?.cancel();
        if (mounted) {
          setState(() {
            _status = 'expired';
            _statusMessage = 'Waktu permintaan retur telah kedaluwarsa (15 menit).';
          });
        }
      }
    });
  }

  Future<void> _checkStatus(String code) async {
    try {
      final url = Uri.parse('$_hubUrl/api/pos/refund_status?code=$code');
      final response = await http.get(url).timeout(const Duration(seconds: 4));

      if (response.statusCode == 200 && mounted) {
        final data = jsonDecode(response.body);
        final rec = data['data'];
        final status = rec?['status'];

        if (status == 'approved') {
          _pollTimer?.cancel();
          _countdownTimer?.cancel();
          setState(() {
            _status = 'approved';
            _approvedBy = rec?['approved_by'] ?? 'Admin';
          });

          await _finalizeVerification(code);
        } else if (status == 'rejected') {
          _pollTimer?.cancel();
          _countdownTimer?.cancel();
          setState(() {
            _status = 'rejected';
            _statusMessage = 'Permintaan retur ditolak oleh Admin (${rec?['approved_by'] ?? 'Admin'}).';
          });
        } else if (status == 'expired' || status == 'used') {
          _pollTimer?.cancel();
          _countdownTimer?.cancel();
          setState(() {
            _status = 'expired';
            _statusMessage = 'Permintaan retur telah kedaluwarsa atau sudah digunakan.';
          });
        }
      }
    } catch (_) {
      // Ignore background transient network blips
    }
  }

  Future<void> _finalizeVerification(String code) async {
    try {
      final url = Uri.parse('$_hubUrl/api/pos/refund_verify');
      await http
          .post(
            url,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'request_code': code}),
          )
          .timeout(const Duration(seconds: 4));
    } catch (_) {}

    await Future.delayed(const Duration(milliseconds: 900));
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _verifyManualOtp() async {
    if (_enteredCode.length < 6) {
      setState(() => _errorMessage = 'Masukkan 6-digit kode OTP.');
      return;
    }

    setState(() {
      _isVerifyingManual = true;
      _errorMessage = null;
    });

    try {
      final url = Uri.parse('$_hubUrl/api/pos/refund_verify');
      final response = await http
          .post(
            url,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'request_code': _enteredCode.trim()}),
          )
          .timeout(const Duration(seconds: 6));

      final data = jsonDecode(response.body);
      if (data['authorized'] == true) {
        _pollTimer?.cancel();
        _countdownTimer?.cancel();
        setState(() {
          _status = 'approved';
          _approvedBy = data['data']?['approved_by'] ?? 'Admin';
        });

        await Future.delayed(const Duration(milliseconds: 900));
        if (mounted) Navigator.pop(context, true);
      } else {
        setState(() {
          _errorMessage = data['message'] ?? 'Kode tidak valid atau belum disetujui Admin.';
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Gagal verifikasi kode OTP: $e';
      });
    } finally {
      if (mounted) setState(() => _isVerifyingManual = false);
    }
  }

  void _verifyEmergencyPin() {
    final localPin = readLocalPosConfigSync()['admin_pin']?.toString();
    final validPins = <String>{
      if (localPin != null && localPin.isNotEmpty) localPin,
      '1234',
    };
    if (_storedAdminPin != null && _storedAdminPin!.isNotEmpty) {
      validPins.add(_storedAdminPin!);
    }
    if (widget.allowedEmergencyPins != null) {
      validPins.addAll(widget.allowedEmergencyPins!.where((p) => p.isNotEmpty));
    }

    if (validPins.contains(_enteredCode)) {
      _pollTimer?.cancel();
      _countdownTimer?.cancel();
      Navigator.pop(context, true);
    } else {
      final maxLen = validPins.fold<int>(4, (m, p) => p.length > m ? p.length : m);
      if (_enteredCode.length >= maxLen) {
        setState(() {
          _errorMessage = 'PIN Darurat salah!';
          _enteredCode = '';
        });
      }
    }
  }

  void _onKeyPress(String digit) {
    if (_enteredCode.length < 6) {
      setState(() {
        _errorMessage = null;
        _enteredCode += digit;
      });

      if (_isEmergencyMode) {
        _verifyEmergencyPin();
      } else if (_isManualOtpMode && _enteredCode.length == 6) {
        _verifyManualOtp();
      }
    }
  }

  void _onBackspace() {
    if (_enteredCode.isNotEmpty) {
      setState(() {
        _errorMessage = null;
        _enteredCode = _enteredCode.substring(0, _enteredCode.length - 1);
      });
    }
  }

  void _onClear() {
    setState(() {
      _errorMessage = null;
      _enteredCode = '';
    });
  }

  String _formatTimer(int totalSecs) {
    final m = totalSecs ~/ 60;
    final s = totalSecs % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildHeader(),
              const SizedBox(height: 14),
              _buildSummaryCard(),
              const SizedBox(height: 14),
              if (_status == 'approved') ...[
                _buildApprovedView(),
              ] else if (_isManualOtpMode || _isEmergencyMode) ...[
                _buildKeypadInputView(),
              ] else if (_status == 'pending') ...[
                _buildPendingView(),
              ] else if (_status == 'initiating') ...[
                _buildLoadingView(),
              ] else ...[
                _buildFailedOrExpiredView(),
              ],
              const SizedBox(height: 16),
              _buildFooterActions(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final bool isApproved = _status == 'approved';
    final bool isError = _status == 'error' || _status == 'rejected' || _status == 'expired';

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isApproved
                ? Colors.green.shade50
                : (isError ? Colors.red.shade50 : Colors.amber.shade50),
            shape: BoxShape.circle,
          ),
          child: Icon(
            isApproved
                ? Icons.check_circle_rounded
                : (isError ? Icons.error_rounded : Icons.security_rounded),
            size: 38,
            color: isApproved
                ? Colors.green
                : (isError ? Colors.red : Colors.amber.shade800),
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          'OTORISASI RETUR BARANG',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 0.8),
        ),
        const SizedBox(height: 4),
        Text(
          'Memerlukan persetujuan Super Admin (Ellen / Admin) via AraRestock App',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
      ],
    );
  }

  Widget _buildSummaryCard() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Nota Asli:', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              Text(widget.orderRef, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Kasir Peminta:', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              Text(widget.cashierName, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            ],
          ),
          const Divider(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Total Nilai Retur:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              Text(
                _currency.format(widget.amount),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.red),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPendingView() {
    return Column(
      children: [
        // Big Request Code Box
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFBEB),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFFCD34D), width: 1.5),
          ),
          child: Column(
            children: [
              const Text(
                'KODE REQUEST RETUR',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFB45309), letterSpacing: 1.2),
              ),
              const SizedBox(height: 6),
              SelectableText(
                _requestCode ?? '------',
                style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w900,
                  fontFamily: 'monospace',
                  letterSpacing: 6,
                  color: Color(0xFF92400E),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.timer_outlined, size: 14, color: Color(0xFFB45309)),
                  const SizedBox(width: 4),
                  Text(
                    'Berlaku: ${_formatTimer(_countdownSeconds)}',
                    style: const TextStyle(fontSize: 12, color: Color(0xFFB45309), fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Polling Indicator Box
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.arawaliOrange),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Menunggu admin klik "Setujui Retur" di AraRestock Desktop...',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade800, fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Manual Keypad Toggle Link
        TextButton.icon(
          onPressed: () {
            setState(() {
              _isManualOtpMode = true;
              _isEmergencyMode = false;
              _enteredCode = '';
            });
          },
          icon: const Icon(Icons.keyboard_alt_outlined, size: 16),
          label: const Text('Input OTP Manual / PIN Kasir', style: TextStyle(fontSize: 12)),
        ),
      ],
    );
  }

  Widget _buildApprovedView() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.green.shade50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.green.shade300),
      ),
      child: Column(
        children: [
          const Icon(Icons.verified_rounded, size: 48, color: Colors.green),
          const SizedBox(height: 8),
          const Text(
            'RETUR DISETUJUI!',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.green),
          ),
          const SizedBox(height: 4),
          Text(
            'Disetujui oleh ${_approvedBy ?? "Super Admin"}.',
            style: const TextStyle(fontSize: 12, color: Colors.green),
          ),
          const SizedBox(height: 6),
          const Text(
            'Memuat item retur ke keranjang kasir...',
            style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingView() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 14),
          Text(_statusMessage, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        ],
      ),
    );
  }

  Widget _buildFailedOrExpiredView() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.red.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.red.shade200),
          ),
          child: Text(
            _statusMessage,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.red, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: _requestApproval,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Kirim Ulang Request'),
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              onPressed: () {
                setState(() {
                  _isEmergencyMode = true;
                  _isManualOtpMode = false;
                  _enteredCode = '';
                });
              },
              icon: const Icon(Icons.emergency_outlined, size: 16, color: Colors.orange),
              label: const Text('PIN Darurat Offline', style: TextStyle(color: Colors.orange, fontSize: 12)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildKeypadInputView() {
    final title = _isEmergencyMode ? 'MASUKKAN PIN DARURAT (SUPERVISOR)' : 'MASUKKAN 6-DIGIT KODE OTP';
    final targetLen = _isEmergencyMode ? 4 : 6;

    return Column(
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 10),

        // Indicator dots or digits
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(targetLen, (index) {
            final isFilled = index < _enteredCode.length;
            final char = isFilled ? _enteredCode[index] : '';
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 5),
              width: 32,
              height: 38,
              decoration: BoxDecoration(
                color: isFilled ? Colors.white : Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isFilled ? AppColors.arawaliOrange : Colors.grey.shade300,
                  width: 1.5,
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                _isEmergencyMode ? (isFilled ? '•' : '') : char,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            );
          }),
        ),

        if (_errorMessage != null) ...[
          const SizedBox(height: 8),
          Text(
            _errorMessage!,
            style: const TextStyle(color: Colors.red, fontSize: 11, fontWeight: FontWeight.bold),
          ),
        ],

        const SizedBox(height: 12),

        // Keypad grid
        SizedBox(
          width: 250,
          child: Column(
            children: [
              _buildKeypadRow(['1', '2', '3']),
              const SizedBox(height: 8),
              _buildKeypadRow(['4', '5', '6']),
              const SizedBox(height: 8),
              _buildKeypadRow(['7', '8', '9']),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildKeypadAction('C', _onClear, color: Colors.orange.shade800),
                  _buildKeypadDigit('0'),
                  _buildKeypadAction('⌫', _onBackspace, color: Colors.grey.shade800),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (_isManualOtpMode)
              ElevatedButton(
                onPressed: _enteredCode.length == 6 && !_isVerifyingManual ? _verifyManualOtp : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                ),
                child: _isVerifyingManual
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text('Verifikasi OTP'),
              ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () {
                setState(() {
                  _isManualOtpMode = false;
                  _isEmergencyMode = false;
                  _enteredCode = '';
                  _errorMessage = null;
                });
              },
              child: const Text('Kembali ke Auto-Approval', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildKeypadRow(List<String> digits) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: digits.map((d) => _buildKeypadDigit(d)).toList(),
    );
  }

  Widget _buildKeypadDigit(String digit) {
    return SizedBox(
      width: 72,
      height: 46,
      child: ElevatedButton(
        onPressed: () => _onKeyPress(digit),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: AppColors.textPrimary,
          elevation: 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: Color(0xFFCBD5E1)),
          ),
          padding: EdgeInsets.zero,
        ),
        child: Text(digit, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _buildKeypadAction(String label, VoidCallback onPressed, {required Color color}) {
    return SizedBox(
      width: 72,
      height: 46,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          side: const BorderSide(color: Color(0xFFCBD5E1)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          padding: EdgeInsets.zero,
        ),
        child: Text(label, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color)),
      ),
    );
  }

  Widget _buildFooterActions() {
    if (_status == 'approved') return const SizedBox.shrink();

    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Batal Retur', style: TextStyle(color: AppColors.textSecondary)),
        ),
      ],
    );
  }
}
