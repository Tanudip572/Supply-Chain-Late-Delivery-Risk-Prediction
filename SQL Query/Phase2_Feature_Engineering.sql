/* ============================================================
   PHASE 2 — FEATURE ENGINEERING
   Database: DataCoSupplyChain
   Purpose : Derive order-time, order-value, and operational
             features from the raw dataset, then build the
             ML_Delivery_Risk table used as the source for
             ML_Delivery_Risk.csv (the input to the Python
             notebook's Late Delivery Risk model).
   ============================================================ */

USE DataCoSupplyChain;
GO

-- ------------------------------------------------------------
-- 1. Confirm available columns before building features
-- ------------------------------------------------------------
SELECT
    ORDINAL_POSITION,
    COLUMN_NAME,
    DATA_TYPE
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_NAME = 'DataCoSupplyChainDataset'
ORDER BY ORDINAL_POSITION;


-- ------------------------------------------------------------
-- 2. Target variable distribution
-- Confirms the classes are reasonably balanced before modeling.
-- ------------------------------------------------------------
SELECT
    Late_delivery_risk,
    COUNT(*) AS RecordCount,
    CAST(
        100.0 * COUNT(*) / SUM(COUNT(*)) OVER()
        AS DECIMAL(5,2)
    ) AS Percentage
FROM dbo.DataCoSupplyChainDataset
GROUP BY Late_delivery_risk
ORDER BY Late_delivery_risk;


-- ------------------------------------------------------------
-- 3. Order-time features
-- Breaks the order date into year / month / day / day-of-week,
-- which become OrderYear, OrderMonth, OrderDayOfWeek in the ML dataset.
-- ------------------------------------------------------------
SELECT
    YEAR(order_date_DateOrders) AS OrderYear,
    MONTH(order_date_DateOrders) AS OrderMonth,
    DAY(order_date_DateOrders) AS OrderDay,
    DATEPART(WEEKDAY, order_date_DateOrders) AS OrderDayOfWeek,
    COUNT(*) AS RecordCount
FROM dbo.DataCoSupplyChainDataset
GROUP BY
    YEAR(order_date_DateOrders),
    MONTH(order_date_DateOrders),
    DAY(order_date_DateOrders),
    DATEPART(WEEKDAY, order_date_DateOrders)
ORDER BY
    OrderYear,
    OrderMonth,
    OrderDay;

SELECT TOP 10
    Order_Id,
    order_date_DateOrders,
    YEAR(order_date_DateOrders) AS OrderYear,
    MONTH(order_date_DateOrders) AS OrderMonth,
    DATEPART(WEEKDAY, order_date_DateOrders) AS OrderDayOfWeek,
    Late_delivery_risk
FROM dbo.DataCoSupplyChainDataset;


-- ------------------------------------------------------------
-- 4. Order-value features
-- Pricing, discount, and profitability fields considered for the model.
-- ------------------------------------------------------------
SELECT TOP 10
    Order_Id,
    Order_Item_Quantity,
    Order_Item_Product_Price,
    Order_Item_Discount,
    Order_Item_Discount_Rate,
    Sales,
    Order_Item_Total,
    Order_Profit_Per_Order,
    Order_Item_Profit_Ratio,
    Late_delivery_risk
FROM dbo.DataCoSupplyChainDataset;


-- ------------------------------------------------------------
-- 5. Operational features
-- Shipping and categorical context fields considered for the model.
-- ------------------------------------------------------------
SELECT TOP 10
    Order_Id,
    Shipping_Mode,
    Days_for_shipment_scheduled,
    Market,
    Order_Region,
    Order_Country,
    Customer_Segment,
    Department_Name,
    Category_Name,
    Late_delivery_risk
FROM dbo.DataCoSupplyChainDataset;


-- ------------------------------------------------------------
-- 6. Categorical feature cardinality
-- Checked before one-hot encoding in the notebook, since high-
-- cardinality fields (e.g. Category_Name) expand into many
-- extra columns after encoding.
-- ------------------------------------------------------------
SELECT
    COUNT(DISTINCT Shipping_Mode) AS ShippingModes,
    COUNT(DISTINCT Market) AS Markets,
    COUNT(DISTINCT Order_Region) AS Regions,
    COUNT(DISTINCT Order_Country) AS Countries,
    COUNT(DISTINCT Customer_Segment) AS CustomerSegments,
    COUNT(DISTINCT Department_Name) AS Departments,
    COUNT(DISTINCT Category_Name) AS Categories
FROM dbo.DataCoSupplyChainDataset;


-- ------------------------------------------------------------
-- 7. Build the baseline ML dataset
-- Selects only the columns used as model inputs (deliberately
-- excludes Days_for_shipping_real, since that field is used to
-- derive the target itself and would leak the literal answer).
-- Output table: ML_Delivery_Risk — this is the source for the
-- exported ML_Delivery_Risk.csv read by the Python notebook.
-- ------------------------------------------------------------
SELECT
    YEAR(order_date_DateOrders) AS OrderYear,
    MONTH(order_date_DateOrders) AS OrderMonth,
    DATEPART(WEEKDAY, order_date_DateOrders) AS OrderDayOfWeek,
    Shipping_Mode,
    Days_for_shipment_scheduled,
    Market,
    Order_Region,
    Customer_Segment,
    Department_Name,
    Category_Name,
    Order_Item_Quantity,
    Order_Item_Product_Price,
    Order_Item_Discount_Rate,
    Sales,
    Order_Item_Profit_Ratio,
    Late_delivery_risk
INTO ML_Delivery_Risk
FROM dbo.DataCoSupplyChainDataset;


-- ------------------------------------------------------------
-- 8. Verify the ML dataset
-- ------------------------------------------------------------
SELECT
    COUNT(*) AS TotalRows,
    COUNT(DISTINCT Late_delivery_risk) AS TargetClasses
FROM ML_Delivery_Risk;

SELECT TOP 10 *
FROM ML_Delivery_Risk;

SELECT
    MIN(Order_Item_Product_Price) AS MinProductPrice,
    MAX(Order_Item_Product_Price) AS MaxProductPrice,
    MIN(Order_Item_Discount_Rate) AS MinDiscountRate,
    MAX(Order_Item_Discount_Rate) AS MaxDiscountRate,
    MIN(Sales) AS MinSales,
    MAX(Sales) AS MaxSales,
    MIN(Order_Item_Profit_Ratio) AS MinProfitRatio,
    MAX(Order_Item_Profit_Ratio) AS MaxProfitRatio
FROM ML_Delivery_Risk;


-- ------------------------------------------------------------
-- 9. Export the ML dataset
-- Full result set exported to ML_Delivery_Risk.csv via SSMS
-- "Save Results As" / Export Wizard (no header row retained —
-- column names are reassigned manually in the Python notebook
-- on load, since the CSV was saved without headers).
-- ------------------------------------------------------------
SELECT *
FROM dbo.ML_Delivery_Risk;
