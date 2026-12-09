use boston_311;

select st.service_name, count(*) as requests, round(100.0 * count(*) / (select count(*) from service_cases), 1) as pct_all_request
from service_cases sc join service_types st on sc.service_type_id = st.service_type_id
group by st.service_name
order by requests desc
limit 10;

with tagged as (select cl.neighborhood, st.service_name in ('Litter & Debris', 'Improper Trash Storage', 
	'Illegal Dumping or Disposal', 'Trash Placed Out Early', 'Overflowing Trash') as is_trash_litter
    from service_cases sc join service_types st on sc.service_type_id = st.service_type_id
    join case_locations cl on sc.case_id = cl.case_id
    where cl.neighborhood is not null)
select neighborhood, count(*) as all_requests, sum(is_trash_litter) as trash_litter_requests, 
	round(100.0 * sum(is_trash_litter) / count(*), 1) as pct_trash_litter
from tagged
group by neighborhood
having count(*) >= 500
order by trash_litter_requests desc;

select d.department_name, count(*) as closed_cases, round(avg(timestampdiff(second, sc.open_date, sc.close_date)) / 86400, 1) as avg_days_to_close,
	round(100.0 * sum(sc.on_time = 'ONTIME') / count(*), 1) as on_time_pct
from service_cases sc join teams t on sc.team_id = t.team_id
join departments d on t.department_id = d.department_id
where sc.case_status = 'Closed'
group by d.department_name
having count(*) >= 100
order by avg_days_to_close;

select cl.neighborhood, count(*) as closed_cases, round(avg(timestampdiff(second, sc.open_date, sc.close_date)) / 3600, 1) as avg_hours_to_close, 
	round(100.0 * sum(sc.on_time = 'ONTIME') / count(*), 1) as on_time_pct
from service_cases sc join service_types st on sc.service_type_id = st.service_type_id
join case_locations cl on sc.case_id = cl.case_id
where st.service_name in ('Litter & Debris', 'Improper Trash Storage', 
	'Illegal Dumping or Disposal', 'Trash Placed Out Early', 'Overflowing Trash')
    and sc.case_status = 'Closed' and cl.neighborhood is not null
group by cl.neighborhood
having count(*) >= 50
order by avg_hours_to_close desc;

with trash_complaints as (select a.zip_code, count(*) as trash_litter_complaints from service_cases sc join service_types st on sc.service_type_id = st.service_type_id
	join case_locations cl on sc.case_id = cl.case_id join addresses a on cl.address_id = a.address_id where st.service_name in ('Litter & Debris', 'Improper Trash Storage', 
	'Illegal Dumping or Disposal', 'Trash Placed Out Early', 'Overflowing Trash') group by a.zip_code), 
restaurant_inspections as (select a.zip_code, count(distinct l.licenseno) as restaurants_inspected, count(*) as inspections, 
	round(100.0 * sum(rl.outcome = 'fail') / count(*), 1) as fail_pct
from inspections i join inspection_results ir on i.result_code = ir.result_code
join result_labels rl on ir.result_label = rl.result_label
join isd_licenses l on i.licenseno = l.licenseno
join isd_locations loc on l.location_id = loc.location_id
join addresses a on loc.address_id = a.address_id
where rl.outcome in ('pass','fail') and l.category_code in ('FS', 'FT')
and i.inspected_at >= '2026-01-01' and sc.open_date >= '2026-01-01'
group by a.zip_code)
select r.zip_code, t.trash_litter_complaints, r.restaurants_inspected, 
	round(t.trash_litter_complaints / r.restaurants_inspected, 1) as complaints_per_restaurants, r.inspections, r.fail_pct
from restaurant_inspections r join trash_complaints t on r.zip_code = t.zip_code
join zip_codes z on r.zip_code = z.zip_code
where z.in_boston = TRUE and r.inspections >= 30
order by t.trash_litter_complaints desc;

select st.service_name,
       count(*) as closed_cases,
       round(avg(timestampdiff(second, sc.open_date, sc.close_date)) / 3600, 1) as avg_hours_to_close,
       round(100.0 * sum(sc.on_time = 'ONTIME') / count(*), 1) as on_time_pct
from service_cases sc
join service_types st on sc.service_type_id = st.service_type_id
where st.service_name in ('Litter & Debris', 'Improper Trash Storage',
                          'Illegal Dumping or Disposal', 'Trash Placed Out Early',
                          'Overflowing Trash')
  and sc.case_status = 'Closed'
group by st.service_name
order by avg_hours_to_close desc;

select month(sc.open_date, '%Y-%m') as yr_month,
       monthname(sc.open_date) as month_name,
       count(*) as trash_litter_requests
from service_cases sc
join service_types st on sc.service_type_id = st.service_type_id
where st.service_name in ('Litter & Debris', 'Improper Trash Storage',
                          'Illegal Dumping or Disposal', 'Trash Placed Out Early',
                          'Overflowing Trash')
group by month_num, month_name
order by month_num;

select st.service_name, count(*) AS requests
from service_cases sc
join service_types st on sc.service_type_id = st.service_type_id
where st.service_name like '%food%'
   or st.service_name like '%restaurant%'
   or st.service_name like '%establishment%'
   or st.service_name like '%sanit%'
   or st.service_name like '%grease%'
   or st.service_name like '%rodent%'
group by st.service_name
order by requests desc;

select st.service_name, count(*) as closed_cases, 
	round(100.0 * sum(sc.on_time = 'ONTIME') / count(*), 1) as on_time_pct
from service_cases sc join 
	service_types st on sc.service_type_id = st.service_type_id
where sc.case_status = 'Closed'
group by st.service_name
having count(*) >= 100
order by on_time_pct
limit 10;

select st.service_name, count(*) AS requests
from service_cases sc
join service_types st on sc.service_type_id = st.service_type_id
group by st.service_name
order by requests desc;

