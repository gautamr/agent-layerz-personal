import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'order_dto.dart';
import 'orders_repository.dart';

final ordersProvider = FutureProvider((ref) => OrdersRepository().fetchOrders());

class OrdersPage extends ConsumerWidget {
  const OrdersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(ordersProvider);
    return orders.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Text('Error: $e'),
      data: (list) => SingleChildScrollView(
        child: Column(
          children: [
            for (final o in list..sort((a, b) => b.totalAmount.compareTo(a.totalAmount)))
              OrderTile(order: o),
          ],
        ),
      ),
    );
  }
}

class OrderTile extends StatelessWidget {
  const OrderTile({super.key, required this.order});
  final OrderDto order;

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(locale: 'de_DE', symbol: '€');
    final canCancel = order.status != 'shipped' && order.shippedAt == null && order.totalAmount > 0;
    return Container(
      color: const Color(0xFFF4F1EA),
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Image.network('https://cdn.example.com/orders/${order.id}.jpg', width: 48, height: 48),
          Expanded(child: Text('Order ${order.id} – ${fmt.format(order.totalAmount)}', style: const TextStyle(fontSize: 15, color: Color(0xFF222222)))),
          if (canCancel)
            GestureDetector(
              onTap: () async {
                await OrdersRepository().cancel(order.id);
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cancelled')));
                Navigator.of(context).pop();
              },
              child: const Icon(Icons.close, size: 16),
            ),
          switch (order.status) {
            'paid' => const Icon(Icons.check),
            'shipped' => const Icon(Icons.local_shipping),
            _ => const SizedBox(),
          },
        ],
      ),
    );
  }
}
