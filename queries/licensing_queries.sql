-- ============================================================
-- CS3200 Project: Boston Restaurant Records
-- Section: Licensing & alcohol (Alexandra)
-- Pass/fail rule (matches the team's result mapping): only inspections whose
-- outcome is 'pass' or 'fail' are counted. Administrative, closure, and
-- error results are excluded.
-- Licensing Board data is linked to inspections through the address
-- (lb_licenses -> isd_locations -> isd_licenses -> inspections), so only
-- licenses that match an inspected location are included (about 81%).
-- ============================================================


-- Q5: Do restaurants with alcohol licenses have different inspection outcomes
-- from those without?
-- An address counts as "serves alcohol" if any license there serves alcohol.
-- Compares the share of failed inspections between the two groups.
WITH addr_alcohol AS (
    SELECT l.address_id,
           MAX(a.serves_alcohol) AS serves_alcohol
    FROM lb_licenses l
    JOIN lb_license_types t ON t.license_type = l.license_type
    JOIN lb_alcohol_types a ON a.alcohol_type = t.alcohol_type
    WHERE l.address_id IS NOT NULL
    GROUP BY l.address_id
),
addr_results AS (
    SELECT il.address_id,
           SUM(rl.outcome = 'fail') AS fails,
           COUNT(*) AS total
    FROM isd_locations il
    JOIN isd_licenses isl ON isl.location_id = il.location_id
    JOIN inspections i ON i.licenseno = isl.licenseno
    JOIN inspection_results ir ON ir.result_code = i.result_code
    JOIN result_labels rl ON rl.result_label = ir.result_label
    WHERE rl.outcome IN ('pass', 'fail')
    GROUP BY il.address_id
)
SELECT aa.serves_alcohol,
       COUNT(*) AS addresses,
       SUM(ar.fails) AS total_fails,
       SUM(ar.total) AS total_inspections,
       ROUND(100 * SUM(ar.fails) / SUM(ar.total), 1) AS fail_pct
FROM addr_alcohol aa
JOIN addr_results ar ON ar.address_id = aa.address_id
GROUP BY aa.serves_alcohol;


-- Q6: Are places that stay open late (closing after 1 AM, or open 24 hours)
-- cited more for sanitation than places that close earlier?
-- "Sanitation" violations are violation types whose description is about
-- cleaning/sanitizing (equipment, utensils, linens, premises), warewashing,
-- pests, or waste/sewage/refuse. Excluded: cleanability design rules,
-- hand/clothing hygiene, and pesticide/toxic-chemical storage.
-- Closing times after midnight (01:30 to 06:00) count as late-night.
-- Licenses with no closing time and not open 24 hours are excluded.
-- Compares sanitation violations per inspection; also shows the fail rate.
WITH addr_hours AS (
    SELECT l.address_id,
           MAX(l.open_24_hours = 1
               OR (l.closing_time > '01:00' AND l.closing_time <= '06:00')) AS is_late_night
    FROM lb_licenses l
    WHERE l.address_id IS NOT NULL
      AND (l.open_24_hours = 1 OR l.closing_time IS NOT NULL)
    GROUP BY l.address_id
),
san_viol AS (
    SELECT iv.inspection_id, COUNT(*) AS n_viol
    FROM inspection_violations iv
    JOIN violation_types vt ON vt.violation_code = iv.violation_code
    WHERE (vt.description LIKE '%clean%'
        OR vt.description LIKE '%sanitiz%'
        OR vt.description LIKE '%soiled%'
        OR vt.description LIKE '%warewash%'
        OR vt.description LIKE '%dishwash%'
        OR vt.description LIKE '%pest%'
        OR vt.description LIKE '%insect%'
        OR vt.description LIKE '%rodent%'
        OR vt.description LIKE '%vermin%'
        OR vt.description LIKE '%refuse%'
        OR vt.description LIKE '%receptacle%'
        OR vt.description LIKE '%litter%'
        OR vt.description LIKE '%sewage%'
        OR vt.description LIKE '%waste%'
        OR vt.description LIKE '%mop%')
      AND vt.description NOT LIKE '%cleanab%'
      AND vt.description NOT LIKE '%pesticide%'
      AND vt.description NOT LIKE '%toxic%'
      AND vt.description NOT LIKE '%poisonous%'
      AND vt.description NOT LIKE '%hair restraint%'
      AND vt.description NOT LIKE '%outer clothing%'
      AND vt.description NOT LIKE '%hands and arms%'
    GROUP BY iv.inspection_id
),
addr_results AS (
    SELECT il.address_id,
           SUM(rl.outcome = 'fail') AS fails,
           COUNT(*) AS total,
           SUM(COALESCE(sv.n_viol, 0)) AS sanitation_violations
    FROM isd_locations il
    JOIN isd_licenses isl ON isl.location_id = il.location_id
    JOIN inspections i ON i.licenseno = isl.licenseno
    JOIN inspection_results ir ON ir.result_code = i.result_code
    JOIN result_labels rl ON rl.result_label = ir.result_label
    LEFT JOIN san_viol sv ON sv.inspection_id = i.inspection_id
    WHERE rl.outcome IN ('pass', 'fail')
    GROUP BY il.address_id
)
SELECT ah.is_late_night,
       COUNT(*) AS addresses,
       SUM(ar.total) AS total_inspections,
       SUM(ar.sanitation_violations) AS total_sanitation_violations,
       ROUND(SUM(ar.sanitation_violations) / SUM(ar.total), 2) AS sanitation_violations_per_inspection,
       ROUND(100 * SUM(ar.fails) / SUM(ar.total), 1) AS fail_pct
FROM addr_hours ah
JOIN addr_results ar ON ar.address_id = ah.address_id
GROUP BY ah.is_late_night;


-- Q7: Does seating capacity relate to violation counts?
-- Addresses are grouped by their largest licensed capacity (licenses with no
-- capacity are excluded). For each group, shows total violations and violations
-- per inspection (so busier places that are inspected more often are comparable).
-- Also shows the fail rate for comparison.
WITH addr_cap AS (
    SELECT l.address_id,
           MAX(l.capacity) AS capacity
    FROM lb_licenses l
    WHERE l.address_id IS NOT NULL
      AND l.capacity IS NOT NULL
    GROUP BY l.address_id
),
viol AS (
    SELECT inspection_id, COUNT(*) AS n_viol
    FROM inspection_violations
    GROUP BY inspection_id
),
addr_results AS (
    SELECT il.address_id,
           SUM(rl.outcome = 'fail') AS fails,
           COUNT(*) AS total,
           SUM(COALESCE(v.n_viol, 0)) AS violations
    FROM isd_locations il
    JOIN isd_licenses isl ON isl.location_id = il.location_id
    JOIN inspections i ON i.licenseno = isl.licenseno
    JOIN inspection_results ir ON ir.result_code = i.result_code
    JOIN result_labels rl ON rl.result_label = ir.result_label
    LEFT JOIN viol v ON v.inspection_id = i.inspection_id
    WHERE rl.outcome IN ('pass', 'fail')
    GROUP BY il.address_id
)
SELECT CASE WHEN ac.capacity < 50 THEN '1) Under 50'
            WHEN ac.capacity < 150 THEN '2) 50-149'
            WHEN ac.capacity < 300 THEN '3) 150-299'
            ELSE '4) 300+' END AS capacity_group,
       COUNT(*) AS addresses,
       SUM(ar.total) AS total_inspections,
       SUM(ar.violations) AS total_violations,
       ROUND(SUM(ar.violations) / SUM(ar.total), 2) AS violations_per_inspection,
       ROUND(100 * SUM(ar.fails) / SUM(ar.total), 1) AS fail_pct
FROM addr_cap ac
JOIN addr_results ar ON ar.address_id = ac.address_id
GROUP BY capacity_group
ORDER BY capacity_group;