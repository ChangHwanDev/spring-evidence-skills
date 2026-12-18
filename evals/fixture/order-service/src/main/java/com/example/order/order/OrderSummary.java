package com.example.order.order;

public record OrderSummary(Long orderId, String productName, int quantity, int canceledQuantity, String status) {
}
