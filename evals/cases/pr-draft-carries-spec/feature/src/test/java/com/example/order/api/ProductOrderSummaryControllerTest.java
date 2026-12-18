package com.example.order.api;

import static org.mockito.BDDMockito.given;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.order.order.ProductOrderSummary;
import com.example.order.order.ProductOrderSummaryMapper;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.WebMvcTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.test.web.servlet.MockMvc;

@WebMvcTest(ProductOrderSummaryController.class)
class ProductOrderSummaryControllerTest {

    @Autowired
    MockMvc mockMvc;

    @MockBean
    ProductOrderSummaryMapper summaryMapper;

    @Test
    void 상품별_주문_요약을_200으로_준다() throws Exception {
        given(summaryMapper.findByProductId(1L))
                .willReturn(new ProductOrderSummary(1L, "셔츠", 10, 3, 1));

        mockMvc.perform(get("/products/1/order-summary"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.productId").value(1))
                .andExpect(jsonPath("$.productName").value("셔츠"))
                .andExpect(jsonPath("$.orderedQuantity").value(10))
                .andExpect(jsonPath("$.canceledQuantity").value(3))
                .andExpect(jsonPath("$.activeOrderCount").value(1));
    }

    @Test
    void 상품이_없으면_404() throws Exception {
        given(summaryMapper.findByProductId(999L)).willReturn(null);

        mockMvc.perform(get("/products/999/order-summary"))
                .andExpect(status().isNotFound())
                .andExpect(content().string(""));
    }
}
