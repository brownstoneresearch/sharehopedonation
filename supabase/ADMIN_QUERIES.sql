-- Current donation performance
select currency,status,count(*) donations,sum(amount) total from public.donations group by currency,status order by currency,status;

-- Top causes
select title,raised_amount,goal_amount,round(raised_amount/nullif(goal_amount,0)*100,2) percent_funded from public.causes order by raised_amount desc;

-- Recent completed gifts
select reference,cause_name,amount,currency,payment_method,paid_at from public.donations where status='completed' order by paid_at desc limit 100;
