import 'package:flutter/material.dart';
import '../../core/config/cash_flow_preset_manager.dart';
import '../core/app_colors.dart';

class CashFlowSettingsDialog extends StatefulWidget {
  final bool isFnb;

  const CashFlowSettingsDialog({
    super.key,
    this.isFnb = false,
  });

  static Future<void> show(BuildContext context, {bool isFnb = false}) {
    return showDialog(
      context: context,
      builder: (_) => CashFlowSettingsDialog(isFnb: isFnb),
    );
  }

  @override
  State<CashFlowSettingsDialog> createState() => _CashFlowSettingsDialogState();
}

class _CashFlowSettingsDialogState extends State<CashFlowSettingsDialog> {
  final Set<String> _selectedReasons = {};
  final Set<int> _selectedAmounts = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final reasons = await CashFlowPresetManager.getActiveReasons(isFnb: widget.isFnb);
    final amounts = await CashFlowPresetManager.getActiveAmounts(isFnb: widget.isFnb);
    if (mounted) {
      setState(() {
        _selectedReasons.addAll(reasons);
        _selectedAmounts.addAll(amounts);
        _isLoading = false;
      });
    }
  }

  void _applyFnbPreset() {
    setState(() {
      _selectedReasons.clear();
      _selectedReasons.addAll(CashFlowPresetManager.defaultFnbReasons);
      _selectedAmounts.clear();
      _selectedAmounts.addAll(CashFlowPresetManager.defaultFnbAmounts);
    });
  }

  void _applyRetailPreset() {
    setState(() {
      _selectedReasons.clear();
      _selectedReasons.addAll(CashFlowPresetManager.defaultRetailReasons);
      _selectedAmounts.clear();
      _selectedAmounts.addAll(CashFlowPresetManager.defaultRetailAmounts);
    });
  }

  Future<void> _save() async {
    if (_selectedReasons.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih minimal satu alasan cepat.'), backgroundColor: Colors.red),
      );
      return;
    }
    if (_selectedAmounts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih minimal satu nominal cepat.'), backgroundColor: Colors.red),
      );
      return;
    }

    await CashFlowPresetManager.saveSettings(
      reasons: CashFlowPresetManager.masterReasons.where((r) => _selectedReasons.contains(r)).toList(),
      amounts: CashFlowPresetManager.masterAmounts.where((a) => _selectedAmounts.contains(a)).toList(),
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pengaturan Cash In / Out berhasil disimpan!'), backgroundColor: Colors.green),
      );
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Dialog(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: SizedBox(height: 50, child: Center(child: CircularProgressIndicator())),
        ),
      );
    }

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: Padding(
          padding: const EdgeInsets.all(22.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.tune_rounded, color: AppColors.primaryGreen),
                      SizedBox(width: 8),
                      Text(
                        'PENGATURAN CASH IN / OUT',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const Divider(color: AppColors.divider),
              const SizedBox(height: 8),

              // Quick Preset Buttons
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('Template Cepat:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey)),
                  ActionChip(
                    avatar: const Icon(Icons.storefront_rounded, size: 16),
                    label: const Text('Preset Retail (Arawali)', style: TextStyle(fontSize: 11.5)),
                    onPressed: _applyRetailPreset,
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.local_cafe_rounded, size: 16),
                    label: const Text('Preset FnB (PAJ/Bakery)', style: TextStyle(fontSize: 11.5)),
                    onPressed: _applyFnbPreset,
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // 1. Quick Reasons Section
              const Text(
                'Alasan Cepat (Tandai yang aktif):',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: CashFlowPresetManager.masterReasons.map((reason) {
                  final isChecked = _selectedReasons.contains(reason);
                  return FilterChip(
                    label: Text(reason, style: TextStyle(fontSize: 12, fontWeight: isChecked ? FontWeight.bold : FontWeight.normal)),
                    selected: isChecked,
                    selectedColor: AppColors.primaryGreen.withOpacity(0.2),
                    checkmarkColor: AppColors.primaryGreen,
                    onSelected: (val) {
                      setState(() {
                        if (val) {
                          _selectedReasons.add(reason);
                        } else {
                          _selectedReasons.remove(reason);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),

              // 2. Quick Amounts Section
              const Text(
                'Nominal Numpad Cepat (Tandai yang aktif):',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: CashFlowPresetManager.masterAmounts.map((amount) {
                  final isChecked = _selectedAmounts.contains(amount);
                  final label = '+${amount >= 1000 ? "${amount ~/ 1000}.000" : amount}';
                  return FilterChip(
                    label: Text(label, style: TextStyle(fontSize: 12, fontWeight: isChecked ? FontWeight.bold : FontWeight.normal)),
                    selected: isChecked,
                    selectedColor: Colors.amber.shade200,
                    checkmarkColor: Colors.amber.shade900,
                    onSelected: (val) {
                      setState(() {
                        if (val) {
                          _selectedAmounts.add(amount);
                        } else {
                          _selectedAmounts.remove(amount);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),

              // Action Buttons
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Batal'),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    onPressed: _save,
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Simpan Pengaturan', style: TextStyle(fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryGreen,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
