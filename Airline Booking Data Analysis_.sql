CREATE DATABASE airline_project;
USE airline_project;

CREATE TABLE passengers (
  passenger_id VARCHAR(10),
  passenger_name VARCHAR(100),
  home_city VARCHAR(50)
);

CREATE TABLE flights (
  flight_number VARCHAR(10),
  origin VARCHAR(10),
  destination VARCHAR(10),
  total_seats INT
);

CREATE TABLE bookings_raw (
  booking_id VARCHAR(20),
  passenger_id VARCHAR(10),
  flight_number VARCHAR(10),
  booking_date VARCHAR(20),
  travel_date VARCHAR(20),
  fare_class VARCHAR(20),
  fare_amount VARCHAR(20),
  booking_channel VARCHAR(30),
  booking_status VARCHAR(20)
);

SHOW TABLES;

SELECT * FROM flights;
SELECT COUNT(*) FROM passengers;
SELECT COUNT(*) FROM bookings_raw;

SELECT COUNT(*) - COUNT(DISTINCT booking_id) AS duplicate_rows
FROM bookings_raw;

SELECT
  SUM(passenger_id IS NULL OR TRIM(passenger_id) = '') AS missing_passenger,
  SUM(fare_amount IS NULL OR TRIM(fare_amount) = '') AS missing_fare,
  SUM(booking_status IS NULL OR TRIM(booking_status) = '') AS missing_status
FROM bookings_raw;

SELECT booking_status, COUNT(*) AS total
FROM bookings_raw
GROUP BY booking_status;

SELECT
  SUM(travel_date LIKE '____-__-__') AS format_yyyy_mm_dd,
  SUM(travel_date LIKE '__-__-____') AS format_dd_mm_yyyy
FROM bookings_raw;

CREATE TABLE bookings_clean AS
WITH numbered AS (
  SELECT *,
         ROW_NUMBER() OVER (PARTITION BY booking_id ORDER BY booking_id) AS rn
  FROM bookings_raw
)
SELECT
  TRIM(booking_id) AS booking_id,
  TRIM(passenger_id) AS passenger_id,
  TRIM(flight_number) AS flight_number,
  CASE WHEN booking_date LIKE '____-__-__'
       THEN STR_TO_DATE(booking_date, '%Y-%m-%d')
       ELSE STR_TO_DATE(booking_date, '%d-%m-%Y') END AS booking_date,
  CASE WHEN travel_date LIKE '____-__-__'
       THEN STR_TO_DATE(travel_date, '%Y-%m-%d')
       ELSE STR_TO_DATE(travel_date, '%d-%m-%Y') END AS travel_date,
  TRIM(fare_class) AS fare_class,
  CAST(REPLACE(TRIM(fare_amount), ',', '') AS DECIMAL(10,2)) AS fare_amount,
  TRIM(booking_channel) AS booking_channel,
  CASE LOWER(TRIM(booking_status))
       WHEN 'confirmed' THEN 'Confirmed'
       WHEN 'cancelled' THEN 'Cancelled'
       ELSE 'No-show' END AS booking_status
FROM numbered
WHERE rn = 1
  AND passenger_id IS NOT NULL AND TRIM(passenger_id) <> ''
  AND fare_amount IS NOT NULL AND TRIM(fare_amount) <> ''
  AND booking_status IS NOT NULL AND TRIM(booking_status) <> '';
  
  SELECT booking_status, COUNT(*) AS total
FROM bookings_clean
GROUP BY booking_status;

SELECT booking_id, booking_date, travel_date, fare_class, fare_amount
FROM bookings_clean
LIMIT 10;

SELECT MIN(fare_amount), MAX(fare_amount), ROUND(AVG(fare_amount), 2)
FROM bookings_clean;

SELECT f.flight_number,
       f.origin,
       f.destination,
       COUNT(*) AS total_bookings,
       SUM(b.fare_amount) AS revenue
FROM bookings_clean b
JOIN flights f ON b.flight_number = f.flight_number
WHERE b.booking_status = 'Confirmed'
GROUP BY f.flight_number, f.origin, f.destination
ORDER BY revenue DESC;

SELECT MONTH(travel_date) AS month_no,
       MONTHNAME(travel_date) AS month_name,
       COUNT(*) AS total_bookings,
       SUM(fare_amount) AS revenue
FROM bookings_clean
WHERE booking_status = 'Confirmed'
GROUP BY MONTH(travel_date), MONTHNAME(travel_date)
ORDER BY month_no;

SELECT WEEKDAY(travel_date) AS day_no,
       DAYNAME(travel_date) AS day_name,
       COUNT(*) AS total_bookings,
       SUM(fare_amount) AS revenue
FROM bookings_clean
WHERE booking_status = 'Confirmed'
GROUP BY WEEKDAY(travel_date), DAYNAME(travel_date)
ORDER BY day_no;

SELECT fare_class,
       COUNT(*) AS total_bookings,
       SUM(booking_status = 'Cancelled') AS cancelled,
       SUM(booking_status = 'No-show') AS no_show,
       ROUND(100 * SUM(booking_status = 'Cancelled') / COUNT(*), 2) AS cancel_rate_pct,
       ROUND(100 * SUM(booking_status = 'No-show') / COUNT(*), 2) AS noshow_rate_pct
FROM bookings_clean
GROUP BY fare_class;

SELECT booking_channel,
       COUNT(*) AS total_bookings,
       SUM(booking_status = 'Cancelled') AS cancelled,
       SUM(booking_status = 'No-show') AS no_show,
       ROUND(100 * SUM(booking_status = 'Cancelled') / COUNT(*), 2) AS cancel_rate_pct,
       ROUND(100 * SUM(booking_status = 'No-show') / COUNT(*), 2) AS noshow_rate_pct
FROM bookings_clean
GROUP BY booking_channel
ORDER BY cancel_rate_pct DESC;

SELECT f.flight_number,
       f.origin,
       f.destination,
       COUNT(*) AS total_bookings,
       SUM(b.booking_status = 'Cancelled') AS cancelled,
       SUM(b.booking_status = 'No-show') AS no_show,
       ROUND(100 * SUM(b.booking_status = 'Cancelled') / COUNT(*), 2) AS cancel_rate_pct,
       ROUND(100 * SUM(b.booking_status = 'No-show') / COUNT(*), 2) AS noshow_rate_pct
FROM bookings_clean b
JOIN flights f ON b.flight_number = f.flight_number
GROUP BY f.flight_number, f.origin, f.destination
ORDER BY cancel_rate_pct DESC;

WITH customer AS (
  SELECT passenger_id,
         COUNT(*) AS trips,
         SUM(fare_amount) AS revenue
  FROM bookings_clean
  WHERE booking_status = 'Confirmed'
  GROUP BY passenger_id
)
SELECT CASE WHEN trips >= 30 THEN 'Frequent (30+ trips)'
            WHEN trips >= 10 THEN 'Regular (10-29 trips)'
            ELSE 'Occasional (under 10 trips)' END AS segment,
       COUNT(*) AS customers,
       SUM(trips) AS total_trips,
       SUM(revenue) AS revenue,
       ROUND(100 * SUM(revenue) / (SELECT SUM(revenue) FROM customer), 2) AS revenue_share_pct
FROM customer
GROUP BY segment
ORDER BY revenue DESC;

WITH customer AS (
  SELECT passenger_id,
         COUNT(*) AS trips,
         SUM(fare_amount) AS revenue
  FROM bookings_clean
  WHERE booking_status = 'Confirmed'
  GROUP BY passenger_id
),
ranked AS (
  SELECT passenger_id, trips, revenue,
         RANK() OVER (ORDER BY revenue DESC) AS revenue_rank
  FROM customer
)
SELECT r.revenue_rank,
       r.passenger_id,
       p.passenger_name,
       p.home_city,
       r.trips,
       r.revenue
FROM ranked r
JOIN passengers p ON r.passenger_id = p.passenger_id
WHERE r.revenue_rank <= 10
ORDER BY r.revenue_rank;

SELECT fare_class,
       COUNT(*) AS confirmed_bookings,
       ROUND(AVG(fare_amount), 2) AS avg_fare,
       MIN(fare_amount) AS lowest_fare,
       MAX(fare_amount) AS highest_fare
FROM bookings_clean
WHERE booking_status = 'Confirmed'
GROUP BY fare_class
ORDER BY avg_fare;

DROP TABLE IF EXISTS class_seats;

CREATE TABLE class_seats (
  fare_class VARCHAR(20),
  seats_per_flight INT
);

INSERT INTO class_seats VALUES
  ('Economy', 24),
  ('Business', 4),
  ('First', 2);
  
  SELECT b.fare_class,
       COUNT(*) AS seats_sold,
       cs.seats_per_flight * fd.flight_dates AS seats_available,
       ROUND(100 * COUNT(*) / (cs.seats_per_flight * fd.flight_dates), 2) AS load_factor_pct
FROM bookings_clean b
JOIN class_seats cs ON b.fare_class = cs.fare_class
CROSS JOIN (
  SELECT COUNT(*) AS flight_dates
  FROM (SELECT DISTINCT flight_number, travel_date FROM bookings_clean) x
) fd
WHERE b.booking_status = 'Confirmed'
GROUP BY b.fare_class, cs.seats_per_flight, fd.flight_dates
ORDER BY load_factor_pct DESC;

CREATE OR REPLACE VIEW analysis_data AS
SELECT b.booking_id,
       b.passenger_id,
       p.passenger_name,
       b.flight_number,
       CONCAT(f.origin, '-', f.destination) AS route,
       b.booking_date,
       b.travel_date,
       MONTH(b.travel_date) AS travel_month_no,
       MONTHNAME(b.travel_date) AS travel_month,
       DAYNAME(b.travel_date) AS travel_day,
       b.fare_class,
       b.fare_amount,
       b.booking_channel,
       b.booking_status
FROM bookings_clean b
JOIN flights f ON b.flight_number = f.flight_number
JOIN passengers p ON b.passenger_id = p.passenger_id;

SELECT * FROM analysis_data;