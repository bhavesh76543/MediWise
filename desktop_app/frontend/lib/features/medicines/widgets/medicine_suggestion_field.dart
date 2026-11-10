import 'package:flutter/material.dart';

import 'package:mediwise_pc/features/medicines/models/medicine.dart';

class MedicineSuggestionField extends StatefulWidget {
  const MedicineSuggestionField({super.key, required this.medicines,
    required this.onSelected, this.initialMedicine, this.autofocus = false, this.onSubmitted});
  final VoidCallback? onSubmitted;
  final bool autofocus;
  final List<Medicine> medicines;
  final ValueChanged<Medicine?> onSelected;
  final Medicine? initialMedicine;

  @override
  State<MedicineSuggestionField> createState() => _MedicineSuggestionFieldState();
}

class _MedicineSuggestionFieldState extends State<MedicineSuggestionField> {
  final focus = FocusNode();
  late final text = TextEditingController(text: widget.initialMedicine == null
      ? '' : _label(widget.initialMedicine!));

  String _label(Medicine medicine) => '${medicine.name} | ${medicine.batch.isEmpty ? '-' : medicine.batch}';

  @override
  void dispose() {
    text.dispose();
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RawAutocomplete<Medicine>(
    textEditingController: text,
    focusNode: focus,
    displayStringForOption: _label,
    optionsBuilder: (value) {
      final query = value.text.trim().toLowerCase();
      if (query.isEmpty) return const Iterable<Medicine>.empty();
      final matches = widget.medicines.where((medicine) =>
          medicine.name.trim().toLowerCase().startsWith(query) ||
          medicine.batch.toLowerCase().startsWith(query)).toList();
      matches.sort((a, b) {
        final byName = a.name.trim().toLowerCase().compareTo(b.name.trim().toLowerCase());
        if (byName != 0) return byName;
        final aDate = a.expiry.isEmpty ? '9999-12-31' : a.expiry;
        final bDate = b.expiry.isEmpty ? '9999-12-31' : b.expiry;
        final byExpiry = aDate.compareTo(bDate);
        return byExpiry != 0 ? byExpiry : a.batch.compareTo(b.batch);
      });
      return matches;
    },
    onSelected: widget.onSelected,
    fieldViewBuilder: (context, controller, focusNode, submit) => TextFormField(
      controller: controller,
      autofocus: widget.autofocus,
      focusNode: focusNode,
      decoration: const InputDecoration(labelText: 'Search medicine and batch',
        prefixIcon: Icon(Icons.search)),
      onChanged: (_) => widget.onSelected(null),
      onFieldSubmitted: (_) {
        submit();
        if (focus.hasFocus) widget.onSubmitted?.call();
      },
    ),
    optionsViewBuilder: (context, select, options) {
      final matches = options.toList();
      final width = MediaQuery.sizeOf(context).width;
      return Align(alignment: Alignment.topLeft, child: Material(
        elevation: 4,
        child: SizedBox(width: width < 600 ? width - 96 : 500,
          child: ConstrainedBox(constraints: const BoxConstraints(maxHeight: 260),
            child: ListView.builder(shrinkWrap: true, padding: EdgeInsets.zero,
              itemCount: matches.length,
              itemBuilder: (context, index) {
                final medicine = matches[index];
                return ListTile(
                  selected: AutocompleteHighlightedOption.of(context) == index,
                  title: Text(_label(medicine), maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text('Expiry ${medicine.expiry.isEmpty ? '-' : medicine.expiry}  |  ${medicine.stockLabel}  |  MRP ${medicine.mrp} / ${medicine.baseUnit}'),
                  onTap: () => select(medicine),
                );
              },
            ),
          ),
        ),
      ));
    },
  );
}
