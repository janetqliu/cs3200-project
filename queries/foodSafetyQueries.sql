use fu7oljiy28gzsc8n;
-- select count(*) from inspections;
-- SHOW TABLES;

-- DESCRIBE isd_locations;
-- DESCRIBE violation_types;
-- DESCRIBE inspection_violations;
-- DESCRIBE isd_licenses;

-- Q1a. Which neighborhoods have the highest share of failed inspections? overall fail rate plus fail rate in four periods
select loc.neighborhood,
       count(*) as inspections,
       round(100 * avg(rl.outcome = 'fail'), 1) as fail_pct
from inspections i
join inspection_results ir on ir.result_code = i.result_code
join result_labels rl on rl.result_label = ir.result_label
join isd_licenses l on l.licenseno = i.licenseno
join isd_locations loc on loc.location_id = l.location_id
where rl.outcome in ('pass', 'fail')
  and loc.neighborhood is not null
group by loc.neighborhood
having count(*) >= 500
order by fail_pct desc;

-- Q1b. Has that changed over 2006–2026? Year-by-year fail rate per neighborhood (long format, for charts)
select loc.neighborhood,
       YEAR(i.inspected_at) as yr,
       count(*) as inspections,
       round(100*AVG(rl.outcome='fail'),1) as fail_pct
from inspections i
join inspection_results ir on ir.result_code = i.result_code
join result_labels rl on rl.result_label = ir.result_label
join isd_licenses l on l.licenseno = i.licenseno
join isd_locations loc on loc.location_id = l.location_id
where rl.outcome in ('pass','fail')
  and loc.neighborhood is not null
group by loc.neighborhood, yr
order by loc.neighborhood, yr;


-- Q2a. Top 20 most-cited violation types
select vt.violation_code,
       vt.description,
       vt.severity_level,
       count(*) as times_cited
from inspection_violations iv
join violation_types vt on vt.violation_code = iv.violation_code
group by vt.violation_code, vt.description, vt.severity_level
order by times_cited DESC
LIMIT 20;

-- Q2b. Critical violations ranked by lift: fail rate when cited
-- compared with the overall baseline fail rate
select s.violation_code,
       vt.description,
       count(*) as inspections_where_only_critical,
       sum(rl.outcome = 'fail') as fails,
       round(100 * avg(rl.outcome = 'fail'), 1) as fail_pct
from (
    -- inspections with exactly one critical item marked Fail
    select c.inspection_id, min(c.violation_code) as violation_code
    from (
        select distinct iv.inspection_id, iv.violation_code
        from inspection_violations iv
        join violation_types vt on vt.violation_code = iv.violation_code
        join severity_levels sl on sl.severity_level = vt.severity_level
        where sl.severity_rank = (select max(severity_rank) from severity_levels)
          and iv.violation_status = 'Fail'
    ) as c
    group by c.inspection_id
    having count(*) = 1
) as s
join inspections i on i.inspection_id = s.inspection_id
join inspection_results ir on ir.result_code = i.result_code
join result_labels rl on rl.result_label = ir.result_label
join violation_types vt on vt.violation_code = s.violation_code
where rl.outcome in ('pass', 'fail')
group by s.violation_code, vt.description
having count(*) >= 100
order by fail_pct desc
limit 20;

-- Q3a. overall comparison
select l.category_code,
       count(DISTINCT l.licenseno) as licenses,
       count(*) as inspections,
       sum(rl.outcome = 'fail') as fails,
       round(100*AVG(rl.outcome = 'fail'),1) as fail_pct
from inspections i
join inspection_results ir on ir.result_code = i.result_code
join result_labels rl on rl.result_label = ir.result_label
join isd_licenses l on l.licenseno= i.licenseno
where rl.outcome in ('pass','fail')
  and l.category_code in ('FS','FT')
group by l.category_code;

-- Q3b. Same comparison year by year (does the gap hold over time?)
select year(i.inspected_at) as yr,
       l.category_code,
       count(*) as inspections,
       round(100 * avg(rl.outcome = 'fail'), 1) as fail_pct
from inspections i
join inspection_results ir on ir.result_code = i.result_code
join result_labels rl on rl.result_label = ir.result_label
join isd_licenses l on l.licenseno = i.licenseno
where rl.outcome in ('pass', 'fail')
  and l.category_code in ('FS', 'FT')
group by yr, l.category_code
order by yr, l.category_code;


-- Q4-setup. One row per streak of consecutive same-outcome inspections.
--   If you lack create VIEW rights, paste the body (from with seq ...)
--   in front of each Q4 query below and replace outcome_streaks with it.
create or replace view outcome_streaks as
with seq as (
  select i.licenseno, i.inspected_at,
         (rl.outcome = 'fail') as failed,
         ROW_NUMBER() over (PARTITION BY i.licenseno
                            order by i.inspected_at, i.inspection_id) as rn_all,
         ROW_NUMBER() over (PARTITION BY i.licenseno, (rl.outcome = 'fail')
                            order by i.inspected_at, i.inspection_id) as rn_grp
  from inspections i
  join inspection_results ir ON ir.result_code  = i.result_code
  join result_labels rl ON rl.result_label = ir.result_label
  where rl.outcome IN ('pass','fail')
),
streaks as (
  select licenseno, failed,
         count(*) as streak_len,
         min(inspected_at) as streak_start,
         max(inspected_at) as streak_end
  from seq
  group by licenseno, failed, rn_all - rn_grp
)
select s.*,
       lead(streak_start) over (PARTITION BY licenseno
                                order by streak_start) as next_pass_at
from streaks s;

-- Q4a. Top 25 repeat offenders (3+ consecutive fails)
select o.licenseno,
       case when l.dba_name is null or l.dba_name = '' then l.business_name
            else l.dba_name
       end as display_name,
       l.license_status,
       max(o.streak_len) as longest_fail_streak,
       sum(o.streak_len >= 3) as streaks_of_3_plus,
       round(avg(datediff(o.next_pass_at, o.streak_start)), 0) as avg_days_to_pass
from outcome_streaks o
join isd_licenses l on l.licenseno = o.licenseno
where o.failed = 1
group by o.licenseno, display_name, l.license_status
having max(o.streak_len) >= 3
order by longest_fail_streak desc, streaks_of_3_plus desc
limit 25;

-- Q4b. Days from first fail to next pass, by length of the fail streak
select streak_len as consecutive_fails,
       count(*) as streaks,
       round(avg(datediff(next_pass_at, streak_start)), 0) as avg_days_first_fail_to_pass,
       sum(next_pass_at is null) as never_passed_since
from outcome_streaks
where failed = 1
group by streak_len
order by streak_len;

-- Q4c. Unresolved fail streaks split by license status
--      (closed businesses vs. still-active ones)
select l.license_status,
       count(*) as unresolved_fail_streaks
from outcome_streaks o
join isd_licenses l on l.licenseno = o.licenseno
where o.failed = 1
  and o.next_pass_at is null
group by l.license_status;

