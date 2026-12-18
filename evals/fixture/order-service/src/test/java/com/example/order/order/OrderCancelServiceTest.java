package com.example.order.order;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.BDDMockito.given;

import com.example.order.product.Product;
import com.example.order.product.ProductRepository;
import java.util.Optional;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.Mockito;
import org.springframework.test.util.ReflectionTestUtils;

class OrderCancelServiceTest {

    private final PurchaseOrderRepository orderRepository = Mockito.mock(PurchaseOrderRepository.class);
    private final ProductRepository productRepository = Mockito.mock(ProductRepository.class);
    private final OrderCancelService service =
            new OrderCancelService(orderRepository, new StockRestorer(productRepository));

    private Product product;
    private PurchaseOrder order;

    @BeforeEach
    void setUp() {
        product = new Product("셔츠", 0);
        ReflectionTestUtils.setField(product, "id", 1L);
        order = new PurchaseOrder(1L, 10);
        ReflectionTestUtils.setField(order, "id", 100L);
        given(productRepository.findById(1L)).willReturn(Optional.of(product));
        given(orderRepository.findById(100L)).willReturn(Optional.of(order));
    }

    @Test
    void 부분_취소하면_취소한_수량만큼_재고가_돌아온다() {
        service.cancelPartially(100L, 3);

        assertThat(product.getStock()).isEqualTo(3);
        assertThat(order.getStatus()).isEqualTo(OrderStatus.PARTIALLY_CANCELED);
    }

    @Test
    void 전체_취소하면_주문_수량만큼_재고가_돌아온다() {
        service.cancelAll(100L);

        assertThat(product.getStock()).isEqualTo(10);
        assertThat(order.getStatus()).isEqualTo(OrderStatus.CANCELED);
    }
}
