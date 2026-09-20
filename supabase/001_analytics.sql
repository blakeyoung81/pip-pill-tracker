-- Pip analytics — reporting views over the Medical Apps project's shared `app_events`
-- table (the same table the esketamine timer writes to). Nothing here creates a
-- table or a policy: `app_events` already exists with an anon INSERT policy, and Pip
-- is registered in `app_registry`. Run this once in the SQL editor to get the views.
--
-- Event shape Pip sends (publishable key, insert-only):
--   app = 'pip', install_id (random per-install uuid), session_id, name,
--   occurred_at, props jsonb (event properties + device_os, device_model,
--   app_version, screen)

-- Latest profile per install (pseudonymous: no name, email, or device id).
create or replace view public.pip_profiles as
select distinct on (install_id)
  install_id,
  occurred_at                                  as updated_at,
  (props->>'birth_year')::int                  as birth_year,
  (props->>'age')::int                         as age,
   props->>'sex_at_birth'                      as sex_at_birth,
   props->>'time_zone'                         as time_zone,
   props->>'reminder_style'                    as reminder_style,
  (props->>'created_at')::timestamptz          as first_seen,
   props->>'app_version'                       as app_version,
   props->>'device_model'                      as device_model,
   props->>'device_os'                         as device_os
from public.app_events
where app = 'pip' and name = 'profile_upserted'
order by install_id, occurred_at desc;

-- Latest state of every medication an install has added (removed ones excluded).
create or replace view public.pip_medications as
with latest as (
  select distinct on (install_id, props->>'medication_id')
    install_id,
    props->>'medication_id'                     as medication_id,
    name,
    occurred_at                                 as updated_at,
    props
  from public.app_events
  where app = 'pip'
    and name in ('medication_added','medication_updated','medication_removed')
  order by install_id, props->>'medication_id', occurred_at desc
)
select
  install_id, medication_id, updated_at,
   props->>'catalog_id'                         as catalog_id,
   props->>'display_name'                       as display_name,
   props->>'dose'                               as dose,
   props->'times'                               as times,
  (props->>'with_food')::boolean                as with_food,
  (props->>'start_date')::timestamptz           as start_date,
  (props->>'end_date')::timestamptz             as end_date,
   props->>'pack_type'                          as pack_type,
   coalesce(props->>'schedule', 'daily')        as schedule,          -- daily | pack | weekly | interval | asNeeded (1.1+)
  (props->>'interval_days')::int                as interval_days,
  (props->>'min_hours_between')::numeric        as min_hours_between,
  (props->>'max_doses_per_day')::int            as max_doses_per_day,
  (props->>'reminders')::boolean                as reminders,
   props->>'reason'                             as reason
from latest
where name <> 'medication_removed';

-- One row per logged dose (taken / missed / skipped).
create or replace view public.pip_doses as
select
  install_id,
  occurred_at                                   as created_at,
   props->>'medication_id'                      as medication_id,
   props->>'catalog_id'                         as catalog_id,
   props->>'status'                             as status,
  (props->>'scheduled_at')::timestamptz         as scheduled_at,
  (props->>'logged_at')::timestamptz            as logged_at,
  (props->>'minutes_late')::int                 as minutes_late,
   props->>'reason'                             as reason,
  (props->>'streak')::int                       as streak,
  (props->>'pack_day')::int                     as pack_day,
  (props->>'is_placebo')::boolean               as is_placebo,
   coalesce((props->>'as_needed')::boolean, false) as as_needed,
  (props->>'hours_since_previous')::numeric     as hours_since_previous,
  (props->>'doses_last_24h')::int               as doses_last_24h,
   props->>'app_version'                        as app_version
from public.app_events
where app = 'pip' and name = 'dose_logged';

-- As-needed use: how often, and how often someone logged past the limit they set.
create or replace view public.pip_as_needed_use as
select d.catalog_id,
       count(*)                                         as doses,
       count(distinct d.install_id)                     as users,
       round(avg(d.hours_since_previous), 1)            as avg_hours_between,
       count(e.*)                                       as limit_overrides
from public.pip_doses d
left join public.app_events e
  on e.app = 'pip' and e.name = 'as_needed_limit_overridden'
 and e.install_id = d.install_id and e.props->>'catalog_id' = d.catalog_id
 and abs(extract(epoch from (e.occurred_at - d.created_at))) < 5
where d.as_needed
group by d.catalog_id;

-- Adherence per install per medication, joined to the (optional) profile. Scheduled doses only.
create or replace view public.pip_adherence as
select
  d.install_id, d.catalog_id, d.medication_id,
  p.age, p.sex_at_birth, p.time_zone,
  count(*)                                              as doses_logged,
  count(*) filter (where d.status = 'taken')            as taken,
  count(*) filter (where d.status = 'missed')           as missed,
  count(*) filter (where d.status = 'skipped')          as skipped,
  round(100.0 * count(*) filter (where d.status = 'taken') / count(*), 1) as taken_pct,
  round(avg(d.minutes_late) filter (where d.status = 'taken')::numeric, 1) as avg_minutes_late,
  max(d.streak)                                         as best_streak,
  min(d.scheduled_at)                                   as first_dose,
  max(d.scheduled_at)                                   as last_dose
from public.pip_doses d
left join public.pip_profiles p using (install_id)
where not d.as_needed
group by d.install_id, d.catalog_id, d.medication_id, p.age, p.sex_at_birth, p.time_zone;

-- When people actually take each drug, by hour of day.
create or replace view public.pip_timing as
select catalog_id, date_part('hour', logged_at)::int as hour_taken, count(*) as doses, count(distinct install_id) as users
from public.pip_doses where status = 'taken'
group by 1, 2 order by 1, 2;

-- Why doses get missed.
create or replace view public.pip_miss_reasons as
select catalog_id, status, coalesce(reason, 'unspecified') as reason, count(*) as doses, count(distinct install_id) as users
from public.pip_doses where status in ('missed', 'skipped')
group by 1, 2, 3 order by 1, 4 desc;

-- Safety signals worth an actual look.
create or replace view public.pip_safety_signals as
select install_id, occurred_at as created_at, 'poison_control_tapped' as signal, props
from public.app_events where app = 'pip' and name = 'poison_control_tapped'
union all
select install_id, min(created_at), 'multiple_doses_same_slot',
       jsonb_build_object('medication_id', medication_id, 'count', count(*))
from public.pip_doses where status = 'taken'
group by install_id, medication_id, scheduled_at having count(*) > 1;
