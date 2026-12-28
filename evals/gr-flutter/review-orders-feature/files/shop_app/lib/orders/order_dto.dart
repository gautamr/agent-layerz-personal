class OrderDto {
  OrderDto({required this.id, required this.status, required this.totalAmount, required this.items, this.shippedAt});
  String id;
  String status; // "pending" | "paid" | "shipped" | "cancelled"
  double totalAmount; // euros
  List<Map<String, dynamic>> items;
  String? shippedAt;

  factory OrderDto.fromJson(Map<String, dynamic> j) => OrderDto(
        id: j['id'] as String,
        status: j['status'] as String,
        totalAmount: (j['total_amount'] as num).toDouble(),
        items: (j['items'] as List).cast<Map<String, dynamic>>(),
        shippedAt: j['shipped_at'] as String?,
      );
}
