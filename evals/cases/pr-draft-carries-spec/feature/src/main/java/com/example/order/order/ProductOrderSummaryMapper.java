package com.example.order.order;

import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

@Mapper
public interface ProductOrderSummaryMapper {
    ProductOrderSummary findByProductId(@Param("productId") Long productId);
}
