create database michelin_project;

use michelin_project;

select count(*) from michelin;
select count(*) from permits;

select award, count(*) as restaurants
from michelin
where location = 'Boston, MA, USA'
group by award
order by restaurants desc;

select location, count(*) as restaurants, sum(stars >= 1) as starred, round(100 * sum(stars >= 1) / count(*), 1) as pct_starred
from michelin
where location like '%, USA'
group by location
having count(*) >= 15
order by pct_starred desc;

select award, count(*) as restaurants, round(avg(price_level), 2) as avg_price_level
from michelin
group by award
order by avg_price_level desc;

select m.Name, m.Award, p.businessname, p.address, p.licensecat
from michelin m left join permits p on m.name_key = p.name_key
where m.location = 'Boston, MA, USA'
order by p.businessname is NULL, m.Name;

with boston_michelin as (select substring_index(substring_index(address, ', ', -2), ',', 1) as zip
	from michelin 
    where location = 'Boston, MA, USA'), 
fs_permits as (select zip, count(*) as full_service_permits from permits where licensecat = 'FS' group by zip)
select b.zip, count(*) as restaurants, f.full_service_permits, round(100.0 * count(*) / f.full_service_permits, 1) as pct_michelin
from boston_michelin b join fs_permits f on b.zip = f.zip
group by b.zip, f.full_service_permits
order by restaurants desc, pct_michelin desc;


