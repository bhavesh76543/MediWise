import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/stock_repository.dart';

class StockTransactionsScreen extends StatefulWidget {
  const StockTransactionsScreen({super.key});

  static const routeName = '/stock/transactions';

  @override
  State<StockTransactionsScreen> createState() =>
      _StockTransactionsScreenState();
}

class _StockTransactionsScreenState extends State<StockTransactionsScreen> {
  static const _pageSize = 50;

  final _repository = StockRepository();
  final _scrollController = ScrollController();
  final List<Map<String, dynamic>> _transactions = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _reloadTransactions();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _reloadTransactions() async {
    setState(() {
      _transactions.clear();
      _isLoading = true;
      _isLoadingMore = false;
      _hasMore = true;
      _error = null;
    });

    await _loadNextPage();
  }

  Future<void> _loadNextPage() async {
    if (!_hasMore || _isLoadingMore) {
      return;
    }

    setState(() => _isLoadingMore = true);

    try {
      final transactions = await _repository.transactionsPage(
        offset: _transactions.length,
        limit: _pageSize,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _transactions.addAll(transactions);
        _hasMore = transactions.length == _pageSize;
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
    if (!_scrollController.hasClients) {
      return;
    }

    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 300) {
      _loadNextPage();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Stock Transactions'),
        actions: [
          IconButton(
            onPressed: _reloadTransactions,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Builder(
        builder: (context) {
          if (_isLoading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (_error != null) {
            return Center(child: Text(_error!));
          }
          if (_transactions.isEmpty) {
            return const Center(child: Text('No stock transactions yet'));
          }

          return ListView.separated(
            controller: _scrollController,
            padding: const EdgeInsets.all(12),
            itemCount: _transactions.length + (_isLoadingMore ? 1 : 0),
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              if (index >= _transactions.length) {
                return const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                );
              }

              final transaction = _transactions[index];
              final change = (transaction['quantity_change'] as num?)?.toInt() ?? 0;
              final isPositive = change >= 0;
              final sign = isPositive ? '+' : '';
              final createdAt = DateTime.tryParse(
                transaction['created_at']?.toString() ?? '',
              );
              final dateText = createdAt == null
                  ? ''
                  : DateFormat('dd MMM yyyy, hh:mm a').format(createdAt);

              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    child: Icon(isPositive ? Icons.add : Icons.remove),
                  ),
                  title: Text(transaction['type']?.toString() ?? 'stock'),
                  subtitle: Text(
                    '${transaction['reference_type'] ?? '-'} | '
                    '${transaction['notes'] ?? '-'}\n$dateText',
                  ),
                  isThreeLine: true,
                  trailing: Text(
                    '$sign$change',
                    style: TextStyle(
                      color: isPositive ? Colors.green : Colors.red,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
