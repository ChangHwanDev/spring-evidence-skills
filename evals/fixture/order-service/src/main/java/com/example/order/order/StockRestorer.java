package com.example.order.order;

import com.example.order.product.Product;
import com.example.order.product.ProductRepository;
import org.springframework.stereotype.Component;

@Component
public class StockRestorer {

    private final ProductRepository productRepository;

    public StockRestorer(ProductRepository productRepository) {
        this.productRepository = productRepository;
    }

    public void restore(PurchaseOrder order, int quantity) {
        Product product = productRepository.findById(order.getProductId())
                .orElseThrow(() -> new IllegalStateException("product not found: " + order.getProductId()));
        product.increase(quantity);
    }
}
