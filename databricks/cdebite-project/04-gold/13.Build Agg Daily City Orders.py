# Databricks notebook source
# MAGIC %md
# MAGIC # Build Agg Daily City Orders (Gold)
# MAGIC One row per city per day: order volumes, delivered order value (net + gross merchandise), cancellation rate and average delivery speed for October 2026.
# MAGIC
# MAGIC 1. Read gold.fact_orders
# MAGIC 2. Aggregate by order_date and city
# MAGIC 3. Write to gold.agg_daily_city_orders

# COMMAND ----------

# DBTITLE 1,Environment Config
# MAGIC %run ../00-common/01.environment-config

# COMMAND ----------

# DBTITLE 1,Step 1 - Read
# MAGIC %md
# MAGIC #### Step 1 - Read
# MAGIC
# MAGIC - Source: `f"{catalog_name}.{gold_schema}.fact_orders"` - 15,500 rows, one per order
# MAGIC - Define `target_table = f"{catalog_name}.{gold_schema}.agg_daily_city_orders"`
# MAGIC - Read with `spark.read.table(...)` and display a small sample; confirm `order_date`, `city`, `order_status`, `total_amount` and `delivery_duration_mins` are present

# COMMAND ----------

gold_table_source = f"{catalog_name}.{gold_schema}.fct_orders"
gold_table_target = f"{catalog_name}.{gold_schema}.agg_daily_city_orders"

daily_orders_df = spark.read.table(gold_table_source)
display(daily_orders_df.limit(10))

# COMMAND ----------

dim_restaurants_final_df = spark.read.table(f"{catalog_name}.{gold_schema}.dim_restaurants")
display(dim_restaurants_final_df.limit(10))

daily_orders_df = (
    daily_orders_df
    .join(dim_restaurants_final_df.select(
        "restaurant_id",
        "restaurant_name",
        "city"
    ), 
    on="restaurant_id",
    how="inner")
    .drop(dim_restaurants_final_df["restaurant_id"])
)

# COMMAND ----------

# DBTITLE 1,Step 2 - Aggregate by order_date x city
# MAGIC %md
# MAGIC #### Step 2 - Aggregate by order_date x City
# MAGIC
# MAGIC - Group by `order_date` x `city` - the 4 cities are Braga, Coimbra, Lisbon and Porto
# MAGIC - `total_orders = COUNT(*)`
# MAGIC - `delivered_orders = SUM(CASE WHEN order_status = 'delivered' THEN 1 ELSE 0 END)`
# MAGIC - `cancelled_orders = SUM(CASE WHEN order_status = 'cancelled' THEN 1 ELSE 0 END)`
# MAGIC - `delivered_order_value_net` = SUM(`total_amount`) over delivered orders — subtotal + delivery fee − discount (decision 9)
# MAGIC - `gross_merchandise_value` = SUM(`subtotal_amount`) over delivered orders — pre-discount merchandise value (decision 9); both exposed side by side, never merged into one "GMV"
# MAGIC - `cancellation_rate = cancelled_orders / total_orders`, rounded to 4 decimals
# MAGIC - `avg_delivery_duration_mins = ROUND(AVG(delivery_duration_mins), 1)` over delivered orders only - AVG already skips NULL durations, so never coalesce NULLs to 0 before averaging
# MAGIC - Grain: every date from 2026-10-01 to 2026-10-31 across the 4 cities

# COMMAND ----------

agg_daily_city_orders_df = (
    daily_orders_df
    .groupBy("order_date", "city")
    .agg(
        F.count("*").alias("total_orders"),
        F.sum(F.when(F.col("order_status") == "delivered", 1).otherwise(0)).alias("delivered_orders"),
        F.sum(F.when(F.col("order_status") == "cancelled", 1).otherwise(0)).alias("cancelled_orders"),
        F.sum(F.when(F.col("order_status") == "delivered", F.col("total_amount"))).alias("delivered_order_value_net"), # decision 9 - net: subtotal + fee − discount
        F.sum(F.when(F.col("order_status") == "delivered", F.col("subtotal_amount"))).alias("gross_merchandise_value"), # decision 9 - pre-discount merchandise
        F.round(
            F.avg(F.when(F.col("order_status") == "delivered", F.col("delivery_duration_mins"))),
            1,
        ).alias("avg_delivery_duration_mins"),
    )
    .withColumn(
        "cancellation_rate",
        F.round(F.col("cancelled_orders") / F.col("total_orders"), 4),
    )
    .orderBy("order_date", "city")
)

display(agg_daily_city_orders_df)


# COMMAND ----------

# DBTITLE 1,Step 3 - Write
# MAGIC %md
# MAGIC #### Step 3 - Write
# MAGIC
# MAGIC - `.write.format("delta").mode("overwrite").saveAsTable(target_table)`
# MAGIC - Verify the expected row count: 31 days x 4 cities = 124 rows
# MAGIC - Display the result sorted by `order_date`, `city` and hand-check one day's `total_orders` and `delivered_order_value_net` against the fact table

# COMMAND ----------

(
    agg_daily_city_orders_df
        .write
        .format("delta")
        .option("overwriteSchema", "true")
        .mode("overwrite")
        .saveAsTable(gold_table_target)
)

display(spark.table(gold_table_target).count())

# COMMAND ----------

# MAGIC %sql
# MAGIC SELECT 
# MAGIC     *
# MAGIC
# MAGIC FROM cdebite.gold.agg_daily_city_orders
# MAGIC WHERE order_date = '2026-10-29'
# MAGIC ORDER BY total_orders DESC
# MAGIC LIMIT 10
