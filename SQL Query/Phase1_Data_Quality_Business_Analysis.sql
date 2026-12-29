/* ============================================================
   PHASE 1 — DATA QUALITY & BUSINESS ANALYSIS
   Database: DataCoSupplyChain
   Purpose : Validate the raw DataCoSupplyChainDataset table for
             quality issues, then produce business-facing KPIs
             on late delivery performance (by region, shipping
             mode, market, category, and time) that feed the
             Power BI dashboard.
   ============================================================ */

CREATE DATABASE DataCoSupplyChain;
GO

USE DataCoSupplyChain;
GO

-- ------------------------------------------------------------
-- 1. Discover available tables
-- ------------------------------------------------------------
SELECT TABLE_NAME
FROM INFORMATION_SCHEMA.TABLES
WHERE TABLE_TYPE = 'BASE TABLE';

-- Row counts for every table in the database, to understand scale
-- and confirm which tables are actually populated.
SELECT
    'DataCoSupplyChainDataset' AS TableName,
    COUNT(*) AS TotalRows
FROM dbo.DataCoSupplyChainDataset

UNION ALL

SELECT
    'DescriptionDataCoSupplyChain' AS TableName,
    COUNT(*) AS TotalRows
FROM dbo.DescriptionDataCoSupplyChain

UNION ALL

SELECT
    'tokenized_access_logs' AS TableName,
    COUNT(*) AS TotalRows
FROM dbo.tokenized_access_logs;


-- ------------------------------------------------------------
-- 2. Schema inspection
-- ------------------------------------------------------------
SELECT
    ORDINAL_POSITION,
    COLUMN_NAME,
    DATA_TYPE,
    CHARACTER_MAXIMUM_LENGTH
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_NAME = 'DataCoSupplyChainDataset'
ORDER BY ORDINAL_POSITION;

SELECT COUNT(*) AS TotalColumns
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_NAME = 'DataCoSupplyChainDataset';

SELECT TOP 5 *
FROM dbo.DataCoSupplyChainDataset;

-- Focused preview of the columns most relevant to delivery risk
SELECT TOP 5
    Type,
    Days_for_shipping_real,
    Days_for_shipment_scheduled,
    Delivery_Status,
    Late_delivery_risk,
    Category_Name,
    Market,
    Order_Region,
    Shipping_Mode
FROM dbo.DataCoSupplyChainDataset;


-- ------------------------------------------------------------
-- 3. Missing / null value checks
-- ------------------------------------------------------------
SELECT
    COUNT(*) AS TotalRows,
    SUM(CASE WHEN Late_delivery_risk IS NULL THEN 1 ELSE 0 END) AS Null_Late_Risk,
    SUM(CASE WHEN Delivery_Status IS NULL THEN 1 ELSE 0 END) AS Null_Delivery_Status,
    SUM(CASE WHEN Days_for_shipping_real IS NULL THEN 1 ELSE 0 END) AS Null_Shipping_Days,
    SUM(CASE WHEN Days_for_shipment_scheduled IS NULL THEN 1 ELSE 0 END) AS Null_Scheduled_Days,
    SUM(CASE WHEN Shipping_Mode IS NULL THEN 1 ELSE 0 END) AS Null_Shipping_Mode,
    SUM(CASE WHEN Order_Region IS NULL THEN 1 ELSE 0 END) AS Null_Order_Region,
    SUM(CASE WHEN Market IS NULL THEN 1 ELSE 0 END) AS Null_Market,
    SUM(CASE WHEN Category_Name IS NULL THEN 1 ELSE 0 END) AS Null_Category
FROM dbo.DataCoSupplyChainDataset;

SELECT
    SUM(CASE WHEN Sales IS NULL THEN 1 ELSE 0 END) AS NullSales,
    SUM(CASE WHEN Order_Item_Total IS NULL THEN 1 ELSE 0 END) AS NullItemTotal,
    SUM(CASE WHEN Product_Price IS NULL THEN 1 ELSE 0 END) AS NullProductPrice,
    SUM(CASE WHEN Order_Item_Quantity IS NULL THEN 1 ELSE 0 END) AS NullQuantity,
    SUM(CASE WHEN Order_Item_Profit_Ratio IS NULL THEN 1 ELSE 0 END) AS NullProfitRatio
FROM dbo.DataCoSupplyChainDataset;


-- ------------------------------------------------------------
-- 4. Grain / uniqueness checks (Order vs. Order Item level)
-- ------------------------------------------------------------
SELECT
    COUNT(*) AS TotalRows,
    COUNT(DISTINCT Order_Id) AS UniqueOrders
FROM dbo.DataCoSupplyChainDataset;

-- Orders with the most line items, to understand order-vs-item grain
SELECT TOP 20
    Order_Id,
    COUNT(*) AS ItemCount
FROM dbo.DataCoSupplyChainDataset
GROUP BY Order_Id
ORDER BY ItemCount DESC;

SELECT
    COUNT(*) AS TotalRows,
    COUNT(DISTINCT Order_Item_Id) AS UniqueOrderItems
FROM dbo.DataCoSupplyChainDataset;

-- Confirms whether Order_Item_Id is a true unique key (should return 0 rows)
SELECT
    Order_Item_Id,
    COUNT(*) AS ItemCount
FROM dbo.DataCoSupplyChainDataset
GROUP BY Order_Item_Id
HAVING COUNT(*) > 1
ORDER BY ItemCount DESC;

-- Sanity check: an order should not belong to more than one customer
SELECT
    Order_Id,
    COUNT(DISTINCT Order_Customer_Id) AS CustomerCount
FROM dbo.DataCoSupplyChainDataset
GROUP BY Order_Id
HAVING COUNT(DISTINCT Order_Customer_Id) > 1;


-- ------------------------------------------------------------
-- 5. Delivery_Status vs. Late_delivery_risk consistency
-- Purpose: Check whether Delivery_Status is consistent with
-- Late_delivery_risk. This helps identify data-quality issues
-- before calculating delivery KPIs.
-- ------------------------------------------------------------
SELECT
    Delivery_Status,
    Late_delivery_risk,
    COUNT(*) AS RecordCount
FROM dbo.DataCoSupplyChainDataset
GROUP BY
    Delivery_Status,
    Late_delivery_risk
ORDER BY
    Delivery_Status,
    Late_delivery_risk;


-- ------------------------------------------------------------
-- 6. Date and shipping-day sanity checks
-- ------------------------------------------------------------
SELECT
    MIN(order_date_DateOrders) AS EarliestOrderDate,
    MAX(order_date_DateOrders) AS LatestOrderDate,
    MIN(shipping_date_DateOrders) AS EarliestShippingDate,
    MAX(shipping_date_DateOrders) AS LatestShippingDate
FROM dbo.DataCoSupplyChainDataset;

-- Orders where the shipping date is impossibly before the order date
SELECT COUNT(*) AS InvalidDateRecords
FROM dbo.DataCoSupplyChainDataset
WHERE shipping_date_DateOrders < order_date_DateOrders;

SELECT
    MIN(Days_for_shipping_real) AS MinShippingDays,
    MAX(Days_for_shipping_real) AS MaxShippingDays,
    MIN(Days_for_shipment_scheduled) AS MinScheduledDays,
    MAX(Days_for_shipment_scheduled) AS MaxScheduledDays
FROM dbo.DataCoSupplyChainDataset;

-- Investigate zero-day shipments (may indicate same-day delivery or a data issue)
SELECT
    Days_for_shipping_real,
    COUNT(*) AS RecordCount
FROM dbo.DataCoSupplyChainDataset
WHERE Days_for_shipping_real = 0
GROUP BY Days_for_shipping_real;

SELECT
    Shipping_Mode,
    Delivery_Status,
    Late_delivery_risk,
    COUNT(*) AS RecordCount
FROM dbo.DataCoSupplyChainDataset
WHERE Days_for_shipping_real = 0
GROUP BY
    Shipping_Mode,
    Delivery_Status,
    Late_delivery_risk
ORDER BY RecordCount DESC;

-- Negative shipping-day values should not exist
SELECT COUNT(*) AS NegativeShippingDays
FROM dbo.DataCoSupplyChainDataset
WHERE Days_for_shipping_real < 0
   OR Days_for_shipment_scheduled < 0;


-- ------------------------------------------------------------
-- 7. Categorical field value counts
-- ------------------------------------------------------------
SELECT
    Delivery_Status,
    COUNT(*) AS RecordCount
FROM dbo.DataCoSupplyChainDataset
GROUP BY Delivery_Status
ORDER BY RecordCount DESC;

SELECT
    Shipping_Mode,
    COUNT(*) AS RecordCount
FROM dbo.DataCoSupplyChainDataset
GROUP BY Shipping_Mode
ORDER BY RecordCount DESC;

SELECT
    Order_Region,
    COUNT(*) AS RecordCount
FROM dbo.DataCoSupplyChainDataset
GROUP BY Order_Region
ORDER BY RecordCount DESC;

SELECT
    Market,
    COUNT(*) AS RecordCount
FROM dbo.DataCoSupplyChainDataset
GROUP BY Market
ORDER BY RecordCount DESC;

SELECT
    Category_Name,
    COUNT(*) AS RecordCount
FROM dbo.DataCoSupplyChainDataset
GROUP BY Category_Name
ORDER BY RecordCount DESC;


-- ------------------------------------------------------------
-- 8. Financial field sanity checks
-- ------------------------------------------------------------
SELECT
    SUM(CASE WHEN Sales < 0 THEN 1 ELSE 0 END) AS NegativeSales,
    SUM(CASE WHEN Order_Item_Total < 0 THEN 1 ELSE 0 END) AS NegativeItemTotal,
    SUM(CASE WHEN Product_Price < 0 THEN 1 ELSE 0 END) AS NegativeProductPrice,
    SUM(CASE WHEN Order_Item_Quantity < 0 THEN 1 ELSE 0 END) AS NegativeQuantity
FROM dbo.DataCoSupplyChainDataset;

SELECT
    MIN(Order_Item_Quantity) AS MinQuantity,
    MAX(Order_Item_Quantity) AS MaxQuantity
FROM dbo.DataCoSupplyChainDataset;


-- ------------------------------------------------------------
-- 9. Verify the Late_delivery_risk label logic
-- Confirms the target column was derived as expected:
-- Late_delivery_risk = 1 when actual shipping days exceed
-- the scheduled shipping days, else 0.
-- ------------------------------------------------------------
SELECT
    Days_for_shipping_real,
    Days_for_shipment_scheduled,
    Late_delivery_risk,
    COUNT(*) AS RecordCount
FROM dbo.DataCoSupplyChainDataset
GROUP BY
    Days_for_shipping_real,
    Days_for_shipment_scheduled,
    Late_delivery_risk
ORDER BY
    Days_for_shipping_real,
    Days_for_shipment_scheduled,
    Late_delivery_risk;

-- Should return 0 mismatches if the label was derived exactly as expected
SELECT
    COUNT(*) AS MismatchRecords
FROM dbo.DataCoSupplyChainDataset
WHERE Late_delivery_risk <>
      CASE
          WHEN Days_for_shipping_real > Days_for_shipment_scheduled THEN 1
          ELSE 0
      END;


-- ============================================================
-- BUSINESS KPI QUERIES
-- These queries produce the late-delivery metrics that back
-- the Power BI "Delivery Performance" dashboard page.
-- ============================================================

-- ------------------------------------------------------------
-- 10. Overall delivery performance
-- ------------------------------------------------------------
SELECT
    COUNT(DISTINCT Order_Id) AS TotalOrders,
    COUNT(DISTINCT CASE
        WHEN Late_delivery_risk = 1 THEN Order_Id
    END) AS LateOrders,
    COUNT(DISTINCT CASE
        WHEN Late_delivery_risk = 0 THEN Order_Id
    END) AS OnTimeOrders,
    CAST(
        100.0 * COUNT(DISTINCT CASE
            WHEN Late_delivery_risk = 1 THEN Order_Id
        END)
        / COUNT(DISTINCT Order_Id)
        AS DECIMAL(5,2)
    ) AS LateDeliveryRate
FROM dbo.DataCoSupplyChainDataset;


-- ------------------------------------------------------------
-- 11. Delivery performance by region
-- ------------------------------------------------------------
SELECT
    Order_Region,
    COUNT(DISTINCT Order_Id) AS TotalOrders,
    COUNT(DISTINCT CASE
        WHEN Late_delivery_risk = 1 THEN Order_Id
    END) AS LateOrders,
    CAST(
        100.0 * COUNT(DISTINCT CASE
            WHEN Late_delivery_risk = 1 THEN Order_Id
        END)
        / COUNT(DISTINCT Order_Id)
        AS DECIMAL(5,2)
    ) AS LateDeliveryRate
FROM dbo.DataCoSupplyChainDataset
GROUP BY Order_Region
ORDER BY LateDeliveryRate DESC;


-- ------------------------------------------------------------
-- 12. Delivery performance by shipping mode
-- ------------------------------------------------------------
SELECT
    Shipping_Mode,
    COUNT(DISTINCT Order_Id) AS TotalOrders,
    COUNT(DISTINCT CASE
        WHEN Late_delivery_risk = 1 THEN Order_Id
    END) AS LateOrders,
    CAST(
        100.0 * COUNT(DISTINCT CASE
            WHEN Late_delivery_risk = 1 THEN Order_Id
        END)
        / COUNT(DISTINCT Order_Id)
        AS DECIMAL(5,2)
    ) AS LateDeliveryRate
FROM dbo.DataCoSupplyChainDataset
GROUP BY Shipping_Mode
ORDER BY LateDeliveryRate DESC;

-- Compare actual vs. scheduled shipping days by mode
-- (this is the query that shows Shipping_Mode almost perfectly
-- determines Days_for_shipment_scheduled — see notebook Data
-- Leakage / Dominant Feature note)
SELECT
    Shipping_Mode,
    AVG(Days_for_shipping_real) AS AvgActualDays,
    AVG(Days_for_shipment_scheduled) AS AvgScheduledDays
FROM dbo.DataCoSupplyChainDataset
GROUP BY Shipping_Mode
ORDER BY AvgActualDays DESC;


-- ------------------------------------------------------------
-- 13. Delivery performance by market
-- ------------------------------------------------------------
SELECT
    Market,
    COUNT(DISTINCT Order_Id) AS TotalOrders,
    COUNT(DISTINCT CASE
        WHEN Late_delivery_risk = 1 THEN Order_Id
    END) AS LateOrders,
    CAST(
        100.0 * COUNT(DISTINCT CASE
            WHEN Late_delivery_risk = 1 THEN Order_Id
        END)
        / COUNT(DISTINCT Order_Id)
        AS DECIMAL(5,2)
    ) AS LateDeliveryRate
FROM dbo.DataCoSupplyChainDataset
GROUP BY Market
ORDER BY LateDeliveryRate DESC;


-- ------------------------------------------------------------
-- 14. Delivery performance by product category
-- ------------------------------------------------------------
SELECT
    Category_Name,
    COUNT(DISTINCT Order_Id) AS TotalOrders,
    COUNT(DISTINCT CASE
        WHEN Late_delivery_risk = 1 THEN Order_Id
    END) AS LateOrders,
    CAST(
        100.0 * COUNT(DISTINCT CASE
            WHEN Late_delivery_risk = 1 THEN Order_Id
        END)
        / COUNT(DISTINCT Order_Id)
        AS DECIMAL(5,2)
    ) AS LateDeliveryRate
FROM dbo.DataCoSupplyChainDataset
GROUP BY Category_Name
ORDER BY LateDeliveryRate DESC;


-- ------------------------------------------------------------
-- 15. Delivery risk by region and shipping mode combined
-- ------------------------------------------------------------
SELECT
    Order_Region,
    Shipping_Mode,
    COUNT(DISTINCT Order_Id) AS TotalOrders,
    COUNT(DISTINCT CASE
        WHEN Late_delivery_risk = 1 THEN Order_Id
    END) AS LateOrders,
    CAST(
        100.0 * COUNT(DISTINCT CASE
            WHEN Late_delivery_risk = 1 THEN Order_Id
        END)
        / COUNT(DISTINCT Order_Id)
        AS DECIMAL(5,2)
    ) AS LateDeliveryRate
FROM dbo.DataCoSupplyChainDataset
GROUP BY
    Order_Region,
    Shipping_Mode
ORDER BY
    LateDeliveryRate DESC;


-- ------------------------------------------------------------
-- 16. Monthly delivery performance trend
-- ------------------------------------------------------------
SELECT
    YEAR(order_date_DateOrders) AS OrderYear,
    MONTH(order_date_DateOrders) AS OrderMonth,
    COUNT(DISTINCT Order_Id) AS TotalOrders,
    COUNT(DISTINCT CASE
        WHEN Late_delivery_risk = 1 THEN Order_Id
    END) AS LateOrders,
    CAST(
        100.0 * COUNT(DISTINCT CASE
            WHEN Late_delivery_risk = 1 THEN Order_Id
        END)
        / COUNT(DISTINCT Order_Id)
        AS DECIMAL(5,2)
    ) AS LateDeliveryRate
FROM dbo.DataCoSupplyChainDataset
GROUP BY
    YEAR(order_date_DateOrders),
    MONTH(order_date_DateOrders)
ORDER BY
    OrderYear,
    OrderMonth;


-- ------------------------------------------------------------
-- 17. High-volume, high-risk segments
-- Filters to regions / region-mode combinations with enough
-- volume to be operationally meaningful (not just noisy small samples).
-- ------------------------------------------------------------
SELECT
    Order_Region,
    COUNT(DISTINCT Order_Id) AS TotalOrders,
    COUNT(DISTINCT CASE
        WHEN Late_delivery_risk = 1 THEN Order_Id
    END) AS LateOrders,
    CAST(
        100.0 * COUNT(DISTINCT CASE
            WHEN Late_delivery_risk = 1 THEN Order_Id
        END)
        / COUNT(DISTINCT Order_Id)
        AS DECIMAL(5,2)
    ) AS LateDeliveryRate
FROM dbo.DataCoSupplyChainDataset
GROUP BY Order_Region
HAVING COUNT(DISTINCT Order_Id) >= 2000
ORDER BY LateDeliveryRate DESC;

SELECT
    Order_Region,
    Shipping_Mode,
    COUNT(DISTINCT Order_Id) AS TotalOrders,
    COUNT(DISTINCT CASE
        WHEN Late_delivery_risk = 1 THEN Order_Id
    END) AS LateOrders,
    CAST(
        100.0 * COUNT(DISTINCT CASE
            WHEN Late_delivery_risk = 1 THEN Order_Id
        END)
        / COUNT(DISTINCT Order_Id)
        AS DECIMAL(5,2)
    ) AS LateDeliveryRate
FROM dbo.DataCoSupplyChainDataset
GROUP BY
    Order_Region,
    Shipping_Mode
HAVING COUNT(DISTINCT Order_Id) >= 500
ORDER BY LateDeliveryRate DESC;


-- ------------------------------------------------------------
-- 18. Late rate by scheduled shipping days
-- This is the query that most directly shows how strongly the
-- promised delivery window predicts whether it gets broken —
-- the basis for the ML notebook's "dominant feature" finding.
-- ------------------------------------------------------------
SELECT
    Days_for_shipment_scheduled AS ScheduledDays,
    COUNT(DISTINCT Order_Id) AS TotalOrders,
    COUNT(DISTINCT CASE
        WHEN Late_delivery_risk = 1 THEN Order_Id
    END) AS LateOrders,
    CAST(
        100.0 * COUNT(DISTINCT CASE
            WHEN Late_delivery_risk = 1 THEN Order_Id
        END)
        / COUNT(DISTINCT Order_Id)
        AS DECIMAL(5,2)
    ) AS LateDeliveryRate
FROM dbo.DataCoSupplyChainDataset
GROUP BY Days_for_shipment_scheduled
ORDER BY ScheduledDays;

-- Full distribution of scheduled vs. actual shipping days
SELECT
    Days_for_shipment_scheduled AS ScheduledDays,
    Days_for_shipping_real AS ActualDays,
    COUNT(*) AS RecordCount
FROM dbo.DataCoSupplyChainDataset
GROUP BY
    Days_for_shipment_scheduled,
    Days_for_shipping_real
ORDER BY
    ScheduledDays,
    ActualDays;
