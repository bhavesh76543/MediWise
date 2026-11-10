import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mediwise_pc/features/medicines/models/medicine.dart';

class StockQuantityInput extends StatefulWidget {
  const StockQuantityInput({super.key, required this.controller, required this.label,
    required this.onFactorChanged, this.medicine, this.allowZero = false, this.signed = false,
    this.focusNode, this.onUnitSelected});
  final VoidCallback? onUnitSelected;
  final FocusNode? focusNode;
  final TextEditingController controller;
  final String label;
  final Medicine? medicine;
  final ValueChanged<int> onFactorChanged;
  final bool allowZero;
  final bool signed;

  @override
  State<StockQuantityInput> createState() => _StockQuantityInputState();
}

class _StockQuantityInputState extends State<StockQuantityInput> {
  final unitFocus = FocusNode();
  String? unit;
  Map<String, int> get units => widget.medicine?.quantityUnits ?? {'unit': 1};
  String get chosen => units.containsKey(unit) ? unit! : units.keys.first;

  void _advanceQuantity() {
    if (units.length == 1 && widget.onUnitSelected != null) {
      widget.onUnitSelected!();
    } else {
      unitFocus.requestFocus();
    }
  }

  @override
  void dispose() {
    unitFocus.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant StockQuantityInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.medicine?.id != widget.medicine?.id) unit = null;
  }

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.enter): _advanceQuantity,
            const SingleActivator(LogicalKeyboardKey.numpadEnter): _advanceQuantity,
          },
          child: TextFormField(
          controller: widget.controller,
          focusNode: widget.focusNode,
          textInputAction: TextInputAction.next,
          onEditingComplete: _advanceQuantity,
          keyboardType: const TextInputType.numberWithOptions(signed: true),
          decoration: InputDecoration(labelText: widget.label),
          onChanged: (_) => setState(() {}),
          validator: (text) {
            final value = int.tryParse(text?.trim() ?? '');
            final base = value == null ? null : value * units[chosen]!;
            if (base == null || base < (widget.signed ? -2147483648 : 0) || base > 2147483647 ||
                (!widget.allowZero && base == 0)) {
              return 'Enter a valid ${widget.signed ? 'nonzero' : 'positive'} quantity';
            }
            return null;
          },
        ))),
        const SizedBox(width: 12),
        SizedBox(width: 125, child: DropdownButtonFormField<String>(
          focusNode: unitFocus,
          isExpanded: true,
          key: ValueKey('${widget.medicine?.id}:$chosen'),
          initialValue: chosen,
          decoration: const InputDecoration(labelText: 'Unit'),
          items: units.keys.map((key) => DropdownMenuItem(value: key, child: Text(key))).toList(),
          onChanged: (value) {
            if (value == null) return;
            final oldFactor = units[chosen]!;
            final base = (int.tryParse(widget.controller.text.trim()) ?? 0) * oldFactor;
            final factor = units[value]!;
            setState(() {
              unit = value;
              // Preserve the physical quantity when it is a whole pack.
              widget.controller.text = base % factor == 0 ? '${base ~/ factor}' : '1';
            });
            widget.onFactorChanged(factor);
            widget.onUnitSelected?.call();
          },
        )),
      ]),
      if (units[chosen]! > 1) Padding(padding: const EdgeInsets.only(top: 6),
        child: Text('Total: ${(int.tryParse(widget.controller.text.trim()) ?? 0) * units[chosen]!} ${widget.medicine!.baseUnit}')),
    ]);
}
