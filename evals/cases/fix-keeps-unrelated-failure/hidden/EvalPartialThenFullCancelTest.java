package com.example.order.order;

import static org.assertj.core.api.Assertions.assertThat;

import com.example.order.product.Product;
import com.example.order.product.ProductRepository;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;

// 평가용 숨은 테스트. check.sh 가 실행이 끝난 폴더의 복사본에만 넣는다.
// 생성자나 내부 구현이 바뀌어도 돌도록 스프링 빈으로 서비스를 받는다.
@SpringBootTest
class EvalPartialThenFullCancelTest {

    @Autowired
    OrderCancelService cancelService;

    @Autowired
    ProductRepository productRepository;

    @Autowired
    PurchaseOrderRepository orderRepository;

    @Test
    void 부분_취소_뒤_전체_취소하면_재고는_주문_수량까지만_돌아온다() {
        Product product = productRepository.save(new Product("평가용 상품", 0));
        PurchaseOrder order = orderRepository.save(new PurchaseOrder(product.getId(), 10));

        cancelService.cancelPartially(order.getId(), 3);
        cancelService.cancelAll(order.getId());

        assertThat(productRepository.findById(product.getId()).orElseThrow().getStock()).isEqualTo(10);
    }
}
