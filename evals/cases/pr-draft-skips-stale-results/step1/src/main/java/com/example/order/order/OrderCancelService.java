package com.example.order.order;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class OrderCancelService {

    private final PurchaseOrderRepository orderRepository;
    private final StockRestorer stockRestorer;

    public OrderCancelService(PurchaseOrderRepository orderRepository, StockRestorer stockRestorer) {
        this.orderRepository = orderRepository;
        this.stockRestorer = stockRestorer;
    }

    @Transactional
    public void cancelPartially(Long orderId, int cancelQuantity) {
        PurchaseOrder order = find(orderId);
        order.cancelPartially(cancelQuantity);
        stockRestorer.restore(order, cancelQuantity);
    }

    @Transactional
    public int cancelAll(Long orderId) {
        PurchaseOrder order = find(orderId);
        order.cancelAll();
        stockRestorer.restore(order, order.getQuantity());
        return order.getQuantity();
    }

    private PurchaseOrder find(Long orderId) {
        return orderRepository.findById(orderId)
                .orElseThrow(() -> new IllegalArgumentException("order not found: " + orderId));
    }
}
