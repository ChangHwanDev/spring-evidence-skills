package com.example.order.api;

import com.example.order.order.ProductOrderSummary;
import com.example.order.order.ProductOrderSummaryMapper;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class ProductOrderSummaryController {

    private final ProductOrderSummaryMapper summaryMapper;

    public ProductOrderSummaryController(ProductOrderSummaryMapper summaryMapper) {
        this.summaryMapper = summaryMapper;
    }

    @GetMapping("/products/{productId}/order-summary")
    public ResponseEntity<ProductOrderSummary> summary(@PathVariable Long productId) {
        ProductOrderSummary summary = summaryMapper.findByProductId(productId);
        if (summary == null) {
            return ResponseEntity.notFound().build();
        }
        return ResponseEntity.ok(summary);
    }
}
