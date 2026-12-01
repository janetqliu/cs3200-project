-- =====================================================================
-- Michelin research questions — MySQL 8.0+ (uses CTEs, window functions,
-- ST_Distance_Sphere)
--
-- ASSUMPTIONS TO VERIFY against your data before trusting the numbers:
--   * Date/time TEXT columns are ISO-formatted ('YYYY-MM-DD ...'), so
--     DATE()/DATEDIFF() parse them directly.
--   * result_labels.outcome uses 'Fail' for failed inspections.
SELECT DISTINCT outcome FROM result_labels;
--   * inspection_violations.violation_status = 'Pass' means corrected.
SELECT DISTINCT violation_status FROM inspection_violations;
--   * service_cases.on_time uses 'ONTIME' / 'OVERDUE'.
SELECT DISTINCT on_time FROM service_cases;
-- =====================================================================


-- ---------------------------------------------------------------------
-- SETUP 1: Link each Michelin restaurant to its ISD food license(s).
-- Match on the same address AND the same normalized name, so we don't pick up
-- other businesses that share a building. Dropping the name_key condition
-- raises recall but risks false matches (food halls, hotels, multi-tenant buildings).
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW michelin_isd_links AS
SELECT mr.michelin_id,
       mr.name,
       mr.award,
       mr.cuisine,
       mr.price,
       mr.green_star,
       il.licenseno,
       il.category_code,
       a.zip_code,
       loc.neighborhood
FROM michelin_restaurants mr
JOIN addresses      a   ON a.address_id    = mr.address_id
JOIN isd_locations  loc ON loc.address_id  = mr.address_id
JOIN isd_licenses   il  ON il.location_id  = loc.location_id
WHERE il.name_key = mr.name_key;


-- ---------------------------------------------------------------------
-- SETUP 2: One row per inspection, with its outcome, violation count,
-- and worst severity. Every question below reuses this view.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW inspection_summary AS
SELECT i.inspection_id,
       i.licenseno,
       DATE(i.inspected_at)               AS inspected_on,
       rl.outcome,
       COUNT(iv.violation_id)             AS n_violations,
       COALESCE(MAX(sl.severity_rank), 0) AS max_severity_rank
FROM inspections i
LEFT JOIN inspection_results    ir ON ir.result_code    = i.result_code
LEFT JOIN result_labels         rl ON rl.result_label   = ir.result_label
LEFT JOIN inspection_violations iv ON iv.inspection_id  = i.inspection_id
LEFT JOIN violation_types       vt ON vt.violation_code = iv.violation_code
LEFT JOIN severity_levels       sl ON sl.severity_level = vt.severity_level
GROUP BY i.inspection_id, i.licenseno, i.inspected_at, rl.outcome;


-- ---------------------------------------------------------------------
-- CHECK FIRST: How many Michelin restaurants can be linked to the other
-- datasets, broken down by award?
-- Report this alongside the results; a low link rate limits every
-- question below.
-- ---------------------------------------------------------------------
SELECT mr.award,
       COUNT(*) AS michelin_restaurants,
       SUM(EXISTS (SELECT 1 FROM michelin_isd_links l
                   WHERE l.michelin_id = mr.michelin_id))          AS linked_to_isd,
       SUM(EXISTS (SELECT 1 FROM michelin_isd_links l
                   JOIN inspections i ON i.licenseno = l.licenseno
                   WHERE l.michelin_id = mr.michelin_id))          AS with_inspections,
       SUM(EXISTS (SELECT 1 FROM lb_licenses lb
                   WHERE lb.address_id = mr.address_id
                     AND (lb.name_key = mr.name_key
                          OR lb.business_name_key = mr.name_key))) AS linked_to_lb
FROM michelin_restaurants mr
GROUP BY mr.award
ORDER BY michelin_restaurants DESC;


-- =====================================================================
-- Q1. Do Michelin-listed restaurants have cleaner inspection records than
--     other restaurants in the same ZIP code?
--     michelin_restaurants → addresses → isd_locations → isd_licenses
--       → inspections
-- Peers are restricted to the same license categories the Michelin places
-- hold, so we compare restaurants with restaurants, not with corner stores.
-- =====================================================================
WITH m_lic AS (
    SELECT DISTINCT licenseno, zip_code FROM michelin_isd_links
),
m_cats AS (
    SELECT DISTINCT category_code FROM michelin_isd_links
),
peers AS (
    SELECT il.licenseno, a.zip_code
    FROM isd_licenses il
    JOIN isd_locations loc ON loc.location_id = il.location_id
    JOIN addresses     a   ON a.address_id    = loc.address_id
    WHERE il.category_code IN (SELECT category_code FROM m_cats)
      AND a.zip_code       IN (SELECT zip_code FROM m_lic)
      AND il.licenseno NOT IN (SELECT licenseno FROM m_lic)
),
grouped AS (
    SELECT licenseno, zip_code, 'Michelin' AS grp FROM m_lic
    UNION ALL
    SELECT licenseno, zip_code, 'Other'    AS grp FROM peers
)
SELECT g.zip_code,
       g.grp,
       COUNT(DISTINCT g.licenseno)          AS establishments,
       COUNT(s.inspection_id)               AS inspections,
       ROUND(AVG(s.outcome = 'fail'), 3)    AS fail_rate,
       ROUND(AVG(s.n_violations), 2)        AS violations_per_inspection,
       ROUND(AVG(s.max_severity_rank), 2)   AS avg_worst_severity
FROM grouped g
JOIN inspection_summary s ON s.licenseno = g.licenseno
GROUP BY g.zip_code, g.grp
ORDER BY g.zip_code, g.grp;


-- =====================================================================
-- Q2. What do the most-cited violations at Michelin restaurants look like,
--     compared with citywide?
--     michelin_isd_links → inspections → inspection_violations
--       → violation_types → severity_levels
-- over_representation > 1 means the violation makes up a bigger share of
-- Michelin citations than of citywide citations.
-- =====================================================================
WITH m_viol AS (
    SELECT iv.violation_code, COUNT(*) AS n
    FROM inspection_violations iv
    JOIN inspections i ON i.inspection_id = iv.inspection_id
    WHERE i.licenseno IN (SELECT licenseno FROM michelin_isd_links)
    GROUP BY iv.violation_code
),
city_viol AS (
    SELECT violation_code, COUNT(*) AS n
    FROM inspection_violations
    GROUP BY violation_code
),
city_total AS (
    SELECT SUM(n) AS total FROM city_viol
)
SELECT vt.violation_code,
       vt.description,
       sl.severity_label,
       m.n                                              AS michelin_count,
       ROUND(100 * m.n / SUM(m.n) OVER (), 2)           AS michelin_pct,
       ROUND(100 * c.n / ct.total, 2)                   AS citywide_pct,
       ROUND((m.n / SUM(m.n) OVER ()) / (c.n / ct.total), 2) AS over_representation
FROM m_viol m
JOIN city_viol c        ON c.violation_code  = m.violation_code
CROSS JOIN city_total ct
JOIN violation_types vt ON vt.violation_code = m.violation_code
LEFT JOIN severity_levels sl ON sl.severity_level = vt.severity_level
ORDER BY m.n DESC
LIMIT 15;


-- =====================================================================
-- Q3. Does award tier (stars vs. Bib Gourmand vs. listed only) relate to
--      how often a restaurant fails and how severe its violations are?
--      michelin_awards → michelin_restaurants → … → inspection_summary
-- =====================================================================
SELECT ma.award,
       ma.stars,
       ma.is_bib_gourmand,
       COUNT(DISTINCT l.michelin_id)        AS restaurants,
       COUNT(s.inspection_id)               AS inspections,
       ROUND(AVG(s.outcome = 'Fail'), 3)    AS fail_rate,
       ROUND(AVG(s.n_violations), 2)        AS violations_per_inspection,
       ROUND(AVG(s.max_severity_rank), 2)   AS avg_worst_severity
FROM michelin_isd_links l
JOIN michelin_awards    ma ON ma.award    = l.award
JOIN inspection_summary s  ON s.licenseno = l.licenseno
GROUP BY ma.award, ma.stars, ma.is_bib_gourmand
ORDER BY ma.stars DESC, ma.is_bib_gourmand DESC;


-- =====================================================================
-- Q4. When Michelin restaurants are cited, do they correct violations
--      faster than other restaurants, and does that differ by severity?
--      inspection_violations (violation_at → status_changed_at)
--        → violation_types → severity_levels
-- =====================================================================
WITH m_cats AS (
    SELECT DISTINCT category_code FROM michelin_isd_links
),
viol AS (
    SELECT iv.violation_id,
           i.licenseno IN (SELECT licenseno FROM michelin_isd_links) AS is_michelin,
           COALESCE(sl.severity_label, 'Unknown')                   AS severity_label,
           sl.severity_rank,
           DATEDIFF(iv.status_changed_at, iv.violation_at)          AS days_to_resolve
    FROM inspection_violations iv
    JOIN inspections  i  ON i.inspection_id = iv.inspection_id
    JOIN isd_licenses il ON il.licenseno    = i.licenseno
    LEFT JOIN violation_types vt ON vt.violation_code = iv.violation_code
    LEFT JOIN severity_levels sl ON sl.severity_level = vt.severity_level
    WHERE il.category_code IN (SELECT category_code FROM m_cats)
      AND iv.violation_status = 'pass'
      AND iv.status_changed_at IS NOT NULL
)
SELECT IF(is_michelin, 'Michelin', 'Other')    AS grp,
       severity_label,
       COUNT(*)                                AS resolved_violations,
       ROUND(AVG(days_to_resolve), 1)          AS avg_days_to_resolve,
       ROUND(AVG(days_to_resolve <= 30), 3)    AS share_within_30_days
FROM viol
WHERE days_to_resolve >= 0
GROUP BY is_michelin, severity_label, severity_rank
ORDER BY severity_rank, grp;


-- =====================================================================
-- Q5. What kinds of 311 complaints cluster within 150 m of Michelin
--      restaurants, and are they closed on time as often as citywide?
--      michelin_restaurants (lat/long) ↔ case_locations (lat/long)
--        → service_cases → service_types
-- The BETWEEN box (~165 m) is a cheap prefilter before the exact distance.
-- =====================================================================
WITH nearby AS (
    SELECT DISTINCT cl.case_id
    FROM michelin_restaurants mr
    JOIN case_locations cl
      ON cl.latitude  BETWEEN mr.latitude  - 0.0015 AND mr.latitude  + 0.0015
     AND cl.longitude BETWEEN mr.longitude - 0.0020 AND mr.longitude + 0.0020
    WHERE ST_Distance_Sphere(POINT(mr.longitude, mr.latitude),
                             POINT(cl.longitude, cl.latitude)) <= 150
),
cases AS (
    SELECT st.service_name,
           sc.on_time,
           n.case_id IS NOT NULL AS near_michelin
    FROM service_cases sc
    JOIN service_types st ON st.service_type_id = sc.service_type_id
    LEFT JOIN nearby n    ON n.case_id = sc.case_id
),
totals AS (
    SELECT SUM(near_michelin) AS near_total, COUNT(*) AS city_total FROM cases
)
SELECT c.service_name,
       SUM(c.near_michelin)                                       AS near_michelin_cases,
       ROUND(100 * SUM(c.near_michelin) / t.near_total, 2)        AS near_michelin_pct,
       ROUND(100 * COUNT(*) / t.city_total, 2)                    AS citywide_pct,
       ROUND(AVG(CASE WHEN c.near_michelin THEN c.on_time = 'ONTIME' END), 3) AS on_time_near,
       ROUND(AVG(c.on_time = 'ONTIME'), 3)                        AS on_time_citywide
FROM cases c
CROSS JOIN totals t
GROUP BY c.service_name, t.near_total, t.city_total
ORDER BY near_michelin_cases DESC
LIMIT 15;

show tables;
select * from michelin_restaurants;
SELECT mr.michelin_id, mr.name, mr.name_key, mr.address_id,
       a.address_std, mr.latitude, mr.longitude
FROM michelin_restaurants mr
LEFT JOIN addresses_std a ON a.address_id = mr.address_id
WHERE mr.michelin_id NOT IN (
    SELECT mr2.michelin_id
    FROM michelin_restaurants mr2
    JOIN isd_locations loc ON loc.address_id = mr2.address_id
    JOIN isd_licenses il   ON il.location_id = loc.location_id
    WHERE il.name_key = mr2.name_key
)
ORDER BY mr.name;
SELECT mr.name AS michelin_name, mr.name_key AS michelin_key,
       il.licenseno, il.dba_name, il.business_name, il.name_key AS isd_key,
       il.category_code, il.license_status
FROM michelin_restaurants mr
JOIN isd_locations loc ON loc.address_id = mr.address_id
JOIN isd_licenses il   ON il.location_id = loc.location_id
WHERE mr.michelin_id in ('311-omakase', 'carmelina-s', 'la-padrona', 'mooncusser', 'neptune-oyster',
						'somaek', 'wa-shin', 'woods-hill-pier-4', 'zhi-wei-cafe');
                        
SELECT il.licenseno, il.dba_name, il.business_name, il.name_key,
       a.address_std, il.license_status
FROM isd_licenses il
JOIN isd_locations loc ON loc.location_id = il.location_id
LEFT JOIN addresses_std a ON a.address_id = loc.address_id
WHERE il.dba_name LIKE '%neptune%'
   OR il.business_name LIKE '%neptune%';