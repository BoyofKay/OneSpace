-- D219. Requires 0355. QA first, Production only with the owner's approval.
-- Automatic come-back messages, ideas and holiday messages (owner approved 24 Dec 2026).
--  * Off until private.promo_settings.enabled is true. Turning it off also stops the queue.
--  * One announcements switch per person: on for Android and off for iPhone until they choose.
--  * At most one automatic message in 7 days, between 10:00 and 20:00 in the person's time zone.
-- Only timing, language, holiday countries and living arrangement are read, never content.
set local lock_timeout = '5s';

-- 1. The switch ------------------------------------------------------------------
alter table private.announcement_consent add column enabled boolean not null default true;
comment on table private.announcement_consent is
 'One row per person who answered. No row: on for Android once automatic messages are live, off for iPhone (D219).';

create table private.promo_settings(
 singleton boolean primary key default true check(singleton),
 enabled boolean not null default false,
 changed_at timestamptz not null default now()
);
insert into private.promo_settings default values;

-- The Android default waits for the master switch, so nobody is included before the app and
-- the privacy text that describe it are live. No released app had the earlier switch.
create function private.announcements_allowed(p_user uuid,p_platform text) returns boolean
language sql stable security definer set search_path='' as $$
 select coalesce((select a.enabled from private.announcement_consent a where a.user_id=p_user),
  p_platform='android' and (select s.enabled from private.promo_settings s))
$$;
revoke all on function private.announcements_allowed(uuid,text) from public,anon,authenticated;

create or replace function private.announcement_preference(p_enabled boolean)
returns boolean language plpgsql security definer set search_path='' as $$
declare who uuid:=auth.uid();
begin
 if who is null then raise exception 'Sign in required';end if;
 if p_enabled is not null then
   insert into private.announcement_consent(user_id,enabled) values(who,p_enabled)
   on conflict(user_id) do update set enabled=excluded.enabled,granted_at=now()
    where private.announcement_consent.enabled is distinct from excluded.enabled;
 end if;
 if p_enabled is false then
   update private.push_outbox o set state='dead',lease_until=null,last_error='Announcements disabled'
    from public.space_notifications n where o.notification_id=n.id and n.recipient_id=who
    and n.kind='announcement' and o.state='pending';
 end if;
 return coalesce((select a.enabled from private.announcement_consent a where a.user_id=who),
  exists(select 1 from public.push_devices d where d.user_id=who and d.enabled
   and private.announcements_allowed(who,d.platform)));
end$$;

-- 2. Messages, dates and history ---------------------------------------------------
create table private.promo_messages(
 id text primary key,
 family text not null check(family in ('comeback','idea','holiday')),
 stage integer check(stage in (7,14,30,60)),
 audience text not null check(audience in ('all','paired','solo','together','apart')),
 target text not null, art text not null,
 title_en text not null check(char_length(title_en)<=80), body_en text not null, cta_en text not null,
 title_ar text not null check(char_length(title_ar)<=80), body_ar text not null, cta_ar text not null,
 active boolean not null default true,
 check((family='comeback')=(stage is not null))
);
insert into private.promo_messages(id,family,stage,audience,target,art,
 title_en,body_en,cta_en,title_ar,body_ar,cta_ar) values
 ('cb7_todo','comeback',7,'all','todo','tasks','One thing off your mind','Add a to-do now and let OneSpace remember it for you.','Add a to-do','شيء أقل يشغل بالك','أضف مهمة الآن ودع OneSpace يتذكرها عنك.','أضف مهمة'),
 ('cb7_week','comeback',7,'all','calendar','event','How is your week looking?','Put the next few days in one place. It takes a minute.','Open Calendar','كيف يبدو أسبوعك؟','اجمع مواعيد الأيام القادمة في مكان واحد. لن يستغرق ذلك سوى دقيقة.','افتح التقويم'),
 ('cb7_reminder','comeback',7,'all','reminders','reminders','Something you keep putting off?','Set a reminder and we will nudge you at the right time.','Set a reminder','أمر يتأجل منذ فترة؟','اضبط تذكيرًا وسننبهك في الوقت المناسب.','اضبط تذكيرًا'),
 ('cb14_trip','comeback',14,'all','trips','trips','Where to next?','Start a trip plan, even if it is only an idea for now.','Plan a trip','إلى أين الرحلة القادمة؟','ابدأ خطة رحلة، حتى لو كانت مجرد فكرة الآن.','خطّط لرحلة'),
 ('cb14_occasion','comeback',14,'all','occasions','occasions','Is a special day coming up?','Add a birthday or an anniversary and plan it without the rush.','Open Occasions','هل تقترب مناسبة مميزة؟','أضف عيد ميلاد أو ذكرى سنوية وخطط لها دون استعجال.','افتح المناسبات'),
 ('cb14_decision','comeback',14,'all','activities','activities','A decision still open?','Put the options side by side and choose calmly.','Compare options','قرار لم يُحسم بعد؟','ضع الخيارات جنبًا إلى جنب واختر بهدوء.','قارن الخيارات'),
 ('cb30_photo','comeback',30,'all','memories','memories','A photo worth keeping','Pick one good moment from this month and save its story.','Save a memory','صورة تستحق أن تبقى','اختر لحظة جميلة من هذا الشهر واحفظ حكايتها.','احفظ ذكرى'),
 ('cb30_place','comeback',30,'all','places','places','That place you liked','Save it on your map before you forget the name.','Open places','ذلك المكان الذي أعجبك','احفظه على خريطتك قبل أن تنسى اسمه.','افتح الأماكن'),
 ('cb30_counter','comeback',30,'all','counters','counters','How many days to go?','Make a counter for something you are looking forward to.','Start a counter','كم يومًا بقي؟','أنشئ عدّادًا لشيء تتطلع إليه.','أنشئ عدّادًا'),
 ('cb60_here','comeback',60,'all','today','morning','Your space is here when you need it','No rush. Open it whenever you have something to plan or keep.','Open OneSpace','مساحتك هنا متى احتجت إليها','لا داعي للعجلة. افتحها متى كان لديك ما تخطط له أو تحتفظ به.','افتح OneSpace'),
 ('cb60_fresh','comeback',60,'all','today','flower','A fresh start takes a minute','Open Today and add just one thing.','Open OneSpace','بداية جديدة في دقيقة','افتح صفحة اليوم وأضف شيئًا واحدًا فقط.','افتح OneSpace'),
 ('cb7_letter','comeback',7,'paired','letters','letters','A few kind words','Write your partner a letter. Two lines are enough.','Write a letter','كلمات لطيفة قليلة','اكتب رسالة لشريكك. سطران يكفيان.','اكتب رسالة'),
 ('cb14_try','comeback',14,'paired','experiences','experiences','Something new to try together','Browse the ideas and pick one for this week.','See ideas','شيء جديد تجربانه معًا','تصفّح الأفكار واختر واحدة لهذا الأسبوع.','شاهد الأفكار'),
 ('cb30_scrapbook','comeback',30,'paired','memories','scrapbook','A page for the two of you','Start a scrapbook with one photo and one line.','Open Memories','صفحة لكما','ابدأ ألبومًا بصورة واحدة وسطر واحد.','افتح الذكريات'),
 ('cb7_shopping','comeback',7,'together','todo','market','Who is doing the shopping?','Share one list that you can both see.','Make a list','من سيشتري الأغراض؟','أنشئ قائمة واحدة يراها كلاكما.','أنشئ قائمة'),
 ('cb7_love','comeback',7,'apart','love','gestures','Far apart, still close','Send your partner a little love today.','Send love','المسافة لا تمنع القرب','أرسل لمسة حب لشريكك اليوم.','أرسل لمسة حب'),
 ('cb14_meet','comeback',14,'apart','space','apart','When do you meet next?','Add the date to your space.','Add the date','متى لقاؤكما القادم؟','أضف الموعد إلى مساحتكما.','أضف الموعد'),
 ('idea_move','idea',null,'all','activities','booking','Planning a move?','Keep the homes you visit, their prices and photos in one place.','Start comparing','تخطط للانتقال؟','اجمع البيوت التي تزورها وأسعارها وصورها في مكان واحد.','ابدأ المقارنة'),
 ('idea_buy','idea',null,'all','activities','budget','Buying something big?','Compare the options side by side before you pay.','Compare options','شراء كبير في الطريق؟','قارن الخيارات جنبًا إلى جنب قبل أن تدفع.','قارن الخيارات'),
 ('idea_link','idea',null,'all','sort','inbox','Found a link you like?','Share it to OneSpace and sort it later.','See saved items','أعجبك رابط؟','شاركه إلى OneSpace ورتّبه لاحقًا.','شاهد ما حفظته'),
 ('idea_pack','idea',null,'all','todo','checklist','Packing soon?','Make the list once and tick it off as you go.','Make a list','تحزم حقائبك قريبًا؟','اكتب القائمة مرة واحدة وأشّر على ما انتهيت منه.','أنشئ قائمة'),
 ('idea_bills','idea',null,'all','reminders','reminders','Bills on the same day each month?','One repeating reminder covers them all year.','Set a reminder','فواتير في اليوم نفسه كل شهر؟','تذكير واحد متكرر يكفيك طوال العام.','اضبط تذكيرًا'),
 ('idea_cafe','idea',null,'all','places','itinerary','Heard about a good café?','Add it to your places to visit.','Add a place','سمعت عن مقهى جميل؟','أضفه إلى الأماكن التي تود زيارتها.','أضف مكانًا'),
 ('idea_gift','idea',null,'all','occasions','occasions','A gift idea just came to you?','Write it down before the day arrives.','Save the idea','خطرت لك فكرة هدية؟','دوّنها قبل أن يحين الموعد.','احفظ الفكرة'),
 ('idea_papers','idea',null,'all','trips','documents','All your trip papers together','Keep tickets and bookings with the trip.','Open Trips','أوراق رحلتك معًا','احتفظ بالتذاكر والحجوزات داخل الرحلة.','افتح الرحلات'),
 ('idea_feelings','idea',null,'all','feelings','feelings','One line about today','Write how you feel. It takes a minute.','Write it down','سطر واحد عن يومك','اكتب ما تشعر به في دقيقة.','اكتب الآن'),
 ('idea_film','idea',null,'paired','experiences','filmnight','Film night?','Pick something to watch together.','See ideas','ليلة فيلم؟','اختارا شيئًا تشاهدانه معًا.','شاهد الأفكار'),
 ('hol_year_end','holiday',null,'all','todo','checklist','Two weeks left this year','What would you like to finish before it ends? Make a short list.','Make a list','بقي أسبوعان على نهاية العام','ما الذي تود إنجازه قبل أن ينتهي؟ اكتب قائمة قصيرة.','أنشئ قائمة'),
 ('hol_new_year','holiday',null,'all','counters','photo:new_year','Happy New Year','What are you looking forward to this year? Start a counter for it.','Start a counter','سنة جديدة سعيدة','ما أكثر ما تتطلع إليه هذا العام؟ أنشئ له عدّادًا.','أنشئ عدّادًا'),
 ('hol_valentine_early','holiday',null,'paired','occasions','photo:valentine','Two weeks to Valentine’s Day','Save a few ideas while there is still time to book.','Save ideas','أسبوعان على عيد الحب','احفظ بعض الأفكار ما دام هناك وقت للحجز.','احفظ الأفكار'),
 ('hol_valentine','holiday',null,'paired','occasions','photo:valentine','Valentine’s Day is close','Plan something small, or write a letter for the day.','Open Occasions','عيد الحب يقترب','خطّط لشيء بسيط أو اكتب رسالة لهذا اليوم.','افتح المناسبات'),
 ('hol_thanks_early','holiday',null,'solo','occasions','flower','Someone to thank this month?','Write down a small idea for them.','Save the idea','هل هناك من تود أن تشكره هذا الشهر؟','دوّن فكرة صغيرة من أجله.','احفظ الفكرة'),
 ('hol_loved_ones','holiday',null,'solo','occasions','heart','A day for the people you love','Note a small surprise for a friend or family.','Save the idea','يوم لمن تحب','دوّن مفاجأة صغيرة لصديق أو لأحد أفراد العائلة.','احفظ الفكرة'),
 ('hol_spring_early','holiday',null,'all','trips','photo:spring','Spring break in two weeks','Compare places and prices before you book.','Plan a trip','إجازة الربيع بعد أسبوعين','قارن الأماكن والأسعار قبل الحجز.','خطّط لرحلة'),
 ('hol_spring','holiday',null,'all','trips','photo:spring','A few days off?','Gather the ideas and pick a plan.','Plan a trip','أيام إجازة قريبة؟','اجمع الأفكار واختر خطة.','خطّط لرحلة'),
 ('hol_summer','holiday',null,'all','trips','photo:summer','Summer is here','Where would you like to go? Start the plan today.','Plan a trip','بدأ الصيف','إلى أين تود أن تذهب؟ ابدأ الخطة اليوم.','خطّط لرحلة'),
 ('hol_routine','holiday',null,'all','reminders','reminders','Back to routine','Set the reminders that make the week easier.','Set reminders','عودة إلى الروتين','اضبط التذكيرات التي تسهّل أسبوعك.','اضبط التذكيرات'),
 ('hol_halloween_early','holiday',null,'all','calendar','photo:halloween','Halloween in two weeks','Staying in or going out? Put the plan in your calendar.','Open Calendar','الهالوين بعد أسبوعين','في البيت أم خارجه؟ ضع الخطة في تقويمك.','افتح التقويم'),
 ('hol_halloween','holiday',null,'all','todo','photo:halloween','Halloween is a week away','Costumes, sweets, guests: start a list.','Start a list','أسبوع على الهالوين','الأزياء والحلوى والضيوف: ابدأ قائمة.','ابدأ قائمة'),
 ('hol_thanksgiving_early','holiday',null,'all','occasions','photo:thanksgiving','Thanksgiving in two weeks','Who is coming, and who is travelling? Plan it early.','Start planning','عيد الشكر بعد أسبوعين','من سيحضر ومن سيسافر؟ خطّط مبكرًا.','ابدأ التخطيط'),
 ('hol_thanksgiving','holiday',null,'all','todo','photo:thanksgiving','Thanksgiving is next week','Share out the dishes and the shopping.','Start a list','عيد الشكر الأسبوع القادم','وزّع الأطباق والمشتريات.','ابدأ قائمة'),
 ('hol_gifts','holiday',null,'all','occasions','photo:christmas','Gifts to sort before Christmas?','Keep ideas, budget and orders together.','Open Occasions','هدايا قبل عيد الميلاد؟','اجمع الأفكار والميزانية والطلبات في مكان واحد.','افتح المناسبات'),
 ('hol_christmas','holiday',null,'all','memories','photo:christmas','Merry Christmas','Save one photo from today and its story.','Save a memory','عيد ميلاد مجيد','احفظ صورة من اليوم وحكايتها.','احفظ ذكرى');

-- countries null: everyone. Otherwise only people who follow one of these holiday countries.
-- not_countries: people who follow one of these are left out (seasons in the south).
create table private.promo_calendar(
 message_id text not null references private.promo_messages(id) on delete cascade,
 on_date date not null,
 countries text[],
 not_countries text[],
 primary key(message_id,on_date)
);
create index promo_calendar_date on private.promo_calendar(on_date);

do $$
declare y integer; us date; ca date;
 christmas text[]:=array['US','CA','GB','IE','AU','NZ','FR','DE','ES','IT','PT','NL','BE','LU','CH','AT','SE','DK',
  'NO','FI','IS','PL','CZ','SK','HU','SI','HR','RO','BG','GR','CY','MT','EE','LV','LT','LB','JO','SY','BR','MX',
  'AR','CL','CO','PE','ZA','NG','KE','GH','PH','SG','IN'];
 valentine text[]:=array['US','CA','GB','IE','AU','NZ','FR','DE','ES','IT','PT','NL','BE','LU','CH','AT','SE','DK',
  'NO','FI','PL','CZ','GR','CY','MT','LB','MX','AR','CL','ZA','PH','SG'];
 south text[]:=array['AU','NZ','ZA','AR','CL','UY','PY','BR','BO','PE','ZW','ZM','MZ','NA','BW','LS','SZ','MG','MU'];
begin
 for y in 2026..2035 loop
  -- Fourth Thursday of November (US); second Monday of October (Canada).
  us:=make_date(y,11,1)+((4-extract(dow from make_date(y,11,1))::int+7)%7)+21;
  ca:=make_date(y,10,1)+((1-extract(dow from make_date(y,10,1))::int+7)%7)+7;
  insert into private.promo_calendar(message_id,on_date,countries) values
   ('hol_year_end',make_date(y,12,18),null),
   ('hol_new_year',make_date(y,1,1),null),
   ('hol_valentine_early',make_date(y,1,31),valentine),
   ('hol_valentine',make_date(y,2,10),valentine),
   ('hol_thanks_early',make_date(y,1,31),valentine),
   ('hol_loved_ones',make_date(y,2,10),valentine),
   -- Spring break differs by school. Mid-March is the usual middle in the US and Canada.
   ('hol_spring_early',make_date(y,3,1),array['US','CA']),
   ('hol_spring',make_date(y,3,8),array['US','CA']),
   ('hol_halloween_early',make_date(y,10,17),array['US','CA','GB','IE','AU','NZ']),
   ('hol_halloween',make_date(y,10,24),array['US','CA','GB','IE','AU','NZ']),
   ('hol_thanksgiving_early',us-14,array['US']),
   ('hol_thanksgiving',us-7,array['US']),
   ('hol_thanksgiving_early',ca-14,array['CA']),
   ('hol_thanksgiving',ca-7,array['CA']),
   ('hol_gifts',make_date(y,12,10),christmas),
   ('hol_christmas',make_date(y,12,25),christmas),
   ('hol_summer',make_date(y,12,3),south);
  insert into private.promo_calendar(message_id,on_date,not_countries) values
   ('hol_summer',make_date(y,6,3),south),
   ('hol_routine',make_date(y,8,27),south);
 end loop;
end $$;

create table private.promo_sends(
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 message_id text not null references private.promo_messages(id),
 sent_at timestamptz not null default now()
);
create index promo_sends_user on private.promo_sends(user_id,sent_at desc);
create index promo_sends_message on private.promo_sends(message_id);

alter table private.promo_settings enable row level security;
alter table private.promo_messages enable row level security;
alter table private.promo_calendar enable row level security;
alter table private.promo_sends enable row level security;
revoke all on private.promo_settings,private.promo_messages,private.promo_calendar,
 private.promo_sends from public,anon,authenticated;

-- What the app needs to draw the row and the pop-up: art, target, cta, popup_until.
alter table public.space_notifications add column promo jsonb,
 add constraint promo_is_announcement check(promo is null or kind='announcement') not valid;

-- 3. Choosing and queueing ------------------------------------------------------------
create function private.promo_audience_ok(p_audience text,p_paired boolean,p_mode text) returns boolean
language sql immutable set search_path='' as $$
 select case p_audience when 'all' then true when 'paired' then p_paired when 'solo' then not p_paired
  when 'together' then p_paired and p_mode='living_together'
  when 'apart' then p_paired and p_mode in ('apart_same_tz','apart_different_tz') else false end
$$;
revoke all on function private.promo_audience_ok(text,boolean,text) from public,anon,authenticated;

create function private.promo_country_ok(p_user uuid,p_only text[],p_not text[]) returns boolean
language sql stable security definer set search_path='' as $$
 select (p_only is null or exists(select 1 from public.account_holiday_countries h
   where h.user_id=p_user and h.country_code=any(p_only)))
  and (p_not is null or not exists(select 1 from public.account_holiday_countries h
   where h.user_id=p_user and h.country_code=any(p_not)))
$$;
revoke all on function private.promo_country_ok(uuid,text[],text[]) from public,anon,authenticated;

-- An unknown time zone uses server time (owner decision).
create function private.promo_zone(p_user uuid) returns text
language sql stable security definer set search_path='' as $$
 select coalesce((select t.name from public.profiles p join private.time_zone_names t on t.name=p.time_zone
  where p.id=p_user),'UTC')
$$;
-- 10:00 to 20:00 and awake. Checked when choosing and again just before sending.
create function private.promo_hours_ok(p_user uuid,p_at timestamptz) returns boolean
language sql stable security definer set search_path='' as $$
 select extract(hour from p_at at time zone private.promo_zone(p_user)) between 10 and 19
  and private.reminder_quiet_until(p_user,p_at) is null
$$;
revoke all on function private.promo_zone(uuid),private.promo_hours_ok(uuid,timestamptz)
 from public,anon,authenticated;

-- p_now and p_only exist for tests: one account can be checked as if it were another day.
create function private.promo_tick(p_now timestamptz default now(),p_only uuid default null)
returns integer language plpgsql security definer set search_path='' as $$
declare
 r record; msg private.promo_messages; today date; idle interval; stage_due integer;
 paired boolean; mode text; notice uuid; popup timestamptz; sent integer:=0;
begin
 if not (select enabled from private.promo_settings) then return 0; end if;
 if not pg_try_advisory_xact_lock(356,1) then return 0; end if;

 for r in
  select p.id,case when p.locale='ar' then 'ar' else 'en' end as loc,z.zone,u.created_at,
   greatest((select max(d.last_seen_at) from public.push_devices d where d.user_id=p.id),
    (select max(i.seen_at) from private.app_installations i where i.user_id=p.id),
    -- Renewed while the app is used, also with notifications and usage sharing off.
    (select max(coalesce(a.refreshed_at at time zone 'UTC',a.created_at)) from auth.sessions a
     where a.user_id=p.id)) as opened_at
  from public.profiles p
  join auth.users u on u.id=p.id
  join public.user_private_spaces s on s.owner_id=p.id
  cross join lateral (select private.promo_zone(p.id) as zone) z
  where (p_only is null or p.id=p_only)
   and u.deleted_at is null and coalesce(u.banned_until,p_now)<=p_now
   and u.created_at<p_now-interval '7 days'
   and exists(select 1 from public.push_devices d where d.user_id=p.id and d.enabled
    and private.announcements_allowed(p.id,d.platform))
   and not exists(select 1 from private.promo_sends x where x.user_id=p.id
    and (x.sent_at at time zone z.zone)::date>(p_now at time zone z.zone)::date-7)
   and not private.account_deletion_pending(p.id)
   and private.promo_hours_ok(p.id,p_now)
 loop
  today:=(p_now at time zone r.zone)::date; idle:=p_now-r.opened_at; msg:=null;
  -- The 60-day message is the last one of any kind until the person opens the app again.
  continue when exists(select 1 from private.promo_sends x join private.promo_messages m on m.id=x.message_id
    where x.user_id=r.id and m.stage=60 and x.sent_at>r.opened_at);
  select true,sp.relationship_mode into paired,mode
   from public.space_members me
   join public.space_members other on other.space_id=me.space_id and other.user_id<>me.user_id
   join public.spaces sp on sp.id=me.space_id
   where me.user_id=r.id limit 1;
  paired:=coalesce(paired,false);

  select m.* into msg from private.promo_calendar c join private.promo_messages m on m.id=c.message_id
   where c.on_date=today and m.active and private.promo_audience_ok(m.audience,paired,mode)
    and private.promo_country_ok(r.id,c.countries,c.not_countries)
   order by m.id limit 1;

  if msg.id is null then
   -- A holiday in the coming week wins over an ordinary message.
   continue when exists(select 1 from private.promo_calendar c
     join private.promo_messages m on m.id=c.message_id
     where c.on_date between today+1 and today+6 and m.active
      and private.promo_audience_ok(m.audience,paired,mode)
      and private.promo_country_ok(r.id,c.countries,c.not_countries));
   continue when (select count(*) from private.promo_sends x join private.promo_messages m on m.id=x.message_id
     where x.user_id=r.id and m.family<>'holiday' and x.sent_at>p_now-interval '30 days')>=3;
   -- Not right after something from their partner. Their own reminders do not count.
   continue when exists(select 1 from public.space_notifications n where n.recipient_id=r.id
     and n.kind not in ('reminder','announcement') and n.created_at>p_now-interval '24 hours'
     and n.created_at<=p_now);

   if idle>=interval '7 days' then
    stage_due:=case when idle>=interval '60 days' then 60 when idle>=interval '30 days' then 30
     when idle>=interval '14 days' then 14 else 7 end;
    continue when exists(select 1 from private.promo_sends x join private.promo_messages m on m.id=x.message_id
      where x.user_id=r.id and x.sent_at>r.opened_at and m.stage>=stage_due);
    select m.* into msg from private.promo_messages m
     where m.family='comeback' and m.stage=stage_due and m.active
      and private.promo_audience_ok(m.audience,paired,mode)
     order by (select max(x.sent_at) from private.promo_sends x
      where x.user_id=r.id and x.message_id=m.id) nulls first,random() limit 1;
   else
    continue when exists(select 1 from private.promo_sends x join private.promo_messages m on m.id=x.message_id
      where x.user_id=r.id and m.family='idea'
      and (x.sent_at at time zone r.zone)::date>today-14);
    select m.* into msg from private.promo_messages m
     where m.family='idea' and m.active and private.promo_audience_ok(m.audience,paired,mode)
     order by (select max(x.sent_at) from private.promo_sends x
      where x.user_id=r.id and x.message_id=m.id) nulls first,random() limit 1;
   end if;
   continue when msg.id is null;
  end if;

  insert into private.promo_sends(user_id,message_id,sent_at) values(r.id,msg.id,p_now);
  popup:=case when msg.family='holiday' then (today+1)::timestamp at time zone r.zone
   else p_now+interval '14 days' end;
  insert into public.space_notifications(private_space_id,recipient_id,actor_id,kind,object_kind,
   object_id,headline,detail,push_title,push_body,push_due_at,created_at,promo)
  select r.id,r.id,r.id,'announcement','announcement',gen_random_uuid(),t.title,t.body,t.title,t.body,
   p_now,p_now,jsonb_build_object('art',msg.art,'target',msg.target,'cta',t.cta,'popup_until',popup)
  from (select case when r.loc='ar' then msg.title_ar else msg.title_en end as title,
   case when r.loc='ar' then msg.body_ar else msg.body_en end as body,
   case when r.loc='ar' then msg.cta_ar else msg.cta_en end as cta) t
  returning id into notice;
  insert into private.push_outbox(notification_id,device_record_id,event_at,next_attempt_at)
  select notice,q.id,p_now,p_now from (select distinct on(d.fcm_token) d.id
   from public.push_devices d where d.user_id=r.id and d.enabled
    and private.announcements_allowed(r.id,d.platform)
   order by d.fcm_token,d.last_seen_at desc) q;
  sent:=sent+1;
 end loop;
 return sent;
end $$;
revoke all on function private.promo_tick(timestamptz,uuid) from public,anon,authenticated;

-- The one-time question. It waits for the off switch and for the second day of an account.
create function private.announcement_choice(p_platform text) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare who uuid:=auth.uid(); answered boolean;
begin
 if who is null then raise exception 'Sign in required'; end if;
 if p_platform is null or p_platform not in ('android','ios') then
  raise exception 'Unknown platform' using errcode='22023'; end if;
 answered:=exists(select 1 from private.announcement_consent a where a.user_id=who);
 return jsonb_build_object('enabled',private.announcements_allowed(who,p_platform),
  'popup',private.announcements_allowed(who,p_platform) and (select s.enabled from private.promo_settings s),
  'ask',not answered and (select s.enabled from private.promo_settings s)
   and exists(select 1 from auth.users u where u.id=who and u.created_at<now()-interval '1 day'));
end $$;
create function public.get_announcement_choice(p_platform text) returns jsonb
language sql stable security invoker set search_path='' as $$
 select private.announcement_choice(p_platform)
$$;
revoke all on function private.announcement_choice(text),public.get_announcement_choice(text)
 from public,anon,authenticated;
grant execute on function private.announcement_choice(text),public.get_announcement_choice(text)
 to authenticated;

-- 4. Existing announcement functions follow the new switch -------------------------------
create or replace function private.announcement_audience(p_platform text,p_locale text,p_version text)
returns table(device uuid,recipient uuid)
language sql stable security invoker set search_path='' as $$
 select distinct on(d.fcm_token) d.id,d.user_id
 from public.push_devices d
 join public.user_private_spaces s on s.owner_id=d.user_id
 join public.profiles p on p.id=d.user_id
 join auth.users u on u.id=d.user_id
 where d.enabled and private.announcements_allowed(d.user_id,d.platform)
 and u.deleted_at is null and coalesce(u.banned_until,now())<=now()
 and not exists(select from public.account_deletion_requests x
   where x.user_id=d.user_id and x.cancelled_at is null)
 and (p_platform='all' or d.platform=p_platform)
 and (p_locale='all' or (case when p.locale='ar' then 'ar' else 'en' end)=p_locale)
 and (p_version='all' or exists(select from private.app_installations i
   where i.user_id=d.user_id and i.device_id=d.device_id and i.platform=d.platform
   and i.version=p_version and i.seen_at>=now()-interval '30 days'))
 order by d.fcm_token,d.last_seen_at desc,d.id
$$;

create or replace function private.mobile_overview() returns jsonb
language sql stable security invoker set search_path='' as $$
 with devices as (
  select distinct on (device_id) platform,version,build,seen_at
  from private.app_installations where seen_at>=now()-interval '30 days'
  order by device_id,seen_at desc
 ), versions as (
  select platform,version,build,count(*) as total,max(seen_at) as last_seen
  from devices group by 1,2,3 order by last_seen desc
 ), latest as (
  select distinct on(user_id,platform) platform,case
   when app_version ~ '^[0-9]{1,10}(\.[0-9]{1,10}){1,3}(-qa)?(\+[0-9]{1,10})?$'
    then app_version else null end as version, at
  from private.app_events where at>=now()-interval '30 days' and platform in ('android','ios')
  order by user_id,platform,at desc,id desc
 ), accounts as (
  select platform,version,count(*) as total,max(at) as last_seen
  from latest group by 1,2 order by last_seen desc
 ), history as (
  select r.id,r.title,r.platform,r.locale,r.version,r.created_at,r.accounts,r.devices,
   count(*) filter(where o.state='sent') as accepted,
   count(*) filter(where o.state in ('pending','leased')) as waiting,
   count(*) filter(where o.state='dead') as stopped
  from (select * from private.announcement_runs order by created_at desc limit 20) r
  left join public.space_notifications n on n.kind='announcement' and n.object_id=r.id
  left join private.push_outbox o on o.notification_id=n.id
  group by r.id,r.title,r.platform,r.locale,r.version,r.created_at,r.accounts,r.devices
  order by r.created_at desc
 )
 select jsonb_build_object(
  'installations',coalesce((select jsonb_agg(v) from versions v),'[]'::jsonb),
  'accounts',coalesce((select jsonb_agg(a) from accounts a),'[]'::jsonb),
  'history',coalesce((select jsonb_agg(h) from history h),'[]'::jsonb),
  'opted_in',(select count(*) from private.announcement_consent where enabled))
$$;

-- The worker ignores columns it does not know, so it can be deployed after this.
drop function public.claim_push_outbox(integer);
create function public.claim_push_outbox(p_limit integer default 25)
returns table(delivery_id uuid,registration_token text,notification_id uuid,title text,
 body text,tag text,summary boolean,platform text,rich boolean,locale text,
 action_set text,action_token text,cta text,art text)
language plpgsql security definer set search_path='' as $$
begin
 if auth.role() is distinct from 'service_role'
 then raise exception 'Backend service authorization required';end if;

 delete from private.push_action_tokens t where t.expires_at<now()-interval '1 day';

 update private.push_outbox o set state='dead',lease_until=null,
   last_error='Read in the app before delivery'
 from public.space_notifications n
 where n.id=o.notification_id and o.state='pending' and n.read_at is not null;

 -- The off switch also stops what is already queued. A delayed message is dropped, never
 -- sent late or at night. It stays readable in the app.
 update private.push_outbox o set state='dead',lease_until=null,
   last_error='Automatic message expired or switched off'
 from public.space_notifications n
 where n.id=o.notification_id and o.state in ('pending','leased') and n.promo is not null
   and (o.state='pending' or o.lease_until<now())
   and (n.created_at<now()-interval '12 hours'
     or not (select s.enabled from private.promo_settings s)
     or not private.promo_hours_ok(n.recipient_id,now()));

 with held as(
   select o.id,o.device_record_id,
     row_number() over(partition by o.device_record_id order by n.created_at desc,o.id) rn,
     count(*) over(partition by o.device_record_id) cnt
   from private.push_outbox o
   join public.space_notifications n on n.id=o.notification_id
   where o.state='pending' and o.quiet_deferred and o.next_attempt_at<=now())
 update private.push_outbox o set
   state=case when h.rn>1 then 'sent' else o.state end,
   sent_at=case when h.rn>1 then now() else o.sent_at end,
   last_error=case when h.rn>1 then 'Folded into the wake-up summary' else o.last_error end,
   fold_count=case when h.rn=1 then h.cnt-1 else o.fold_count end
 from held h where h.id=o.id and h.cnt>1;

 return query
 with candidates as(
   select o.id from private.push_outbox o
   join public.push_devices d on d.id=o.device_record_id
   join public.space_notifications n on n.id=o.notification_id
   where o.state in ('pending','leased')
     and (o.state='pending' or o.lease_until<now())
     and o.next_attempt_at<=now() and o.attempts<8
     and d.enabled and n.recipient_id=d.user_id
     and (d.signed_out_at is null or not private.account_deletion_pending(d.user_id))
     and (
       (n.private_space_id=n.recipient_id and n.space_id is null
        and n.actor_id=n.recipient_id and (
         (n.kind='reminder' and n.object_kind='reminder')
         or (n.kind='announcement' and n.object_kind='announcement' and n.read_at is null
          and private.announcements_allowed(n.recipient_id,d.platform)
          and not private.account_deletion_pending(n.recipient_id))
        ))
       or (n.private_space_id is null and exists(select 1 from public.space_members m
        where m.space_id=n.space_id and m.user_id=n.recipient_id))
     )
   order by o.next_attempt_at,o.created_at
   limit least(greatest(coalesce(p_limit,25),1),50)
   for update of o skip locked
 ),
 claimed as(
   update private.push_outbox o set state='leased',
      lease_until=now()+interval '3 minutes',attempts=o.attempts+1
   from candidates c where o.id=c.id
   returning o.id,o.device_record_id,o.notification_id,o.fold_count
 ),
 ready as(
   select c.id,c.fold_count,d.fcm_token,d.platform,d.rich,n.id as nid,n.kind,n.object_kind,
     n.object_id,n.recipient_id,n.push_title,n.push_body,n.promo,
     case when p.locale='ar' then 'ar' else 'en' end as loc,
     case when d.rich and c.fold_count=0
       then case when n.promo is not null then 'open'
         else private.push_action_set(n.kind,n.object_kind) end end as actions
   from claimed c
   join public.push_devices d on d.id=c.device_record_id
   join public.space_notifications n on n.id=c.notification_id
   left join public.profiles p on p.id=n.recipient_id
 )
 select r.id,r.fcm_token,r.nid,
   case when r.fold_count>0 then
     case when r.loc='ar' then 'أثناء نومك' else 'While you were asleep' end
     else coalesce(r.push_title,'OneSpace') end,
   case when r.fold_count>0 then
     (r.fold_count+1)::text||case when r.loc='ar'
       then ' تحديثات · آخرها: ' else ' updates · latest: ' end||coalesce(r.push_title,'')
     else coalesce(r.push_body,'') end,
   case when r.fold_count>0 then 'summary' else r.kind||':'||r.object_id::text end,
   r.fold_count>0,r.platform,r.rich,r.loc,r.actions,
   case when r.actions='reminder' then
     private.issue_push_action_token(r.nid,r.recipient_id,r.object_id) end,
   r.promo->>'cta',r.promo->>'art'
 from ready r;
end $$;
revoke all on function public.claim_push_outbox(integer) from public,anon,authenticated;
grant execute on function public.claim_push_outbox(integer) to service_role;

-- 5. Hourly, away from the full hour
select cron.schedule('onespace-promo-messages','13 * * * *','select private.promo_tick();');
