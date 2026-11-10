import 'package:flutter/material.dart';

import 'package:mediwise_pc/core/services/local_database_service.dart';

class CustomerSuggestionField extends StatefulWidget {
  const CustomerSuggestionField({super.key, required this.controller,
    required this.onChanged, required this.onError, this.autofocus = false,
    this.onSubmitted});
  final bool autofocus;
  final VoidCallback? onSubmitted;
  final TextEditingController controller;
  final VoidCallback onChanged;
  final ValueChanged<String> onError;

  @override
  State<CustomerSuggestionField> createState() => _CustomerSuggestionFieldState();
}

class _CustomerSuggestionFieldState extends State<CustomerSuggestionField> {
  final focus = FocusNode();

  @override
  void dispose() {
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RawAutocomplete<String>(
    textEditingController: widget.controller,
    focusNode: focus,
    optionsBuilder: (value) async {
      final query = value.text.trim();
      if (query.isEmpty) return const <String>[];
      try {
        return await LocalDatabase.instance.customers(query);
      } catch (error) {
        if (mounted) widget.onError('Customer suggestions unavailable: $error');
        return const <String>[];
      }
    },
    onSelected: (_) {
      widget.onChanged();
      widget.onSubmitted?.call();
    },
    fieldViewBuilder: (context, controller, focusNode, submit) => TextField(
      controller: controller, focusNode: focusNode,
      autofocus: widget.autofocus,
      decoration: const InputDecoration(labelText: 'Customer name'),
      onChanged: (_) => widget.onChanged(),
      onSubmitted: (_) {
        submit();
        if (focus.hasFocus) widget.onSubmitted?.call();
      },
    ),
    optionsViewBuilder: (context, select, options) {
      final names = options.toList();
      return Align(alignment: Alignment.topLeft, child: Material(elevation: 4,
        child: SizedBox(width: 300, child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 240),
          child: ListView.builder(shrinkWrap: true, padding: EdgeInsets.zero,
            itemCount: names.length,
            itemBuilder: (context, index) => ListTile(
              selected: AutocompleteHighlightedOption.of(context) == index,
              title: Text(names[index]), onTap: () => select(names[index]),
            ),
          ),
        )),
      ));
    },
  );
}
