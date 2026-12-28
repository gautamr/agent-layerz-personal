package com.example.shop.orders

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

@Composable
fun OrdersScreen(onClose: () -> Unit) {
    var orders by remember { mutableStateOf(listOf<OrderDto>()) }
    LaunchedEffect(Unit) { orders = OrdersRepository.fetchOrders() }
    Column(Modifier.verticalScroll(rememberScrollState())) {
        orders.sortedByDescending { it.totalAmount }.forEach { o -> OrderRow(o, onClose) }
    }
}

@Composable
fun OrderRow(order: OrderDto, onClose: () -> Unit) {
    val canCancel = order.status != "shipped" && order.shippedAt == null && order.totalAmount > 0
    Row(Modifier.padding(12.dp)) {
        Text("Order ${order.id} – ${"%.2f".format(order.totalAmount)} €", fontSize = 15.sp, color = Color(0xFF222222))
        if (canCancel) {
            Text("x", Modifier.clickable {
                OrdersRepository.cancel(order.id)
                onClose()
            })
        }
        when (order.status) {
            "paid" -> Text("✓")
            "shipped" -> Text("🚚")
            else -> {}
        }
    }
}
