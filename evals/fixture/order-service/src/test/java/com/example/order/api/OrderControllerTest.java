package com.example.order.api;

import static org.mockito.BDDMockito.given;
import static org.mockito.Mockito.verify;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.order.order.OrderCancelService;
import com.example.order.order.OrderSummary;
import com.example.order.order.OrderSummaryMapper;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.WebMvcTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.test.web.servlet.MockMvc;

@WebMvcTest(OrderController.class)
class OrderControllerTest {

    @Autowired
    MockMvc mockMvc;

    @MockBean
    OrderCancelService cancelService;

    @MockBean
    OrderSummaryMapper summaryMapper;

    @Test
    void 상태로_주문_요약을_조회한다() throws Exception {
        given(summaryMapper.findByStatus("CANCELED"))
                .willReturn(List.of(new OrderSummary(100L, "셔츠", 10, 10, "CANCELED")));

        mockMvc.perform(get("/orders").param("status", "CANCELED"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$[0].orderId").value(100))
                .andExpect(jsonPath("$[0].canceledQuantity").value(10));
    }

    @Test
    void 전체_취소는_204() throws Exception {
        mockMvc.perform(post("/orders/100/cancel"))
                .andExpect(status().isNoContent());
        verify(cancelService).cancelAll(100L);
    }
}
