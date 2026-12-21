package com.example.order.api;

public record CancelResult(Long orderId, int restoredQuantity) {
}
