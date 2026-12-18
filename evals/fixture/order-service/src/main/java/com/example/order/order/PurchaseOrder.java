package com.example.order.order;

import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

@Entity
@Table(name = "purchase_order")
public class PurchaseOrder {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    private Long productId;

    private int quantity;

    private int canceledQuantity;

    @Enumerated(EnumType.STRING)
    private OrderStatus status;

    protected PurchaseOrder() {
    }

    public PurchaseOrder(Long productId, int quantity) {
        this.productId = productId;
        this.quantity = quantity;
        this.status = OrderStatus.ORDERED;
    }

    public void cancelPartially(int cancelQuantity) {
        if (status == OrderStatus.CANCELED) {
            throw new IllegalStateException("already canceled");
        }
        if (cancelQuantity <= 0 || cancelQuantity > remainingQuantity()) {
            throw new IllegalArgumentException("invalid cancel quantity");
        }
        canceledQuantity += cancelQuantity;
        status = canceledQuantity == quantity ? OrderStatus.CANCELED : OrderStatus.PARTIALLY_CANCELED;
    }

    public void cancelAll() {
        if (status == OrderStatus.CANCELED) {
            throw new IllegalStateException("already canceled");
        }
        status = OrderStatus.CANCELED;
    }

    public int remainingQuantity() {
        return quantity - canceledQuantity;
    }

    public Long getId() {
        return id;
    }

    public Long getProductId() {
        return productId;
    }

    public int getQuantity() {
        return quantity;
    }

    public int getCanceledQuantity() {
        return canceledQuantity;
    }

    public OrderStatus getStatus() {
        return status;
    }
}
