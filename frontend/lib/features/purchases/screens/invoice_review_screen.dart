import 'package:flutter/material.dart';

import '../data/purchase_repository.dart';
import '../models/invoice_parse_result.dart';

class InvoiceReviewScreen extends StatefulWidget {
  const InvoiceReviewScreen({super.key});

  static const routeName = '/purchases/invoice-review';

  @override
  State<InvoiceReviewScreen> createState() => _InvoiceReviewScreenState();
}

class _InvoiceReviewScreenState extends State<InvoiceReviewScreen> {
  final _repository = PurchaseRepository();
  bool _isSaving = false;

  Future<void> _confirm(InvoiceParseResult draft) async {
    setState(() => _isSaving = true);
    try {
      await _repository.createFromInvoiceDraft(draft);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Invoice uploaded and stock updated')),
      );
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = ModalRoute.of(context)!.settings.arguments! as InvoiceParseResult;

    return Scaffold(
      appBar: AppBar(title: const Text('Review invoice')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Supplier: ${draft.supplierName ?? '-'}'),
                  Text('Bill no: ${draft.billNo ?? '-'}'),
                  Text('Date: ${draft.purchaseDate ?? '-'}'),
                  Text('Source: ${draft.source}'),
                  Text('Confidence: ${draft.confidence.toStringAsFixed(2)}'),
                  if (draft.notes != null) Text('Notes: ${draft.notes}'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Items to upload',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          ...draft.items.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.medicineName,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text('Batch: ${item.batchNo ?? '-'}'),
                      Text('Expiry: ${item.expiryDate ?? '-'}'),
                      Text('Qty: ${item.quantity}'),
                      Text('Rate: ${item.rate.toStringAsFixed(2)}'),
                      Text('MRP: ${item.mrp.toStringAsFixed(2)}'),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton(
            onPressed: _isSaving || draft.items.isEmpty ? null : () => _confirm(draft),
            child: Text(_isSaving ? 'Uploading...' : 'Confirm upload'),
          ),
        ),
      ),
    );
  }
}
