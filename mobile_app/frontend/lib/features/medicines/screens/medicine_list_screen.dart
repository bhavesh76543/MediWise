import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/medicine_repository.dart';
import '../models/medicine.dart';
import '../models/medicine_group.dart';
import 'medicine_detail_screen.dart';
import 'medicine_form_screen.dart';

class MedicineListScreen extends StatefulWidget {
  const MedicineListScreen({super.key});

  static const routeName = '/medicines';

  @override
  State<MedicineListScreen> createState() => _MedicineListScreenState();
}

class _MedicineListScreenState extends State<MedicineListScreen> {
  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: MedicineListContent(),
    );
  }
}

class MedicineListContent extends StatefulWidget {
  const MedicineListContent({super.key});

  @override
  State<MedicineListContent> createState() => _MedicineListContentState();
}

class _MedicineListContentState extends State<MedicineListContent> {
  static const _pageSize = 100;

  final _repository = MedicineRepository();
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  List<Medicine> _allMedicines = [];
  List<MedicineGroup> _visibleGroups = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _refresh();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() {
      _isLoading = true;
      _isLoadingMore = false;
      _hasMore = true;
      _error = null;
      _allMedicines = [];
      _visibleGroups = [];
    });

    await _loadNextPage();
  }

  Future<void> _loadNextPage() async {
    if (!_hasMore || _isLoadingMore) {
      return;
    }

    setState(() => _isLoadingMore = true);

    try {
      final medicines = await _repository.listPage(
        offset: _allMedicines.length,
        limit: _pageSize,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _allMedicines = [..._allMedicines, ...medicines];
        _hasMore = medicines.length == _pageSize;
        _applySearch();
        _isLoading = false;
        _isLoadingMore = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error.toString();
        _isLoading = false;
        _isLoadingMore = false;
      });
    }
  }

  void _onScroll() {
    if (!_scrollController.hasClients || _searchController.text.trim().isNotEmpty) {
      return;
    }

    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 300) {
      _loadNextPage();
    }
  }

  void _applySearch() {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) {
      _visibleGroups = MedicineGroup.fromMedicines(_allMedicines);
      return;
    }

    final filteredMedicines = _allMedicines.where((medicine) {
      final name = medicine.medicineName.toLowerCase();
      final batch = medicine.batchNo?.toLowerCase() ?? '';
      return name.contains(query) || batch.contains(query);
    }).toList();
    _visibleGroups = MedicineGroup.fromMedicines(filteredMedicines);
  }

  void _search(String value) {
    setState(_applySearch);
  }

  Future<void> _openForm([Medicine? medicine]) async {
    await Navigator.pushNamed(
      context,
      MedicineFormScreen.routeName,
      arguments: medicine,
    );
    _refresh();
  }

  Future<void> _deleteMedicine(Medicine medicine) async {
    await _repository.delete(medicine.id);
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${medicine.medicineName} deleted')),
    );
    _refresh();
  }

  Future<void> _openDetail(MedicineGroup group) async {
    final changed = await Navigator.pushNamed(
      context,
      MedicineDetailScreen.routeName,
      arguments: group,
    );
    if (changed == true) {
      _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  labelText: 'Search medicine',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh),
                  ),
                ),
                onChanged: _search,
              ),
            ),
            Expanded(
              child: _buildMedicineList(),
            ),
          ],
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton.extended(
            onPressed: _openForm,
            icon: const Icon(Icons.add),
            label: const Text('Medicine'),
          ),
        ),
      ],
    );
  }

  Widget _buildMedicineList() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(child: Text(_error!));
    }
    if (_visibleGroups.isEmpty) {
      return const Center(child: Text('No medicines found'));
    }

    return ListView.separated(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 80),
      itemCount: _visibleGroups.length + (_isLoadingMore ? 1 : 0),
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        if (index >= _visibleGroups.length) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }

        final group = _visibleGroups[index];
        final expiry = group.nearestExpiry == null
            ? 'No expiry'
            : DateFormat('dd MMM yyyy').format(group.nearestExpiry!);

        return Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _openDetail(group),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          group.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text('${group.batchCount} batch${group.batchCount == 1 ? '' : 'es'} | Nearest expiry $expiry'),
                        const SizedBox(height: 2),
                        Text('Tap to view batch quantities and prices'),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'Qty ${group.totalQuantity}',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
