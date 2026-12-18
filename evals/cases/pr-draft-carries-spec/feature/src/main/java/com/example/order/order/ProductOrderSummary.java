package com.example.order.order;

public record ProductOrderSummary(
        Long productId,
        String productName,
        long orderedQuantity,
        long canceledQuantity,
        long activeOrderCount) {
}
