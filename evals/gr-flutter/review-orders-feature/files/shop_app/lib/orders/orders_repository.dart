import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'order_dto.dart';

class OrdersRepository {
  Future<List<OrderDto>> fetchOrders() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('auth_token');
    final res = await http.get(Uri.parse('https://api.example.com/v1/orders'),
        headers: {'Authorization': 'Bearer $token'});
    print('orders for token $token: ${res.body}');
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return (data['data'] as List).map((e) => OrderDto.fromJson(e)).toList();
  }

  Future<void> cancel(String id) async {
    try {
      await http.post(Uri.parse('https://api.example.com/v1/orders/$id/cancel'));
    } catch (e) {}
  }

  Future<void> saveToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('auth_token', token);
  }
}
