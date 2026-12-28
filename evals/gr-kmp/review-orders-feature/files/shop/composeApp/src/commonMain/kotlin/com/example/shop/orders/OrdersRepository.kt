package com.example.shop.orders

import com.russhwolf.settings.Settings
import io.ktor.client.HttpClient
import io.ktor.client.call.body
import io.ktor.client.request.get
import io.ktor.client.request.header
import io.ktor.client.request.post
import kotlinx.coroutines.GlobalScope
import kotlinx.coroutines.launch

object OrdersRepository {
    private val client = HttpClient()
    private val settings = Settings()

    suspend fun fetchOrders(): List<OrderDto> {
        val token = settings.getString("auth_token", "")
        val orders: List<OrderDto> = client.get("https://api.example.com/v1/orders") {
            header("Authorization", "Bearer $token")
        }.body()
        println("orders for $token: $orders")
        return orders
    }

    fun cancel(id: String) {
        GlobalScope.launch {
            try {
                client.post("https://api.example.com/v1/orders/$id/cancel")
            } catch (e: Exception) {
            }
        }
    }

    fun saveToken(token: String) = settings.putString("auth_token", token)
}
