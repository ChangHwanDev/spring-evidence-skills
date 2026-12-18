package com.example.order.order;

import java.util.List;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

@Mapper
public interface OrderSummaryMapper {
    List<OrderSummary> findByStatus(@Param("status") String status);
}
