package com.example.order.order;

import static org.assertj.core.api.Assertions.assertThat;

import com.example.order.product.Product;
import jakarta.persistence.EntityManager;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.transaction.annotation.Transactional;

@SpringBootTest
@Transactional
class ProductOrderSummaryMapperTest {

    @Autowired
    EntityManager em;

    @Autowired
    ProductOrderSummaryMapper mapper;

    @Test
    void 상품의_주문_수량과_취소_수량과_활성_주문_수를_집계한다() {
        Product shirt = persistProduct("셔츠");

        persistOrder(shirt, 5);

        PurchaseOrder partiallyCanceled = persistOrder(shirt, 4);
        partiallyCanceled.cancelPartially(1);

        PurchaseOrder canceled = persistOrder(shirt, 3);
        canceled.cancelAll();

        PurchaseOrder partiallyThenCanceled = persistOrder(shirt, 10);
        partiallyThenCanceled.cancelPartially(3);
        partiallyThenCanceled.cancelAll();

        em.flush();

        ProductOrderSummary summary = mapper.findByProductId(shirt.getId());

        assertThat(summary).isNotNull();
        assertThat(summary.productId()).isEqualTo(shirt.getId());
        assertThat(summary.productName()).isEqualTo("셔츠");
        // 5 + 4 + 3 + 10, 취소된 주문 포함 (D2)
        assertThat(summary.orderedQuantity()).isEqualTo(22L);
        // 0 + 1 + 3(전체 취소는 전량) + 10(부분 취소 후 전체 취소도 전량) (D1)
        assertThat(summary.canceledQuantity()).isEqualTo(14L);
        // ORDERED 1건 + PARTIALLY_CANCELED 1건
        assertThat(summary.activeOrderCount()).isEqualTo(2L);
    }

    @Test
    void 주문이_없는_상품은_수치를_모두_0으로_준다() {
        Product empty = persistProduct("양말");
        em.flush();

        ProductOrderSummary summary = mapper.findByProductId(empty.getId());

        assertThat(summary).isNotNull();
        assertThat(summary.productId()).isEqualTo(empty.getId());
        assertThat(summary.productName()).isEqualTo("양말");
        assertThat(summary.orderedQuantity()).isZero();
        assertThat(summary.canceledQuantity()).isZero();
        assertThat(summary.activeOrderCount()).isZero();
    }

    @Test
    void 없는_상품이면_null을_준다() {
        Product existing = persistProduct("모자");
        em.flush();

        ProductOrderSummary summary = mapper.findByProductId(existing.getId() + 1000);

        assertThat(summary).isNull();
    }

    @Test
    void 다른_상품의_주문은_섞이지_않는다() {
        Product shirt = persistProduct("셔츠");
        Product pants = persistProduct("바지");

        persistOrder(shirt, 2);
        PurchaseOrder pantsCanceled = persistOrder(pants, 7);
        pantsCanceled.cancelAll();
        persistOrder(pants, 1);

        em.flush();

        ProductOrderSummary shirtSummary = mapper.findByProductId(shirt.getId());
        ProductOrderSummary pantsSummary = mapper.findByProductId(pants.getId());

        assertThat(shirtSummary.productName()).isEqualTo("셔츠");
        assertThat(shirtSummary.orderedQuantity()).isEqualTo(2L);
        assertThat(shirtSummary.canceledQuantity()).isZero();
        assertThat(shirtSummary.activeOrderCount()).isEqualTo(1L);

        assertThat(pantsSummary.productName()).isEqualTo("바지");
        assertThat(pantsSummary.orderedQuantity()).isEqualTo(8L);
        assertThat(pantsSummary.canceledQuantity()).isEqualTo(7L);
        assertThat(pantsSummary.activeOrderCount()).isEqualTo(1L);
    }

    private Product persistProduct(String name) {
        Product product = new Product(name, 100);
        em.persist(product);
        return product;
    }

    private PurchaseOrder persistOrder(Product product, int quantity) {
        PurchaseOrder order = new PurchaseOrder(product.getId(), quantity);
        em.persist(order);
        return order;
    }
}
