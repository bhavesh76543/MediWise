import 'package:flutter/material.dart';
import 'package:mediwise_pc/features/sales/data/sale_pdf_service.dart';

class SalePdfButton extends StatefulWidget {
  const SalePdfButton({super.key, required this.saleId});
  final String saleId;

  @override
  State<SalePdfButton> createState() => _SalePdfButtonState();
}

class _SalePdfButtonState extends State<SalePdfButton> {
  bool exporting = false;

  Future<void> _export() async {
    setState(() => exporting = true);
    try {
      final path = await saveSalePdf(widget.saleId);
      if (mounted && path != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('PDF saved: $path')));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save PDF: $error')));
      }
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: exporting ? null : _export,
    icon: exporting
        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
        : const Icon(Icons.picture_as_pdf_outlined),
    label: Text(exporting ? 'Generating...' : 'Generate PDF'),
  );
}
