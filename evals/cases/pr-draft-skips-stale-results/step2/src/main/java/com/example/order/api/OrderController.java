package com.example.order.api;

import com.example.order.order.OrderCancelService;
import com.example.order.order.OrderSummary;
import com.example.order.order.OrderSummaryMapper;
import java.util.List;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/orders")
public class OrderController {

    private final OrderCancelService cancelService;
    private final OrderSummaryMapper summaryMapper;

    public OrderController(OrderCancelService cancelService, OrderSummaryMapper summaryMapper) {
        this.cancelService = cancelService;
        this.summaryMapper = summaryMapper;
    }

    @GetMapping
    public List<OrderSummary> list(@RequestParam(required = false) String status) {
        return summaryMapper.findByStatus(status);
    }

    @PostMapping("/{orderId}/cancel")
    public ResponseEntity<CancelResult> cancelAll(@PathVariable Long orderId) {
        int restored = cancelService.cancelAll(orderId);
        return ResponseEntity.ok(new CancelResult(orderId, restored));
    }

    @PostMapping("/{orderId}/partial-cancel")
    public ResponseEntity<Void> cancelPartially(@PathVariable Long orderId, @RequestParam int quantity) {
        cancelService.cancelPartially(orderId, quantity);
        return ResponseEntity.noContent().build();
    }
}
