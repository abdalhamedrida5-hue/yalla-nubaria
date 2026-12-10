-- ============================================================
-- v6: الاشتراك الشهري للمحلات والكباتن (١٠٠ جنيه في الشهر، أول شهر مجاني)
-- التحصيل يدوي دلوقتي. مفيش بوابة دفع.
-- ============================================================

-- ---------- 1) عمود تاريخ انتهاء الاشتراك ----------
alter table public.profiles
  add column if not exists subscription_until timestamptz;

-- الموجودين حالياً: أول شهر من يوم التسجيل
update public.profiles
   set subscription_until = coalesce(created_at, now()) + interval '1 month'
 where role in ('shop', 'captain')
   and subscription_until is null;

-- ---------- 2) أول شهر مجاني من يوم التسجيل ----------
create or replace function public.set_subscription_on_profile()
returns trigger language plpgsql as $$
begin
  if new.role in ('shop', 'captain') and new.subscription_until is null then
    new.subscription_until := coalesce(new.created_at, now()) + interval '1 month';
  end if;
  return new;
end;
$$;

drop trigger if exists trg_profile_subscription on public.profiles;
create trigger trg_profile_subscription before insert on public.profiles
  for each row execute function public.set_subscription_on_profile();

drop trigger if exists trg_profile_subscription_role on public.profiles;
create trigger trg_profile_subscription_role before update of role on public.profiles
  for each row execute function public.set_subscription_on_profile();

-- صاحب الحساب ميقدرش يمدد اشتراكه بنفسه (الأدمن بس)
create or replace function public.guard_profile_subscription()
returns trigger language plpgsql as $$
begin
  if new.subscription_until is distinct from old.subscription_until and not public.is_admin() then
    raise exception 'subscription is admin only';
  end if;
  return new;
end;
$$;

drop trigger if exists trg_guard_profile_sub on public.profiles;
create trigger trg_guard_profile_sub before update on public.profiles
  for each row execute function public.guard_profile_subscription();

-- ---------- 3) هل الحساب اشتراكه ساري؟ ----------
create or replace function public.sub_active(p_user uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((
    select case
             when p.role in ('shop', 'captain') then (p.subscription_until is not null and p.subscription_until > now())
             else true
           end
      from public.profiles p
     where p.id = p_user), false);
$$;

grant execute on function public.sub_active(uuid) to authenticated, anon;

-- ---------- 4) سجل التحصيل (مكان الدفع الأونلاين بعدين) ----------
create table if not exists public.subscription_payments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  months int not null default 1,
  amount numeric(10,2) not null default 0,
  method text not null default 'manual',   -- manual دلوقتي، ولما نضيف بوابة: card / wallet / ...
  reference text not null default '',      -- رقم العملية من بوابة الدفع بعدين
  note text not null default '',
  created_by uuid,
  created_at timestamptz not null default now()
);

alter table public.subscription_payments enable row level security;

drop policy if exists subpay_select on public.subscription_payments;
create policy subpay_select on public.subscription_payments for select
  using (user_id = auth.uid() or public.is_admin());

-- ---------- 5) تجديد/تفعيل يدوي من الإدارة ----------
create or replace function public.admin_extend_subscription(p_user uuid, p_months int default 1, p_note text default '')
returns timestamptz language plpgsql security definer set search_path = public as $$
declare
  v_until timestamptz;
  v_base timestamptz;
  v_price numeric := 100;
begin
  if not public.is_admin() then
    raise exception 'not_admin';
  end if;
  if p_months is null or p_months < 1 or p_months > 24 then
    raise exception 'bad_months';
  end if;

  select subscription_until into v_until from public.profiles where id = p_user;
  if v_until is null or v_until < now() then
    v_base := now();
  else
    v_base := v_until;
  end if;

  update public.profiles
     set subscription_until = v_base + (p_months || ' months')::interval
   where id = p_user
   returning subscription_until into v_until;

  insert into public.subscription_payments (user_id, months, amount, method, note, created_by)
  values (p_user, p_months, p_months * v_price, 'manual', coalesce(p_note, ''), auth.uid());

  return v_until;
end;
$$;

grant execute on function public.admin_extend_subscription(uuid, int, text) to authenticated;

-- ---------- 6) منع استقبال أوردرات من محل اشتراكه خلص ----------
create or replace function public.guard_order_shop_subscription()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_owner uuid;
begin
  select owner_id into v_owner from public.shops where id = new.shop_id;
  if not public.sub_active(v_owner) then
    raise exception 'shop_subscription_expired';
  end if;
  return new;
end;
$$;

drop trigger if exists trg_order_shop_sub on public.orders;
create trigger trg_order_shop_sub before insert on public.orders
  for each row execute function public.guard_order_shop_subscription();

-- ---------- 7) منع الكابتن اللي اشتراكه خلص من استلام أوردر ----------
create or replace function public.guard_captain_subscription()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.captain_id is not null
     and (old.captain_id is null or old.captain_id is distinct from new.captain_id)
     and not public.sub_active(new.captain_id) then
    raise exception 'captain_subscription_expired';
  end if;
  return new;
end;
$$;

drop trigger if exists trg_captain_sub on public.orders;
create trigger trg_captain_sub before update on public.orders
  for each row execute function public.guard_captain_subscription();

-- ---------- 8) المحل اللي اشتراكه خلص مايظهرش للزباين ----------
drop policy if exists shops_select on public.shops;
create policy shops_select on public.shops for select
  using (
    public.is_admin()
    or owner_id = auth.uid()
    or (public.owner_approved(owner_id) and public.sub_active(owner_id))
  );

-- منتجات المحل المخفي تختفي معاه
drop policy if exists products_select on public.products;
create policy products_select on public.products for select
  using (
    public.is_admin()
    or exists (select 1 from public.shops s
               where s.id = shop_id
                 and (s.owner_id = auth.uid()
                      or (public.owner_approved(s.owner_id) and public.sub_active(s.owner_id))))
  );
