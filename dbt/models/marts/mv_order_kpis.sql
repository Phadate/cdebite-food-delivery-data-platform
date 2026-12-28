{{ config(materialized='metric_view', alias='mv_order_kpis') }}
{% set _orders_dependency = ref('fct_orders') %}
{% set _refunds_dependency = ref('fct_refunds') %}
{% set _payments_dependency = ref('fct_payments') %}
{% set _restaurants_dependency = ref('dim_restaurants') %}

version: 1.1
source: |-
  SELECT
    o.*,
    COALESCE(r.refund_approved, 0) AS refund_approved,
    COALESCE(p.order_id IS NOT NULL, FALSE) AS realized
  FROM {{ target.database }}.gold.fct_orders AS o
  LEFT JOIN (
    SELECT order_id, SUM(refund_amount) AS refund_approved
    FROM {{ target.database }}.gold.fct_refunds
    WHERE status = 'approved'
    GROUP BY order_id
  ) AS r
    ON o.order_id = r.order_id
  LEFT JOIN (
    SELECT DISTINCT order_id
    FROM {{ target.database }}.gold.fct_payments
    WHERE is_latest_attempt AND payment_status = 'succeeded'
  ) AS p
    ON o.order_id = p.order_id

joins:
  - name: restaurants
    source: {{ target.database }}.gold.dim_restaurants
    on: source.restaurant_id = restaurants.restaurant_id

comment: "Core order KPIs: gross merchandise value, net delivered order value, cancellation rate, delivery time, average order value, realized margin, and unearned promo discounts."

dimensions:
  - name: Order Date
    expr: order_date

  - name: City
    expr: restaurants.city

  - name: Cuisine
    expr: restaurants.cuisine_type

  - name: Restaurant
    expr: restaurants.restaurant_name

  - name: Promo Code
    expr: promo_code
    comment: NULL means the order carried no promo code.

  - name: Order Date Lisbon
    expr: order_date_lisbon
    comment: Business date in Europe/Lisbon; source timestamps remain UTC.

measures:
  - name: Orders
    expr: COUNT(1)

  - name: Delivered Orders
    expr: COUNT(1) FILTER (WHERE order_status = 'delivered')

  - name: Cancelled Orders
    expr: COUNT(1) FILTER (WHERE order_status = 'cancelled')

  - name: Gross Merchandise Value
    expr: SUM(subtotal_amount) FILTER (WHERE order_status = 'delivered')
    comment: Pre-discount merchandise value over delivered orders; it is not revenue.
    format:
      type: currency
      currency_code: EUR
      abbreviation: compact
    synonyms:
      - GMV
      - merchandise value

  - name: Delivered Order Value Net
    expr: SUM(subtotal_amount + delivery_fee - discount_amount) FILTER (WHERE order_status = 'delivered')
    comment: "Net delivered order value: subtotal plus delivery fee minus discount."
    format:
      type: currency
      currency_code: EUR
      abbreviation: compact
    synonyms:
      - net order value
      - delivered net value

  - name: Cancellation Rate
    expr: MEASURE(`Cancelled Orders`) / MEASURE(`Orders`)
    format:
      type: percentage
      decimal_places:
        type: exact
        places: 2

  - name: Avg Delivery Time
    expr: AVG(delivery_duration_mins) FILTER (WHERE order_status = 'delivered')
    comment: Minutes over delivered orders only.
    format:
      type: number
      decimal_places:
        type: exact
        places: 1
    synonyms:
      - avg delivery duration

  - name: Avg Order Value
    expr: MEASURE(`Delivered Order Value Net`) / MEASURE(`Delivered Orders`)
    comment: Average net value of a delivered order.
    format:
      type: currency
      currency_code: EUR
    synonyms:
      - AOV

  - name: Realized Platform Revenue
    expr: SUM(commission_amount + delivery_fee) FILTER (WHERE realized)
    comment: Commission plus delivery fee for orders with a successful latest payment attempt.
    format:
      type: currency
      currency_code: EUR
      abbreviation: compact
    synonyms:
      - realized revenue

  - name: Realized Order Contribution Margin
    expr: SUM(commission_amount + delivery_fee - COALESCE(discount_amount, 0) - refund_approved) FILTER (WHERE realized)
    comment: Realized platform take less discounts and approved refunds, gated on successful latest-attempt payment.
    format:
      type: currency
      currency_code: EUR
      abbreviation: compact
    synonyms:
      - realized margin

  - name: Realized Margin Ratio
    expr: MEASURE(`Realized Order Contribution Margin`) / MEASURE(`Realized Platform Revenue`)
    comment: Realized order contribution margin over realized platform revenue.
    format:
      type: percentage
      decimal_places:
        type: exact
        places: 2

  - name: Unearned Discount
    expr: SUM(discount_variance) FILTER (WHERE promo_code IS NOT NULL AND NOT is_promo_eligible)
    comment: Discount variance for promo orders that failed eligibility rules; reported, not enforced.
    format:
      type: currency
      currency_code: EUR
    synonyms:
      - promo leak
