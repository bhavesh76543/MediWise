import 'package:flutter/material.dart';

import '../models/medicine.dart';

class MedicineSuggestionField extends StatefulWidget {
  const MedicineSuggestionField({
    super.key,
    required this.controller,
    required this.medicines,
    required this.labelText,
    this.validator,
    this.onChanged,
    this.onSelected,
  });

  final TextEditingController controller;
  final List<Medicine> medicines;
  final String labelText;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<Medicine>? onSelected;

  @override
  State<MedicineSuggestionField> createState() => _MedicineSuggestionFieldState();
}

class _MedicineSuggestionFieldState extends State<MedicineSuggestionField> {
  final _focusNode = FocusNode();
  bool _showSuggestions = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      setState(() => _showSuggestions = _focusNode.hasFocus);
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  List<Medicine> _matches() {
    final query = widget.controller.text.trim().toLowerCase();
    if (query.isEmpty) {
      return const [];
    }

    final matches = widget.medicines.where((medicine) {
      final name = medicine.medicineName.toLowerCase();
      final batch = medicine.batchNo?.toLowerCase() ?? '';
      return name.contains(query) || batch.contains(query);
    }).toList();

    matches.sort((a, b) {
      final nameCompare = a.medicineName.toLowerCase().compareTo(b.medicineName.toLowerCase());
      if (nameCompare != 0) return nameCompare;
      final aExpiry = a.expiryDate;
      final bExpiry = b.expiryDate;
      if (aExpiry == null && bExpiry == null) return 0;
      if (aExpiry == null) return 1;
      if (bExpiry == null) return -1;
      return aExpiry.compareTo(bExpiry);
    });

    return matches.take(6).toList();
  }

  void _select(Medicine medicine) {
    widget.controller.text = medicine.medicineName;
    widget.controller.selection = TextSelection.collapsed(offset: widget.controller.text.length);
    widget.onSelected?.call(medicine);
    setState(() => _showSuggestions = false);
    _focusNode.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final matches = _matches();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: widget.controller,
          focusNode: _focusNode,
          decoration: InputDecoration(
            labelText: widget.labelText,
            prefixIcon: const Icon(Icons.search),
          ),
          validator: widget.validator,
          onChanged: (value) {
            widget.onChanged?.call(value);
            setState(() => _showSuggestions = true);
          },
        ),
        if (_showSuggestions && matches.isNotEmpty)
          Card(
            margin: const EdgeInsets.only(top: 6),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: matches.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final medicine = matches[index];
                  return ListTile(
                    dense: true,
                    title: Text(medicine.medicineName),
                    subtitle: Text('Batch ${medicine.batchNo ?? '-'} | Qty ${medicine.quantity}'),
                    trailing: Text('MRP ${medicine.mrp.toStringAsFixed(2)}'),
                    onTap: () => _select(medicine),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }
}
