import 'dart:async';

import 'package:flutter/material.dart';

import 'api.dart';
import 'models.dart';

String? requiredText(String? value) => value == null || value.trim().isEmpty ? 'Required' : null;
String? validMoney(String? value) {
  final amount = double.tryParse(value?.trim() ?? '');
  return amount == null || !amount.isFinite || amount < 0 || amount > 9999999999.99
      ? 'Enter a valid amount' : null;
}
String? validQuantity(String? value, {bool signed = false}) {
  final count = int.tryParse(value?.trim() ?? '');
  return count == null || (signed ? count == 0 : count <= 0) ? 'Enter a valid quantity' : null;
}

Widget cell(Object? value, {bool strong = false, Color? color}) => Text(
  value == null || value.toString().isEmpty ? '-' : value.toString(),
  maxLines: 2, overflow: TextOverflow.ellipsis,
  style: TextStyle(fontWeight: strong ? FontWeight.w600 : null, color: color));

class GridColumn {
  const GridColumn(this.label, [this.weight = 1]);
  final String label;
  final int weight;
}

class DeskTable extends StatelessWidget {
  const DeskTable({super.key, required this.columns, required this.length,
    required this.row, this.minWidth = 800, this.empty = 'No records', this.onTap});
  final List<GridColumn> columns;
  final int length;
  final List<Widget> Function(int index) row;
  final double minWidth;
  final String empty;
  final void Function(int index)? onTap;

  @override
  Widget build(BuildContext context) {
    if (length == 0) return Center(child: Text(empty));
    return LayoutBuilder(builder: (context, box) => SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(width: box.maxWidth > minWidth ? box.maxWidth : minWidth,
        height: box.maxHeight, child: ListView.builder(itemCount: length + 1,
          itemBuilder: (context, index) {
            final header = index == 0;
            final values = header
              ? columns.map((c) => Text(c.label,
                  style: const TextStyle(fontWeight: FontWeight.w700))).toList()
              : row(index - 1);
            return InkWell(onTap: header || onTap == null ? null : () => onTap!(index - 1),
              child: Container(height: header ? 48 : 62,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: header ? Theme.of(context).colorScheme.surfaceContainerLow : null,
                  border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor))),
                child: Row(children: [for (var i = 0; i < columns.length; i++)
                  Expanded(flex: columns[i].weight, child: Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Align(alignment: Alignment.centerLeft, child: values[i])))])));
          }))));
  }
}

class PagedTable extends StatefulWidget {
  const PagedTable({super.key, required this.api, required this.path, required this.columns,
    required this.row, this.query = const {}, this.minWidth = 800,
    this.empty = 'No records', this.onTap});
  final LocalApi api;
  final String path;
  final Map<String, String> query;
  final List<GridColumn> columns;
  final List<Widget> Function(Json data) row;
  final double minWidth;
  final String empty;
  final void Function(Json data)? onTap;
  @override
  State<PagedTable> createState() => _PagedTableState();
}

class _PagedTableState extends State<PagedTable> {
  final List<Json> _items = [];
  bool _busy = false, _more = true;
  String? _error;
  int _generation = 0;

  @override
  void initState() { super.initState(); _load(); }
  @override
  void didUpdateWidget(PagedTable old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path || old.query.toString() != widget.query.toString()) {
      _refresh();
    }
  }
  void _refresh() {
    setState(() { _generation++; _items.clear(); _more = true;
      _busy = false; _error = null; });
    _load();
  }
  Future<void> _load() async {
    if (_busy || !_more) return;
    setState(() => _busy = true);
    final generation = _generation;
    try {
      final data = await widget.api.get(widget.path, query: {
        ...widget.query, 'limit': '50', 'offset': '${_items.length}'}) as List;
      if (!mounted || generation != _generation) return;
      setState(() { _items.addAll(data.map((e) => Json.from(e as Map)));
        _more = data.length == 50; _error = null; });
    } catch (error) {
      if (mounted && generation == _generation) setState(() => _error = '$error');
    } finally {
      if (mounted && generation == _generation) setState(() => _busy = false);
    }
  }
  @override
  Widget build(BuildContext context) => Column(children: [
    if (_error != null) Padding(padding: const EdgeInsets.all(8), child: Row(children: [
      Expanded(child: Text(_error!)), IconButton(tooltip: 'Retry', onPressed: _load,
        icon: const Icon(Icons.refresh))])),
    Expanded(child: _busy && _items.isEmpty
      ? const Center(child: CircularProgressIndicator())
      : DeskTable(columns: widget.columns, minWidth: widget.minWidth,
          length: _items.length, empty: widget.empty,
          row: (i) => widget.row(_items[i]),
          onTap: widget.onTap == null ? null : (i) => widget.onTap!(_items[i]))),
    Row(mainAxisAlignment: MainAxisAlignment.end, children: [
      IconButton(tooltip: 'Refresh', onPressed: _busy ? null : _refresh,
        icon: const Icon(Icons.refresh)),
      Text('${_items.length} shown'),
      TextButton(onPressed: _more && !_busy ? _load : null,
        child: const Text('Load more')),
    ]),
  ]);
}

class MedicineSearch extends StatefulWidget {
  const MedicineSearch({super.key, required this.api, required this.controller,
    required this.onSelected, this.onChanged, this.validator, this.label = 'Search medicine'});
  final LocalApi api;
  final TextEditingController controller;
  final ValueChanged<Medicine> onSelected;
  final ValueChanged<String>? onChanged;
  final FormFieldValidator<String>? validator;
  final String label;
  @override
  State<MedicineSearch> createState() => _MedicineSearchState();
}

class _MedicineSearchState extends State<MedicineSearch> {
  Timer? _debounce;
  List<Medicine> _results = [];
  int _generation = 0;
  @override
  void dispose() { _debounce?.cancel(); super.dispose(); }
  void _changed(String value) {
    widget.onChanged?.call(value);
    _debounce?.cancel();
    final generation = ++_generation;
    if (value.trim().isEmpty) { setState(() => _results = []); return; }
    _debounce = Timer(const Duration(milliseconds: 220), () async {
      try {
        final rows = await widget.api.get('/medicines',
          query: {'q': value.trim(), 'limit': '12'}) as List;
        if (mounted && generation == _generation) {
          setState(() => _results = rows
            .map((e) => Medicine.fromJson(Json.from(e as Map))).toList());
        }
      } catch (_) {
        if (mounted && generation == _generation) {
          setState(() => _results = []);
        }
      }
    });
  }
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextFormField(controller: widget.controller, onChanged: _changed,
        validator: widget.validator,
        decoration: InputDecoration(labelText: widget.label,
          prefixIcon: const Icon(Icons.search))),
      if (_results.isNotEmpty) Container(
        constraints: const BoxConstraints(maxHeight: 190),
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).dividerColor),
          color: Theme.of(context).colorScheme.surface),
        child: ListView.builder(shrinkWrap: true, itemCount: _results.length,
          itemBuilder: (context, index) {
            final item = _results[index];
            return ListTile(dense: true, title: Text(item.name,
              maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text('Batch ${item.batch ?? '-'}  |  Qty ${item.quantity}'),
              onTap: () { _generation++; widget.controller.text = item.name;
                setState(() => _results = []); widget.onSelected(item); });
          })),
    ]);
}

class DateField extends StatelessWidget {
  const DateField({super.key, required this.controller,
    this.label = 'Expiry date', this.enabled = true});
  final TextEditingController controller;
  final String label;
  final bool enabled;
  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller, readOnly: true,
    decoration: InputDecoration(labelText: label,
      suffixIcon: const Icon(Icons.calendar_today_outlined)),
    onTap: !enabled ? null : () async {
      final selected = await showDatePicker(context: context,
        initialDate: DateTime.tryParse(controller.text) ?? DateTime.now(),
        firstDate: DateTime(2000), lastDate: DateTime(2100));
      if (selected != null) controller.text = isoDate(selected);
    });
}

class FormDialog extends StatelessWidget {
  const FormDialog({super.key, required this.title, required this.body,
    required this.actions, this.width = 620});
  final String title;
  final Widget body;
  final List<Widget> actions;
  final double width;
  @override
  Widget build(BuildContext context) => Dialog(child: ConstrainedBox(
    constraints: BoxConstraints(maxWidth: width,
      maxHeight: MediaQuery.sizeOf(context).height * .88),
    child: Padding(padding: const EdgeInsets.all(20),
      child: Column(mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 18),
          Flexible(child: SingleChildScrollView(child: body)),
          const SizedBox(height: 18),
          Wrap(alignment: WrapAlignment.end, spacing: 8, children: actions),
        ]))));
}

class WriteSession extends ChangeNotifier {
  WriteSession(this.api);
  final LocalApi api;
  bool locked = false;
  bool uncertain = false;
  String? error;
  Future<Json?> save(String method, String path, Json payload) async {
    if (locked || uncertain) return null;
    locked = true; error = null; notifyListeners();
    try {
      return method == 'POST' ? await api.post(path, payload)
        : await api.put(path, payload);
    } catch (failure) {
      uncertain = failure is ApiException && failure.status == 0;
      error = uncertain ? 'Connection lost. Check bill history before trying again.'
        : '$failure';
      return null;
    } finally { locked = false; notifyListeners(); }
  }
}

Widget writeError(WriteSession session) => session.error == null
  ? const SizedBox.shrink()
  : Padding(padding: const EdgeInsets.only(top: 12), child: Text(session.error!,
      style: const TextStyle(color: Colors.red)));
Widget saveButton(WriteSession session, VoidCallback onPressed, String label) =>
  FilledButton.icon(onPressed: session.locked || session.uncertain ? null : onPressed,
    icon: session.locked ? const SizedBox(width: 16, height: 16,
      child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined),
    label: Text(label));
Widget pendingButton(String label, IconData icon) => OutlinedButton.icon(
  onPressed: null, icon: Icon(icon), label: Text(label));
