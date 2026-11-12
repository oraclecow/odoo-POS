import 'package:flutter/material.dart';
import '../../data/models/order.dart';
import '../core/app_colors.dart';

class OrderTypeDialog extends StatelessWidget {
  final OrderChannel currentChannel;
  final Function(OrderChannelType type, String? pin) onChannelSelected;

  const OrderTypeDialog({
    super.key,
    required this.currentChannel,
    required this.onChannelSelected,
  });

  void _promptPin(BuildContext context, OrderChannelType type, String title) {
    final controller = TextEditingController(text: currentChannel.deliveryPin ?? '');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.text,
          textCapitalization: TextCapitalization.characters,
          maxLength: 10,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Masukkan Order ID / PIN (maks 10 karakter)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () {
              final pin = controller.text.trim();
              Navigator.pop(ctx);
              Navigator.pop(context); // close parent dialog
              onChannelSelected(type, pin.isEmpty ? '0000' : pin);
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryGreen),
            child: const Text('Simpan', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _promptTakeAwayCustomer(BuildContext context) {
    final controller = TextEditingController(
      text: currentChannel.type == OrderChannelType.takeAway ? (currentChannel.deliveryPin ?? '') : '',
    );
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Text('🥡 ', style: TextStyle(fontSize: 22)),
            Expanded(
              child: Text(
                'Nama Pelanggan (Take Away)',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Masukkan nama pelanggan untuk dicetak di struk & slip barista:',
              style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.name,
              textCapitalization: TextCapitalization.words,
              maxLength: 25,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Contoh: Maya / Kak Budi',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
              onSubmitted: (val) {
                final name = val.trim();
                Navigator.pop(ctx);
                Navigator.pop(context);
                onChannelSelected(OrderChannelType.takeAway, name.isNotEmpty ? name : null);
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pop(context);
              onChannelSelected(OrderChannelType.takeAway, null);
            },
            child: const Text('Tanpa Nama'),
          ),
          ElevatedButton(
            onPressed: () {
              final name = controller.text.trim();
              Navigator.pop(ctx);
              Navigator.pop(context);
              onChannelSelected(OrderChannelType.takeAway, name.isNotEmpty ? name : null);
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryGreen),
            child: const Text('Simpan', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SimpleDialog(
      title: const Text('Pilih Jenis Pesanan', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      children: [
        SimpleDialogOption(
          onPressed: () {
            Navigator.pop(context);
            onChannelSelected(OrderChannelType.dineIn, null);
          },
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 4.0),
            child: Text('🍽️ Dine In (Makan di Tempat)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          ),
        ),
        SimpleDialogOption(
          onPressed: () => _promptTakeAwayCustomer(context),
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 4.0),
            child: Text('🥡 Take Away (Bungkus)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          ),
        ),
        SimpleDialogOption(
          onPressed: () => _promptPin(context, OrderChannelType.grabFood, 'GrabFood Order ID'),
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 4.0),
            child: Text('🟢 GrabFood (Order ID)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          ),
        ),
        SimpleDialogOption(
          onPressed: () => _promptPin(context, OrderChannelType.shopeeFood, 'ShopeeFood Order ID'),
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 4.0),
            child: Text('🟠 ShopeeFood (Order ID)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          ),
        ),
      ],
    );
  }
}
