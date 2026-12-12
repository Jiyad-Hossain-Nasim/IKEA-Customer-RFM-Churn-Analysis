select * from customer;

--Customer Revenue Analysis: Who are the top 10 highest-value customers based on total spending?
SELECT
    customer_id,
    ROUND(SUM(quantity * price)::NUMERIC, 2) AS total_spending
FROM customer
WHERE customer_id IS NOT NULL
  AND quantity > 0
  AND price > 0
GROUP BY customer_id
ORDER BY total_spending DESC
LIMIT 10;

--Product Performance: Which 10 products generate the highest total revenue?
SELECT
    stockcode,
    description,
    ROUND(SUM(quantity * price)::NUMERIC, 2) AS total_revenue,
    SUM(quantity) AS total_quantity_sold
FROM customer
WHERE quantity > 0
  AND price > 0
GROUP BY stockcode, description
ORDER BY total_revenue DESC
LIMIT 10;

--Customer Segmentation: How can customers be segmented into Champions, Loyal, Potential Loyalists, At Risk, and Lost Customers using RFM analysis?
WITH customer_rfm AS (
    SELECT
        customer_id,
        MAX(invoicedate) AS last_purchase,
        COUNT(DISTINCT invoice) AS frequency,
        SUM(quantity * price) AS monetary
    FROM customer
    WHERE customer_id IS NOT NULL
      AND quantity > 0
      AND price > 0
    GROUP BY customer_id
),

rfm_scores AS (
    SELECT
        customer_id,
        EXTRACT(DAY FROM (
            (SELECT MAX(invoicedate) FROM customer) - last_purchase
        )) AS recency,
        frequency,
        monetary,

        NTILE(5) OVER (
            ORDER BY last_purchase DESC
        ) AS r_score,

        NTILE(5) OVER (
            ORDER BY frequency ASC
        ) AS f_score,

        NTILE(5) OVER (
            ORDER BY monetary ASC
        ) AS m_score

    FROM customer_rfm
)

SELECT
    customer_id,
    recency,
    frequency,
    ROUND(monetary::NUMERIC, 2) AS monetary,
    r_score,
    f_score,
    m_score,

    CASE
        WHEN r_score >= 4 AND f_score >= 4 AND m_score >= 4
            THEN 'Champions'

        WHEN r_score >= 3 AND f_score >= 4
            THEN 'Loyal Customers'

        WHEN r_score >= 4 AND f_score <= 2
            THEN 'Potential Loyalists'

        WHEN r_score <= 2 AND f_score >= 3
            THEN 'At Risk'

        WHEN r_score <= 2 AND f_score <= 2
            THEN 'Lost Customers'

        ELSE 'Other Customers'
    END AS customer_segment

FROM rfm_scores
ORDER BY monetary DESC;

--Churn Analysis: Which customers haven't made a purchase in the last 90 days?
WITH customer_last_purchase AS (
    SELECT
        customer_id,
        MAX(invoicedate) AS last_purchase
    FROM customer
    WHERE customer_id IS NOT NULL
      AND quantity > 0
      AND price > 0
    GROUP BY customer_id
),

reference_date AS (
    SELECT MAX(invoicedate) AS max_date
    FROM customer
)

SELECT
    c.customer_id,
    c.last_purchase,
    r.max_date,
    r.max_date - c.last_purchase AS days_since_purchase,

    'Potentially Churned' AS customer_status

FROM customer_last_purchase c
CROSS JOIN reference_date r
WHERE c.last_purchase < r.max_date - INTERVAL '90 days'
ORDER BY days_since_purchase DESC;

--Sales Trend Analysis: How has monthly revenue changed over the entire dataset period?
SELECT
    DATE_TRUNC('month', invoicedate) AS sales_month,

    ROUND(
        SUM(quantity * price)::NUMERIC,
        2
    ) AS monthly_revenue

FROM customer
GROUP BY DATE_TRUNC('month', invoicedate)
ORDER BY sales_month;

--Customer Retention: What percentage of customers return to make another purchase after their first transaction?
WITH customer_orders AS (
    SELECT
        customer_id,
        COUNT(DISTINCT invoice) AS total_orders
    FROM customer
    WHERE customer_id IS NOT NULL
      AND quantity > 0
      AND price > 0
    GROUP BY customer_id
)

SELECT
    COUNT(*) AS total_customers,

    COUNT(*) FILTER (
        WHERE total_orders > 1
    ) AS returning_customers,

    ROUND(
        COUNT(*) FILTER (
            WHERE total_orders > 1
        ) * 100.0 / NULLIF(COUNT(*), 0),
        2
    ) AS retention_percentage

FROM customer_orders;

--Geographical Analysis: Which 10 countries contribute the most to total revenue?
SELECT
    country,

    ROUND(
        SUM(quantity * price)::NUMERIC,
        2
    ) AS total_revenue,

    COUNT(DISTINCT invoice) AS total_orders,

    COUNT(DISTINCT customer_id) AS total_customers

FROM customer
WHERE quantity > 0
  AND price > 0
GROUP BY country
ORDER BY total_revenue DESC
LIMIT 10;


--Purchase Behavior: What is the average number of orders and average spending per customer?
WITH customer_orders AS (
    SELECT
        customer_id,
        COUNT(DISTINCT invoice) AS total_orders,
        SUM(quantity * price) AS total_spending
    FROM customer
    WHERE customer_id IS NOT NULL
      AND quantity > 0
      AND price > 0
    GROUP BY customer_id
)

SELECT
    ROUND(AVG(total_orders), 2) AS avg_orders_per_customer,

    ROUND(AVG(total_spending)::NUMERIC, 2)
        AS avg_spending_per_customer

FROM customer_orders;

--Repeat Purchase Analysis: Which customers have made the highest number of repeat purchases?
SELECT
    customer_id,
    COUNT(DISTINCT invoice) AS total_orders,

    COUNT(DISTINCT invoice) - 1 AS repeat_purchases,

    ROUND(
        SUM(quantity * price)::NUMERIC,
        2
    ) AS total_spending

FROM customer
WHERE customer_id IS NOT NULL
  AND quantity > 0
  AND price > 0
GROUP BY customer_id
HAVING COUNT(DISTINCT invoice) > 1
ORDER BY repeat_purchases DESC
LIMIT 10;

--Revenue Contribution: What percentage of total revenue comes from the top 10% of customers?
WITH customer_revenue AS (
    SELECT
        customer_id,
        SUM(quantity * price) AS revenue
    FROM customer
    WHERE customer_id IS NOT NULL
      AND quantity > 0
      AND price > 0
    GROUP BY customer_id
),

ranked_customers AS (
    SELECT
        customer_id,
        revenue,

        ROW_NUMBER() OVER (
            ORDER BY revenue DESC
        ) AS customer_rank,

        COUNT(*) OVER () AS total_customers,

        SUM(revenue) OVER () AS total_revenue

    FROM customer_revenue
),

top_customers AS (
    SELECT *
    FROM ranked_customers
    WHERE customer_rank <= CEIL(total_customers * 0.10)
)

SELECT
    COUNT(*) AS top_10_percent_customers,

    ROUND(
        SUM(revenue)::NUMERIC,
        2
    ) AS revenue_from_top_customers,

    ROUND(
        (SUM(revenue) * 100.0 /
        MAX(total_revenue))::NUMERIC,
        2
    ) AS revenue_contribution_percentage

FROM top_customers;
