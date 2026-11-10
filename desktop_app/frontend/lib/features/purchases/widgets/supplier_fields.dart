import 'package:flutter/material.dart';
import 'package:mediwise_pc/core/services/local_database_service.dart';

class SupplierDraft {
  final name = TextEditingController();
  final phone = TextEditingController();
  final address = TextEditingController();
  final registration = TextEditingController();
  Map<String, dynamic>? selected;

  void select(Map<String, dynamic>? supplier) {
    selected = supplier;
    name.text = supplier?['name']?.toString() ?? '';
    phone.text = supplier?['phone']?.toString() ?? '';
    address.text = supplier?['address']?.toString() ?? '';
    registration.text = supplier?['registration']?.toString() ?? '';
  }

  Map<String, dynamic>? get payload => name.text.trim().isEmpty ? null : {
    if (selected != null) 'id': selected!['id'],
    'name': name.text.trim(), 'phone': phone.text.trim(),
    'address': address.text.trim(), 'registration': registration.text.trim(),
  };

  void dispose() {
    for (final field in [name, phone, address, registration]) { field.dispose(); }
  }
}

class SupplierFields extends StatefulWidget {
  const SupplierFields({super.key, required this.controller, this.requiredName = false, this.onSelected, this.lookup});
  final SupplierDraft controller;
  final bool requiredName;
  final ValueChanged<Map<String, dynamic>?>? onSelected;
  final Future<List<Map<String, dynamic>>> Function(String)? lookup;

  @override
  State<SupplierFields> createState() => _SupplierFieldsState();
}

class _SupplierFieldsState extends State<SupplierFields> {
  final search = TextEditingController();
  final focus = FocusNode();
  String? error;

  @override
  void dispose() { search.dispose(); focus.dispose(); super.dispose(); }

  void _select(Map<String, dynamic>? supplier) {
    setState(() { widget.controller.select(supplier); error = null; });
    if (supplier == null) search.clear();
    widget.onSelected?.call(supplier);
  }

  @override
  Widget build(BuildContext context) {
    final draft = widget.controller;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Wrap(spacing: 12, runSpacing: 8, children: [
        SizedBox(width: 280, child: TextFormField(controller: draft.name, maxLength: 200,
          decoration: const InputDecoration(labelText: 'Supplier name', counterText: ''),
          validator: (value) => (widget.requiredName || draft.phone.text.trim().isNotEmpty ||
              draft.address.text.trim().isNotEmpty || draft.registration.text.trim().isNotEmpty) &&
              (value?.trim().isEmpty ?? true) ? 'Supplier name is required' : null,
          onChanged: (value) {
            if (draft.selected != null && value.trim().toLowerCase() != draft.selected!['name'].toString().toLowerCase()) {
              draft.selected = null;
              search.clear();
              widget.onSelected?.call(null);
              setState(() {});
            }
          })),
        SizedBox(width: 210, child: TextFormField(controller: draft.phone, maxLength: 50,
          decoration: const InputDecoration(labelText: 'Supplier phone', counterText: ''))),
        SizedBox(width: 280, child: TextFormField(controller: draft.address, maxLength: 500,
          decoration: const InputDecoration(labelText: 'Supplier address', counterText: ''))),
        SizedBox(width: 240, child: TextFormField(controller: draft.registration, maxLength: 150,
          decoration: const InputDecoration(labelText: 'Registration / licence', counterText: ''))),
      ]),
      const SizedBox(height: 8),
      Row(children: [Expanded(child: RawAutocomplete<Map<String, dynamic>>(
        textEditingController: search, focusNode: focus,
        displayStringForOption: (supplier) => supplier['name'].toString(),
        optionsBuilder: (value) async {
          if (value.text.trim().isEmpty) return const <Map<String, dynamic>>[];
          try { return await (widget.lookup ?? LocalDatabase.instance.suppliers)(value.text); }
          catch (exception) {
            if (mounted) setState(() => error = '$exception');
            return const <Map<String, dynamic>>[];
          }
        },
        onSelected: _select,
        fieldViewBuilder: (context, controller, node, submit) => TextField(controller: controller, focusNode: node,
          decoration: const InputDecoration(labelText: 'Find existing supplier', prefixIcon: Icon(Icons.search)),
          onSubmitted: (_) => submit()),
        optionsViewBuilder: (context, select, options) {
          final matches = options.toList();
          return Align(alignment: Alignment.topLeft, child: Material(elevation: 4,
            child: SizedBox(width: 420, child: ConstrainedBox(constraints: const BoxConstraints(maxHeight: 220),
              child: ListView.builder(shrinkWrap: true, padding: EdgeInsets.zero, itemCount: matches.length,
                itemBuilder: (context, index) => ListTile(
                  selected: AutocompleteHighlightedOption.of(context) == index,
                  title: Text(matches[index]['name'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(matches[index]['phone']?.toString() ?? ''), onTap: () => select(matches[index]))),
            ))));
        },
      )),
        IconButton(tooltip: 'Clear supplier / enter new supplier', onPressed: () => _select(null),
          icon: const Icon(Icons.person_add_alt_outlined)),
      ]),
      if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
    ]);
  }
}
