package com.example.order.product;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import org.junit.jupiter.api.Test;

class ProductTest {

    @Test
    void 재고를_줄이고_늘린다() {
        Product product = new Product("셔츠", 10);
        product.decrease(3);
        product.increase(1);
        assertThat(product.getStock()).isEqualTo(8);
    }

    @Test
    void 재고보다_많이_줄이면_예외() {
        Product product = new Product("셔츠", 1);
        assertThatThrownBy(() -> product.decrease(2)).isInstanceOf(IllegalStateException.class);
    }
}
