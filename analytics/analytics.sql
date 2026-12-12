-- Best Buy Cloud Store: sales analytics (Azure Stream Analytics job asa-bestbuy-sales)
-- CST8915 Final Project, Randa Omer
--
-- Input alias
--   [orders-input]  Event Hub orders-stream (namespace eh-bestbuy-randa92), consumer group $Default, JSON
--                   order-service sends one event per accepted order:
--                   {"customerId": "...", "items": [{"productId": 1, "quantity": 2, "price": 1099.99}],
--                    "orderTime": "2026-12-11T05:00:30.000Z"}
-- Output alias
--   [sales-output]  Blob container sales-analytics (storage stbestbuyrandaomer92),
--                   path sales/{date}/{time}, JSON, line separated
--
-- Manager's question: which products sell the most units and bring in the most
-- revenue? Answered every 5 minutes (fixed, non-overlapping windows, so every
-- item is counted exactly once and the rows can be added up).

WITH Orders AS (
    -- Use the time order-service recorded the order, not the time the hub received it.
    SELECT *
    FROM [orders-input] TIMESTAMP BY orderTime
),
OrderItems AS (
    -- One order can hold several products: split it into one row per item.
    SELECT
        CAST(Item.ArrayValue.productId AS bigint) AS productId,
        CAST(Item.ArrayValue.quantity AS bigint) AS quantity,
        CAST(Item.ArrayValue.price AS float) AS price
    FROM Orders
    CROSS APPLY GetArrayElements(Orders.items) AS Item
)
SELECT
    System.Timestamp() AS windowEnd,
    productId,
    SUM(quantity) AS unitsSold,
    ROUND(SUM(quantity * price), 2) AS revenue,
    COUNT(*) AS orderLines
INTO [sales-output]
FROM OrderItems
GROUP BY productId, TumblingWindow(minute, 5)
