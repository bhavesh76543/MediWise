import 'package:flutter/material.dart';
import 'package:mediwise_pc/core/services/api_service.dart';

class PharmacySettingsDialog extends StatefulWidget {
  const PharmacySettingsDialog({super.key, required this.initial});
  final Map<String, dynamic> initial;
  @override
  State<PharmacySettingsDialog> createState() => _PharmacySettingsDialogState();
}

class _PharmacySettingsDialogState extends State<PharmacySettingsDialog> {
  final form = GlobalKey<FormState>();
  late final fields = <String, TextEditingController>{
    for (final entry in {'name': 'MediWise', 'address': '', 'phone': '', 'email': '',
      'registration': '', 'invoice_title': 'Sale Bill', 'footer': ''}.entries)
      entry.key: TextEditingController(text: widget.initial[entry.key]?.toString() ?? entry.value),
  };
  late String layout = widget.initial['layout'] as String? ?? 'portrait';
  late bool showBatch = widget.initial['show_batch'] as bool? ?? true;
  late bool showExpiry = widget.initial['show_expiry'] as bool? ?? true;
  late bool showMrp = widget.initial['show_mrp'] as bool? ?? true;
  bool saving = false;
  String? error;

  @override
  void dispose() { for (final controller in fields.values) { controller.dispose(); } super.dispose(); }

  Future<void> _save() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() { saving = true; error = null; });
    try {
      await LocalApi().request('PUT', '/pharmacy-settings', {
        for (final entry in fields.entries) entry.key: entry.value.text.trim(),
        'layout': layout, 'show_batch': showBatch, 'show_expiry': showExpiry, 'show_mrp': showMrp,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (exception) {
      if (mounted) setState(() { saving = false; error = '$exception'; });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(canPop: !saving, child: AlertDialog(
    title: const Text('Pharmacy and invoice settings'),
    content: SizedBox(width: 560, child: SingleChildScrollView(child: AbsorbPointer(absorbing: saving,
      child: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
        for (final entry in {'name': ('Pharmacy name', 150), 'address': ('Address', 500),
          'phone': ('Phone', 50), 'email': ('Email', 150), 'registration': ('Registration / licence details', 150),
          'invoice_title': ('Invoice title', 80), 'footer': ('Invoice footer', 500)}.entries)
          TextFormField(controller: fields[entry.key], maxLength: entry.value.$2,
            maxLines: entry.key == 'address' || entry.key == 'footer' ? 3 : 1,
            decoration: InputDecoration(labelText: entry.value.$1, counterText: ''),
            validator: (value) => ['name', 'invoice_title'].contains(entry.key) && (value?.trim().isEmpty ?? true) ? 'Required' : null),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(initialValue: layout,
          decoration: const InputDecoration(labelText: 'Page layout'),
          items: const [DropdownMenuItem(value: 'portrait', child: Text('A4 portrait')),
            DropdownMenuItem(value: 'landscape', child: Text('A4 landscape'))],
          onChanged: (value) => setState(() => layout = value!)),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Show batch'), value: showBatch,
          onChanged: (value) => setState(() => showBatch = value)),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Show expiry'), value: showExpiry,
          onChanged: (value) => setState(() => showExpiry = value)),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Show MRP'), value: showMrp,
          onChanged: (value) => setState(() => showMrp = value)),
        if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      ])),
    ))),
    actions: [TextButton(onPressed: saving ? null : () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(onPressed: saving ? null : _save, child: Text(saving ? 'Saving...' : 'Save settings'))],
  ));
}
