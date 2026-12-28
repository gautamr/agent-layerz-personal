package com.example.shop.orders

import kotlinx.serialization.Serializable

@Serializable
data class OrderDto(
    var id: String,
    var status: String, // "pending" | "paid" | "shipped" | "cancelled"
    var totalAmount: Double, // euros
    var shippedAt: String? = null,
)
