"""Five warehouse reports with a common year filter."""
FILTER = 'f.date_key BETWEEN :start_key AND :end_key'
REPORTS = {
    'R01 - Monthly sales revenue': f'''
        SELECT d.month_key, d.year_number, d.month_number,
               SUM(f.revenue) monthly_revenue, COUNT(DISTINCT f.sale_id) transactions
        FROM fact_sales f JOIN dim_date d ON d.date_key=f.date_key
        WHERE {FILTER}
        GROUP BY d.month_key,d.year_number,d.month_number ORDER BY d.month_key''',
    'R02 - Top 10 best-selling products (pieces)': f'''
        WITH product_sales AS (
            SELECT p.product_key,p.product_name,SUM(f.quantity) quantity_sold,SUM(f.revenue) revenue
            FROM fact_sales f JOIN dim_product p ON p.product_key=f.product_key
            WHERE p.unit_id=1 AND {FILTER} GROUP BY p.product_key,p.product_name
        ), ranked_products AS (
            SELECT product_key,product_name,quantity_sold,revenue,
                   ROW_NUMBER() OVER (ORDER BY quantity_sold DESC,product_key) sales_rank
            FROM product_sales
        ) SELECT sales_rank,product_name,quantity_sold,revenue FROM ranked_products
        WHERE sales_rank<=10 ORDER BY sales_rank''',
    'R03 - Revenue by store': f'''
        SELECT s.store_name,s.city_name,COUNT(DISTINCT f.sale_id) transactions,COUNT(*) sale_items,
               SUM(f.revenue) total_revenue,
               ROUND(SUM(f.revenue)/NULLIF(COUNT(DISTINCT f.sale_id),0),2) average_transaction
        FROM fact_sales f JOIN dim_store s ON s.store_key=f.store_key
        WHERE {FILTER} GROUP BY s.store_key,s.store_name,s.city_name ORDER BY total_revenue DESC''',
    'R04 - Category revenue distribution': f'''
        SELECT p.category_name,SUM(f.revenue) category_revenue,
               ROUND(100*SUM(f.revenue)/NULLIF(SUM(SUM(f.revenue)) OVER (),0),2) revenue_percentage
        FROM fact_sales f JOIN dim_product p ON p.product_key=f.product_key
        WHERE {FILTER} GROUP BY p.category_id,p.category_name ORDER BY category_revenue DESC''',
    'R05 - Cumulative monthly revenue': f'''
        WITH monthly_sales AS (
            SELECT d.month_key,SUM(f.revenue) monthly_revenue FROM fact_sales f
            JOIN dim_date d ON d.date_key=f.date_key WHERE {FILTER} GROUP BY d.month_key
        ) SELECT month_key,monthly_revenue,
            SUM(monthly_revenue) OVER (ORDER BY month_key ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
            cumulative_revenue FROM monthly_sales ORDER BY month_key''',
}

def year_bounds(year):
    if year == 'All years':
        return {'start_key': 10101, 'end_key': 99991231}
    year = int(year)
    return {'start_key': year*10000+101, 'end_key': year*10000+1231}
