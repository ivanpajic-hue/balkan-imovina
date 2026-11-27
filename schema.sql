-- =====================================================================
-- Balkan Imovina 2.0.0 | Supabase PostgreSQL
-- Jedna skripta za NOVU instalaciju i za NADOGRADNJU sa 1.1.0.
-- Pokrenuti CEO fajl u Supabase SQL Editor-u (uloga postgres).
-- Ne briše poslovne podatke; bezbedno se pokreće više puta.
-- =====================================================================
begin;
create schema if not exists bg_private;
revoke all on schema bg_private from public;
grant usage on schema bg_private to authenticated;

-- ---------------------------------------------------------------------
-- 1. Osnovne tabele (oblik iz 1.1.0; na postojećoj bazi se preskaču)
-- ---------------------------------------------------------------------
create table if not exists public.bg_organizations (
 id uuid primary key default gen_random_uuid(), name text not null,
 warning_days integer not null default 30 check(warning_days between 0 and 365)
);
insert into public.bg_organizations(id,name) values ('00000000-0000-4000-8000-000000000001','Balkan grupa') on conflict(id) do nothing;

create table if not exists public.bg_profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 org_id uuid not null references public.bg_organizations(id),
 email text not null, display_name text not null default '',
 role text not null default 'viewer' check(role in ('admin','editor','viewer')),
 active boolean not null default false,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create or replace function bg_private.actor_org() returns uuid language sql stable security definer set search_path='' as $$
 select org_id from public.bg_profiles where id=auth.uid() and active;
$$;
create or replace function bg_private.actor_role() returns text language sql stable security definer set search_path='' as $$
 select role from public.bg_profiles where id=auth.uid() and active;
$$;

create table if not exists public.bg_options (
 id uuid primary key default gen_random_uuid(), org_id uuid not null references public.bg_organizations(id),
 kind text not null, code text not null check(code ~ '^[a-zA-Z0-9_-]{1,80}$'), label text not null,
 sort_order integer not null default 0, active boolean not null default true,
 flags jsonb not null default '{}'::jsonb check(jsonb_typeof(flags)='object'),
 version integer not null default 1, created_at timestamptz not null default now(), updated_at timestamptz not null default now(), created_by uuid, updated_by uuid,
 unique(org_id,kind,code)
);

create table if not exists public.bg_owners (
 id uuid primary key default gen_random_uuid(), org_id uuid not null references public.bg_organizations(id),
 code text not null, full_name text not null, kind text not null check(kind in ('legal','natural')),
 country text not null default 'RS', tax_number text, registration_number text,
 within_group boolean not null default true, active boolean not null default true,
 contact_name text, phone text, email text, address text, notes text,
 version integer not null default 1, created_at timestamptz not null default now(), updated_at timestamptz not null default now(), created_by uuid, updated_by uuid,
 unique(org_id,code), unique(id,org_id), check(length(trim(code))>0 and length(trim(full_name))>0)
);

create table if not exists public.bg_assets (
 id uuid primary key default gen_random_uuid(), org_id uuid not null references public.bg_organizations(id),
 code text not null, name text not null, country text not null default 'RS', city text not null,
 municipality text, address text, asset_type text not null, lead_owner_id uuid,
 portfolio_status text not null default 'portfolio', usage_status text,
 occupancy_permit text not null default 'unknown', priority text default 'medium', responsible text, complex_name text,
 cadastral_municipality text, parcel_number text, building_number text, unit_number text, ln_number text,
 land_area numeric(18,2) check(land_area>=0), net_area numeric(18,2) check(net_area>=0), gross_area numeric(18,2) check(gross_area>=0),
 registration_status text, construction_permit text, proceedings_status text, encumbrances text, encumbrance_details text,
 acquisition_basis text, acquired_on date, currency text check(currency in ('EUR','RSD')),
 purchase_value numeric(18,2) check(purchase_value between 0 and 1000000000000),
 market_value numeric(18,2) check(market_value between 0 and 1000000000000), valuation_date date,
 annual_tax numeric(18,2) check(annual_tax between 0 and 1000000000000),
 monthly_rent numeric(18,2) check(monthly_rent between 0 and 1000000000000),
 monthly_maintenance numeric(18,2) check(monthly_maintenance between 0 and 1000000000000),
 tenant text, lease_end date, documents_url text check(documents_url is null or documents_url ~ '^https://'), reviewed_on date, notes text,
 version integer not null default 1, created_at timestamptz not null default now(), updated_at timestamptz not null default now(), created_by uuid, updated_by uuid,
 unique(org_id,code), unique(id,org_id), foreign key(lead_owner_id,org_id) references public.bg_owners(id,org_id),
 check(length(trim(code))>0 and length(trim(name))>0 and length(trim(city))>0),
 check(currency is not null or (purchase_value is null and market_value is null and annual_tax is null and monthly_rent is null and monthly_maintenance is null))
);

create table if not exists public.bg_ownerships (
 id uuid primary key default gen_random_uuid(), org_id uuid not null references public.bg_organizations(id),
 asset_id uuid not null, owner_id uuid not null,
 numerator bigint not null check(numerator between 1 and 1000000000), denominator bigint not null check(denominator between 1 and 1000000000),
 acquired_on date, acquisition_document text, notes text,
 version integer not null default 1, created_at timestamptz not null default now(), updated_at timestamptz not null default now(), created_by uuid, updated_by uuid,
 foreign key(asset_id,org_id) references public.bg_assets(id,org_id), foreign key(owner_id,org_id) references public.bg_owners(id,org_id),
 unique(org_id,asset_id,owner_id), check(numerator<=denominator)
);

-- v2: koraci nisu ograničeni na 5 i mogu da pripadaju podcelini
create table if not exists public.bg_actions (
 id uuid primary key default gen_random_uuid(), org_id uuid not null references public.bg_organizations(id), asset_id uuid not null,
 position integer not null default 1, description text not null check(length(trim(description))>0),
 responsible text, due_date date, status text not null default 'not_started', notes text,
 version integer not null default 1, created_at timestamptz not null default now(), updated_at timestamptz not null default now(), created_by uuid, updated_by uuid,
 foreign key(asset_id,org_id) references public.bg_assets(id,org_id)
);

create table if not exists public.bg_cases (
 id uuid primary key default gen_random_uuid(), org_id uuid not null references public.bg_organizations(id), asset_id uuid not null,
 system text not null check(system in ('ceop','cadastre','other')), case_number text not null check(length(trim(case_number))>0),
 case_type text, status text not null default 'submitted', external_status text, authority text, filed_on date, checked_on date,
 deadline date, responsible text, source_url text check(source_url is null or source_url ~ '^https://'), outcome text, notes text,
 version integer not null default 1, created_at timestamptz not null default now(), updated_at timestamptz not null default now(), created_by uuid, updated_by uuid,
 foreign key(asset_id,org_id) references public.bg_assets(id,org_id), unique(org_id,asset_id,system,case_number)
);

create table if not exists public.bg_documents (
 id uuid primary key default gen_random_uuid(), org_id uuid not null references public.bg_organizations(id), asset_id uuid not null,
 code text not null, title text not null, document_type text not null, document_number text, issued_on date, expires_on date,
 status text not null default 'exists', authority text, document_form text,
 url text check(url is null or url ~ '^https://'), responsible text, storage_path text, file_name text, mime_type text,
 file_size bigint check(file_size between 0 and 20971520), notes text,
 version integer not null default 1, created_at timestamptz not null default now(), updated_at timestamptz not null default now(), created_by uuid, updated_by uuid,
 foreign key(asset_id,org_id) references public.bg_assets(id,org_id), unique(org_id,code),
 check(length(trim(code))>0 and length(trim(title))>0),
 check(storage_path is null or storage_path like org_id::text || '/' || asset_id::text || '/%')
);

create table if not exists public.bg_utilities (
 id uuid primary key default gen_random_uuid(), org_id uuid not null references public.bg_organizations(id), asset_id uuid not null,
 utility_type text not null, supplier text, contract_owner_id uuid, customer_code text, meter_number text, contract_number text,
 power_kw numeric(18,2) check(power_kw>=0), currency text check(currency in ('EUR','RSD')), monthly_cost numeric(18,2) check(monthly_cost between 0 and 1000000000000),
 valid_until date, supplier_contact text, url text check(url is null or url ~ '^https://'), notes text,
 version integer not null default 1, created_at timestamptz not null default now(), updated_at timestamptz not null default now(), created_by uuid, updated_by uuid,
 foreign key(asset_id,org_id) references public.bg_assets(id,org_id), foreign key(contract_owner_id,org_id) references public.bg_owners(id,org_id),
 check(monthly_cost is null or currency is not null)
);

create table if not exists public.bg_audit_log (
 id bigint generated always as identity primary key, org_id uuid not null references public.bg_organizations(id),
 entity text not null, entity_id uuid not null, operation text not null, actor_id uuid, actor_name text,
 old_data jsonb, new_data jsonb, created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- 2. Nadogradnja 2.0.0: nove kolone na postojećim tabelama
-- ---------------------------------------------------------------------
alter table public.bg_organizations add column if not exists settings jsonb not null default '{}'::jsonb;
alter table public.bg_profiles add column if not exists prefs jsonb not null default '{}'::jsonb;
alter table public.bg_owners add column if not exists color text;
alter table public.bg_owners add column if not exists short_name text;
alter table public.bg_assets add column if not exists lat numeric(9,6);
alter table public.bg_assets add column if not exists lng numeric(9,6);
alter table public.bg_assets add column if not exists maps_url text;
alter table public.bg_assets add column if not exists description text;
alter table public.bg_actions add column if not exists unit_id uuid;
alter table public.bg_actions add column if not exists done_on date;
alter table public.bg_actions add column if not exists priority text;
alter table public.bg_cases add column if not exists unit_id uuid;
alter table public.bg_documents add column if not exists unit_id uuid;
alter table public.bg_utilities add column if not exists unit_id uuid;

-- Uklanjanje ograničenja „najviše 5 koraka“ iz 1.1.0 (redosled ostaje u koloni position)
do $$ declare c record; begin
 for c in select conname from pg_constraint
  where conrelid='public.bg_actions'::regclass and contype in ('c','u') and pg_get_constraintdef(oid) ilike '%position%'
 loop execute format('alter table public.bg_actions drop constraint %I', c.conname); end loop;
end $$;
alter table public.bg_actions add constraint bg_actions_position_range check(position between 0 and 1000000);

-- ---------------------------------------------------------------------
-- 3. Nove tabele 2.0.0
-- ---------------------------------------------------------------------
-- Podceline lokacije: parcela > deo parcele / objekat > poseban deo
create table if not exists public.bg_units (
 id uuid primary key default gen_random_uuid(), org_id uuid not null references public.bg_organizations(id),
 asset_id uuid not null, parent_id uuid,
 kind text not null check(kind in ('parcel','land','building','unit','other')),
 name text, cadastral_municipality text, cadastral_municipality_id text, municipality text,
 parcel_number text, part_number text, building_number text, unit_number text, unit_subnumber text, evid_number text,
 ln_number text, address text,
 area numeric(18,2) check(area>=0), useful_area numeric(18,2) check(useful_area>=0), gross_area numeric(18,2) check(gross_area>=0),
 land_type text, land_use text, building_use text, legal_status text,
 floors_below integer, floors_ground integer, floors_above integer, floors_attic integer,
 storey text, rooms text, entrance text, area_method text,
 usage_status text, occupancy_permit text, registration_status text,
 tenant text, lease_end date, currency text check(currency in ('EUR','RSD')),
 monthly_rent numeric(18,2) check(monthly_rent between 0 and 1000000000000),
 extract_date date, extract_source text, nep_uuid text, last_import_at timestamptz,
 notes text, sort_order integer not null default 0,
 version integer not null default 1, created_at timestamptz not null default now(), updated_at timestamptz not null default now(), created_by uuid, updated_by uuid,
 unique(id,org_id),
 foreign key(asset_id,org_id) references public.bg_assets(id,org_id) on delete cascade,
 foreign key(parent_id,org_id) references public.bg_units(id,org_id) on delete cascade,
 check(parent_id is null or parent_id<>id),
 check(monthly_rent is null or currency is not null)
);

-- Imaoci prava iz katastra (B lista i imaoci na objektu/posebnom delu)
create table if not exists public.bg_unit_rights (
 id uuid primary key default gen_random_uuid(), org_id uuid not null references public.bg_organizations(id),
 asset_id uuid not null, unit_id uuid not null, owner_id uuid,
 holder_name text not null check(length(trim(holder_name))>0), holder_address text, holder_id_number text,
 right_type text, ownership_form text, share_text text,
 numerator bigint check(numerator between 1 and 1000000000), denominator bigint check(denominator between 1 and 1000000000),
 notes text,
 version integer not null default 1, created_at timestamptz not null default now(), updated_at timestamptz not null default now(), created_by uuid, updated_by uuid,
 foreign key(asset_id,org_id) references public.bg_assets(id,org_id) on delete cascade,
 foreign key(unit_id,org_id) references public.bg_units(id,org_id) on delete cascade,
 foreign key(owner_id,org_id) references public.bg_owners(id,org_id),
 check((numerator is null and denominator is null) or (numerator is not null and denominator is not null and numerator<=denominator))
);

-- Tereti, zabeležbe, predbeležbe i napomene (G lista)
create table if not exists public.bg_burdens (
 id uuid primary key default gen_random_uuid(), org_id uuid not null references public.bg_organizations(id),
 asset_id uuid not null, unit_id uuid,
 kind text not null default 'burden' check(kind in ('burden','annotation','preannotation','note')),
 burden_type text, entry_number text, entered_on date, case_number text, duration text, ends_on date,
 description text, holder text, amount numeric(18,2) check(amount between 0 and 1000000000000), currency text check(currency in ('EUR','RSD','CHF','USD')),
 status text not null default 'active' check(status in ('active','resolved')), resolved_on date,
 source text not null default 'manual' check(source in ('manual','import')), notes text,
 version integer not null default 1, created_at timestamptz not null default now(), updated_at timestamptz not null default now(), created_by uuid, updated_by uuid,
 foreign key(asset_id,org_id) references public.bg_assets(id,org_id) on delete cascade,
 foreign key(unit_id,org_id) references public.bg_units(id,org_id) on delete cascade,
 check(coalesce(nullif(trim(burden_type),''),nullif(trim(description),''),nullif(trim(case_number),'')) is not null)
);

-- Napomene / dnevnik po lokaciji ili podcelini
create table if not exists public.bg_notes (
 id uuid primary key default gen_random_uuid(), org_id uuid not null references public.bg_organizations(id),
 asset_id uuid not null, unit_id uuid, body text not null check(length(trim(body))>0), pinned boolean not null default false,
 author_name text,
 version integer not null default 1, created_at timestamptz not null default now(), updated_at timestamptz not null default now(), created_by uuid, updated_by uuid,
 foreign key(asset_id,org_id) references public.bg_assets(id,org_id) on delete cascade,
 foreign key(unit_id,org_id) references public.bg_units(id,org_id) on delete cascade
);

-- Dnevnik uvoza izvoda iz katastra
create table if not exists public.bg_imports (
 id uuid primary key default gen_random_uuid(), org_id uuid not null references public.bg_organizations(id),
 asset_id uuid not null, source text not null check(source in ('pdf','text','attachment')), file_name text,
 extract_date date, nep_uuid text, summary jsonb not null default '{}'::jsonb, raw_text text check(raw_text is null or length(raw_text)<=400000),
 version integer not null default 1, created_at timestamptz not null default now(), updated_at timestamptz not null default now(), created_by uuid, updated_by uuid,
 foreign key(asset_id,org_id) references public.bg_assets(id,org_id) on delete cascade
);

-- ---------------------------------------------------------------------
-- 4. Ograničenja i veze dodate u 2.0.0 (dodaju se samo ako ne postoje)
-- ---------------------------------------------------------------------
do $$ begin
 if not exists(select 1 from pg_constraint where conname='bg_owners_color_chk') then
  alter table public.bg_owners add constraint bg_owners_color_chk check(color is null or color ~ '^#[0-9a-fA-F]{6}$'); end if;
 if not exists(select 1 from pg_constraint where conname='bg_assets_geo_chk') then
  alter table public.bg_assets add constraint bg_assets_geo_chk check((lat is null and lng is null) or (lat between -90 and 90 and lng between -180 and 180)); end if;
 if not exists(select 1 from pg_constraint where conname='bg_assets_maps_url_chk') then
  alter table public.bg_assets add constraint bg_assets_maps_url_chk check(maps_url is null or maps_url ~ '^https://'); end if;
 if not exists(select 1 from pg_constraint where conname='bg_actions_unit_fk') then
  alter table public.bg_actions add constraint bg_actions_unit_fk foreign key(unit_id,org_id) references public.bg_units(id,org_id) on delete set null (unit_id); end if;
 if not exists(select 1 from pg_constraint where conname='bg_cases_unit_fk') then
  alter table public.bg_cases add constraint bg_cases_unit_fk foreign key(unit_id,org_id) references public.bg_units(id,org_id) on delete set null (unit_id); end if;
 if not exists(select 1 from pg_constraint where conname='bg_documents_unit_fk') then
  alter table public.bg_documents add constraint bg_documents_unit_fk foreign key(unit_id,org_id) references public.bg_units(id,org_id) on delete set null (unit_id); end if;
 if not exists(select 1 from pg_constraint where conname='bg_utilities_unit_fk') then
  alter table public.bg_utilities add constraint bg_utilities_unit_fk foreign key(unit_id,org_id) references public.bg_units(id,org_id) on delete set null (unit_id); end if;
end $$;

-- ---------------------------------------------------------------------
-- 5. Funkcije i trigeri
-- ---------------------------------------------------------------------
create or replace function bg_private.on_auth_user() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.bg_profiles(id,org_id,email,display_name) values(new.id,'00000000-0000-4000-8000-000000000001',coalesce(new.email,''),left(coalesce(new.raw_user_meta_data->>'full_name',split_part(coalesce(new.email,''),'@',1)),120))
 on conflict(id) do update set email=excluded.email,updated_at=now();
 return new;
end; $$;
drop trigger if exists bg_auth_user_created on auth.users;
create trigger bg_auth_user_created after insert or update of email on auth.users for each row execute function bg_private.on_auth_user();
insert into public.bg_profiles(id,org_id,email,display_name)
 select id,'00000000-0000-4000-8000-000000000001',coalesce(email,''),left(coalesce(raw_user_meta_data->>'full_name',split_part(coalesce(email,''),'@',1)),120) from auth.users
 on conflict(id) do nothing;

create or replace function bg_private.stamp() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='UPDATE' then
  if new.org_id is distinct from old.org_id or new.id is distinct from old.id then raise exception 'Organizacija i interni ID se ne menjaju.'; end if;
  new.version:=old.version+1; new.created_at:=old.created_at; new.created_by:=old.created_by;
 else new.version:=1; new.created_at:=clock_timestamp(); new.created_by:=auth.uid(); end if;
 new.updated_at:=clock_timestamp(); new.updated_by:=auth.uid();
 return new;
end; $$;

create or replace function bg_private.validate_options() returns trigger language plpgsql security definer set search_path='' as $$
declare mapping jsonb; f text; kind_name text; field_value text; oldj jsonb;
begin
 mapping:= ('{"assets":{"country":"country","asset_type":"asset_type","portfolio_status":"portfolio_status","usage_status":"usage_status","priority":"priority","registration_status":"registration_status","occupancy_permit":"permit_status","construction_permit":"permit_status","proceedings_status":"proceedings_status","encumbrances":"encumbrances","acquisition_basis":"acquisition_basis"},"owners":{"country":"country"},"actions":{"status":"action_status","priority":"priority"},"cases":{"case_type":"case_type","status":"case_status"},"documents":{"document_type":"document_type","status":"document_status","document_form":"document_form"},"utilities":{"utility_type":"utility_type"},"units":{"usage_status":"usage_status","occupancy_permit":"permit_status","registration_status":"registration_status"}}'::jsonb)->replace(tg_table_name,'bg_','');
 if tg_op='UPDATE' then oldj:=to_jsonb(old); else oldj:='{}'::jsonb; end if;
 for f,kind_name in select j.key,j.value from jsonb_each_text(coalesce(mapping,'{}'::jsonb)) as j loop
  field_value:=to_jsonb(new)->>f;
  if field_value is not null and not exists(select 1 from public.bg_options o where o.org_id=new.org_id and o.kind=kind_name and o.code=field_value and (o.active or oldj->>f=field_value)) then
   raise exception 'Nevažeća stavka liste: % (%).',f,field_value using errcode='23514';
  end if;
 end loop;
 return new;
end; $$;

create or replace function bg_private.protect_option_code() returns trigger language plpgsql set search_path='' as $$
begin
 if new.kind is distinct from old.kind or new.code is distinct from old.code then raise exception 'Šifra i kategorija liste su trajne. Menjajte naziv ili deaktivirajte stavku.'; end if;
 return new;
end; $$;
drop trigger if exists bg_option_code on public.bg_options;
create trigger bg_option_code before update on public.bg_options for each row execute function bg_private.protect_option_code();

-- Podcelina mora da pripada istoj lokaciji kao zapis koji je vezuje
create or replace function bg_private.check_unit_asset() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.unit_id is not null and not exists(select 1 from public.bg_units u where u.id=new.unit_id and u.org_id=new.org_id and u.asset_id=new.asset_id) then
  raise exception 'Podcelina ne pripada izabranoj lokaciji.' using errcode='23514';
 end if;
 return new;
end; $$;

-- Hijerarhija podcelina: ista lokacija, bez kruga, lokacija podceline se ne menja
create or replace function bg_private.check_unit_tree() returns trigger language plpgsql security definer set search_path='' as $$
declare cur uuid; depth integer:=0;
begin
 if tg_op='UPDATE' and new.asset_id is distinct from old.asset_id then raise exception 'Podcelina se ne premešta na drugu lokaciju.'; end if;
 if new.parent_id is not null then
  if not exists(select 1 from public.bg_units p where p.id=new.parent_id and p.org_id=new.org_id and p.asset_id=new.asset_id) then
   raise exception 'Nadređena podcelina mora biti na istoj lokaciji.' using errcode='23514';
  end if;
  cur:=new.parent_id;
  while cur is not null loop
   if cur=new.id then raise exception 'Hijerarhija podcelina ne sme biti kružna.' using errcode='23514'; end if;
   depth:=depth+1; if depth>12 then raise exception 'Hijerarhija je preduboka.' using errcode='23514'; end if;
   select parent_id into cur from public.bg_units where id=cur;
  end loop;
 end if;
 return new;
end; $$;

create or replace function bg_private.note_author() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if tg_op='INSERT' then
  select display_name into new.author_name from public.bg_profiles where id=auth.uid();
 else new.author_name:=old.author_name; end if;
 return new;
end; $$;

create or replace function bg_private.audit() returns trigger language plpgsql security definer set search_path='' as $$
declare d jsonb; actor text; tenant_id uuid;
begin
 if tg_op='DELETE' then d:=to_jsonb(old); else d:=to_jsonb(new); end if;
 select display_name into actor from public.bg_profiles where id=auth.uid();
 tenant_id:=case when tg_table_name='bg_organizations' then (d->>'id')::uuid else (d->>'org_id')::uuid end;
 insert into public.bg_audit_log(org_id,entity,entity_id,operation,actor_id,actor_name,old_data,new_data)
 values(tenant_id,tg_table_name,(d->>'id')::uuid,tg_op,auth.uid(),actor,
 case when tg_op='INSERT' then null else to_jsonb(old) end,case when tg_op='DELETE' then null else to_jsonb(new) end);
 if tg_op='DELETE' then return old; end if; return new;
end; $$;

-- ---------------------------------------------------------------------
-- 6. RLS: sve poslovne tabele su vezane za organizaciju.
--    Urednik unosi i menja; briše samo administrator.
--    Izuzetak: imaoce prava urednik sinhronizuje pri uvozu izvoda.
-- ---------------------------------------------------------------------
do $$ declare t text; begin
 foreach t in array array['bg_options','bg_owners','bg_assets','bg_ownerships','bg_actions','bg_cases','bg_documents','bg_utilities','bg_units','bg_unit_rights','bg_burdens','bg_notes','bg_imports'] loop
  execute format('alter table public.%I enable row level security',t);
  execute format('revoke all on public.%I from anon, authenticated',t);
  execute format('grant select,insert,update on public.%I to authenticated',t);
  if t<>'bg_options' then execute format('grant delete on public.%I to authenticated',t); end if;
  execute format('drop policy if exists bg_read on public.%I',t);
  execute format('create policy bg_read on public.%I for select to authenticated using (org_id=(select bg_private.actor_org()))',t);
  execute format('drop policy if exists bg_insert on public.%I',t);
  execute format('drop policy if exists bg_update on public.%I',t);
  execute format('drop policy if exists bg_delete on public.%I',t);
  if t='bg_options' then
   execute format('create policy bg_insert on public.%I for insert to authenticated with check (org_id=(select bg_private.actor_org()) and (select bg_private.actor_role())=''admin'')',t);
   execute format('create policy bg_update on public.%I for update to authenticated using (org_id=(select bg_private.actor_org()) and (select bg_private.actor_role())=''admin'') with check (org_id=(select bg_private.actor_org()) and (select bg_private.actor_role())=''admin'')',t);
  else
   execute format('create policy bg_insert on public.%I for insert to authenticated with check (org_id=(select bg_private.actor_org()) and (select bg_private.actor_role()) in (''admin'',''editor''))',t);
   execute format('create policy bg_update on public.%I for update to authenticated using (org_id=(select bg_private.actor_org()) and (select bg_private.actor_role()) in (''admin'',''editor'')) with check (org_id=(select bg_private.actor_org()) and (select bg_private.actor_role()) in (''admin'',''editor''))',t);
   if t='bg_unit_rights' then
    execute format('create policy bg_delete on public.%I for delete to authenticated using (org_id=(select bg_private.actor_org()) and (select bg_private.actor_role()) in (''admin'',''editor''))',t);
   else
    execute format('create policy bg_delete on public.%I for delete to authenticated using (org_id=(select bg_private.actor_org()) and (select bg_private.actor_role())=''admin'')',t);
   end if;
  end if;
  execute format('drop trigger if exists bg_stamp on public.%I',t);
  execute format('create trigger bg_stamp before insert or update on public.%I for each row execute function bg_private.stamp()',t);
  execute format('drop trigger if exists bg_dictionary on public.%I',t);
  if t not in ('bg_options','bg_unit_rights','bg_burdens','bg_notes','bg_imports','bg_ownerships') then
   execute format('create trigger bg_dictionary before insert or update on public.%I for each row execute function bg_private.validate_options()',t);
  end if;
  execute format('drop trigger if exists bg_audit on public.%I',t);
  if t<>'bg_imports' then
   execute format('create trigger bg_audit after insert or update or delete on public.%I for each row execute function bg_private.audit()',t);
  end if;
  execute format('drop trigger if exists bg_unit_asset on public.%I',t);
  if t in ('bg_actions','bg_cases','bg_documents','bg_utilities','bg_unit_rights','bg_burdens','bg_notes') then
   execute format('create trigger bg_unit_asset before insert or update on public.%I for each row execute function bg_private.check_unit_asset()',t);
  end if;
  execute format('create index if not exists %I on public.%I(org_id,id)',t||'_org',t);
 end loop;
end $$;
drop trigger if exists bg_unit_tree on public.bg_units;
create trigger bg_unit_tree before insert or update on public.bg_units for each row execute function bg_private.check_unit_tree();
drop trigger if exists bg_note_author on public.bg_notes;
create trigger bg_note_author before insert or update on public.bg_notes for each row execute function bg_private.note_author();

alter table public.bg_profiles enable row level security;
alter table public.bg_organizations enable row level security;
alter table public.bg_audit_log enable row level security;
revoke all on public.bg_profiles,public.bg_organizations,public.bg_audit_log from anon,authenticated;
grant select on public.bg_profiles,public.bg_organizations,public.bg_audit_log to authenticated;
grant update(name,warning_days,settings) on public.bg_organizations to authenticated;
drop policy if exists bg_profile_read on public.bg_profiles;
create policy bg_profile_read on public.bg_profiles for select to authenticated using(id=auth.uid() or (org_id=(select bg_private.actor_org()) and (select bg_private.actor_role())='admin'));
drop policy if exists bg_org_read on public.bg_organizations;
create policy bg_org_read on public.bg_organizations for select to authenticated using(id=(select bg_private.actor_org()));
drop policy if exists bg_org_update on public.bg_organizations;
create policy bg_org_update on public.bg_organizations for update to authenticated using(id=(select bg_private.actor_org()) and (select bg_private.actor_role())='admin') with check(id=(select bg_private.actor_org()) and (select bg_private.actor_role())='admin');
drop policy if exists bg_audit_read on public.bg_audit_log;
create policy bg_audit_read on public.bg_audit_log for select to authenticated using(org_id=(select bg_private.actor_org()) and (select bg_private.actor_role())='admin');
drop trigger if exists bg_audit on public.bg_profiles;
create trigger bg_audit after update on public.bg_profiles for each row
 when (old.role is distinct from new.role or old.active is distinct from new.active or old.display_name is distinct from new.display_name)
 execute function bg_private.audit();
drop trigger if exists bg_audit on public.bg_organizations;
create trigger bg_audit after update on public.bg_organizations for each row execute function bg_private.audit();

-- ---------------------------------------------------------------------
-- 7. RPC funkcije
-- ---------------------------------------------------------------------
create or replace function public.bg_manage_user(p_user_id uuid,p_role text,p_active boolean,p_display_name text) returns void language plpgsql security definer set search_path='' as $$
declare target public.bg_profiles; oid uuid;
begin
 oid:=bg_private.actor_org();
 if bg_private.actor_role() is distinct from 'admin' or oid is null then raise exception 'Samo administrator upravlja pristupom.' using errcode='42501'; end if;
 if p_role not in ('admin','editor','viewer') or p_active is null then raise exception 'Nevažeća uloga.'; end if;
 perform pg_advisory_xact_lock(hashtextextended(oid::text,0));
 select * into target from public.bg_profiles where id=p_user_id and org_id=oid for update;
 if not found then raise exception 'Korisnik nije u ovoj organizaciji.'; end if;
 if target.role='admin' and target.active and (p_role<>'admin' or not p_active) and (select count(*) from public.bg_profiles where org_id=oid and role='admin' and active)<=1 then
  raise exception 'Mora ostati najmanje jedan aktivan administrator.';
 end if;
 update public.bg_profiles set role=p_role,active=p_active,display_name=left(coalesce(p_display_name,''),120),updated_at=now() where id=p_user_id and org_id=oid;
end; $$;
revoke all on function public.bg_manage_user(uuid,text,boolean,text) from public,anon;
grant execute on function public.bg_manage_user(uuid,text,boolean,text) to authenticated;

-- Lična podešavanja korisnika (tema, gustina, početni ekran...)
create or replace function public.bg_save_prefs(p jsonb) returns void language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null then raise exception 'Niste prijavljeni.' using errcode='42501'; end if;
 if p is null or jsonb_typeof(p)<>'object' or length(p::text)>20000 then raise exception 'Nevažeća podešavanja.'; end if;
 update public.bg_profiles set prefs=p where id=auth.uid();
end; $$;
revoke all on function public.bg_save_prefs(jsonb) from public,anon;
grant execute on function public.bg_save_prefs(jsonb) to authenticated;

-- Spajanje duplih vlasnika (samo administrator): sve veze prelaze na p_into, p_from se briše
create or replace function public.bg_merge_owners(p_from uuid,p_into uuid) returns void language plpgsql security definer set search_path='' as $$
declare oid uuid;
begin
 oid:=bg_private.actor_org();
 if bg_private.actor_role() is distinct from 'admin' or oid is null then raise exception 'Samo administrator spaja vlasnike.' using errcode='42501'; end if;
 if p_from=p_into then raise exception 'Izaberite dva različita vlasnika.'; end if;
 if not exists(select 1 from public.bg_owners where id=p_from and org_id=oid) or not exists(select 1 from public.bg_owners where id=p_into and org_id=oid) then
  raise exception 'Vlasnik nije pronađen.'; end if;
 if exists(select 1 from public.bg_ownerships a join public.bg_ownerships b on a.asset_id=b.asset_id where a.owner_id=p_from and b.owner_id=p_into and a.org_id=oid) then
  raise exception 'Oba vlasnika imaju udeo na istoj lokaciji. Najpre uskladite udele na toj lokaciji.'; end if;
 update public.bg_assets set lead_owner_id=p_into where lead_owner_id=p_from and org_id=oid;
 update public.bg_ownerships set owner_id=p_into where owner_id=p_from and org_id=oid;
 update public.bg_unit_rights set owner_id=p_into where owner_id=p_from and org_id=oid;
 update public.bg_utilities set contract_owner_id=p_into where contract_owner_id=p_from and org_id=oid;
 delete from public.bg_owners where id=p_from and org_id=oid;
end; $$;
revoke all on function public.bg_merge_owners(uuid,uuid) from public,anon;
grant execute on function public.bg_merge_owners(uuid,uuid) to authenticated;

create or replace function public.bg_schema_version() returns text language sql stable set search_path='' as $$ select '2.0.0'::text $$;
revoke all on function public.bg_schema_version() from public,anon;
grant execute on function public.bg_schema_version() to authenticated;

-- ---------------------------------------------------------------------
-- 8. Indeksi
-- ---------------------------------------------------------------------
create index if not exists bg_assets_city on public.bg_assets(org_id,city);
create index if not exists bg_assets_status on public.bg_assets(org_id,portfolio_status,occupancy_permit);
create index if not exists bg_cases_asset on public.bg_cases(org_id,asset_id);
create index if not exists bg_cases_deadline on public.bg_cases(org_id,deadline);
create index if not exists bg_actions_asset on public.bg_actions(org_id,asset_id,due_date);
create index if not exists bg_ownerships_owner on public.bg_ownerships(org_id,owner_id,asset_id);
create index if not exists bg_documents_asset on public.bg_documents(org_id,asset_id);
create index if not exists bg_utilities_asset on public.bg_utilities(org_id,asset_id);
create index if not exists bg_audit_date on public.bg_audit_log(org_id,created_at desc);
create index if not exists bg_units_asset on public.bg_units(org_id,asset_id,parent_id);
create index if not exists bg_units_parcel on public.bg_units(org_id,cadastral_municipality,parcel_number);
create index if not exists bg_rights_unit on public.bg_unit_rights(org_id,unit_id);
create index if not exists bg_rights_owner on public.bg_unit_rights(org_id,owner_id);
create index if not exists bg_burdens_asset on public.bg_burdens(org_id,asset_id,unit_id);
create index if not exists bg_notes_asset on public.bg_notes(org_id,asset_id,created_at desc);
create index if not exists bg_imports_asset on public.bg_imports(org_id,asset_id,created_at desc);

-- ---------------------------------------------------------------------
-- 9. Šifarnici (trajne šifre; ponovno pokretanje ne menja izmene administratora)
-- ---------------------------------------------------------------------
insert into public.bg_options(org_id,kind,code,label,sort_order,flags)
select '00000000-0000-4000-8000-000000000001',v.kind,v.code,v.label,v.ord,v.flags::jsonb from (values
('country','RS','Srbija',0,'{}'),('country','SI','Slovenija',1,'{}'),('country','BA','Bosna i Hercegovina',2,'{}'),('country','ME','Crna Gora',3,'{}'),('country','HR','Hrvatska',4,'{}'),('country','MK','Severna Makedonija',5,'{}'),('country','other','Drugo',6,'{}'),
('asset_type','complex','Kompleks / više objekata',0,'{}'),('asset_type','apartment','Stan',1,'{}'),('asset_type','house','Kuća',2,'{}'),('asset_type','office','Poslovni prostor',3,'{}'),('asset_type','building','Poslovna zgrada',4,'{}'),('asset_type','warehouse','Hala / magacin',5,'{}'),('asset_type','workshop','Servis / radionica',6,'{}'),('asset_type','garage','Garaža / parking mesto',7,'{}'),('asset_type','parking','Parking / plato',8,'{}'),('asset_type','building_land','Građevinsko zemljište',9,'{}'),('asset_type','farm_land','Poljoprivredno zemljište',10,'{}'),('asset_type','other_land','Ostalo zemljište',11,'{}'),('asset_type','infrastructure','Infrastrukturni objekat',12,'{}'),('asset_type','other','Drugo',13,'{}'),
('portfolio_status','portfolio','U portfelju',0,'{"portfolio":true}'),('portfolio_status','for_sale','U prodaji',1,'{"portfolio":true}'),('portfolio_status','acquiring','U postupku sticanja',2,'{}'),('portfolio_status','sold','Prodata',3,'{}'),('portfolio_status','archived','Arhivirana',4,'{}'),
('usage_status','own','Sopstveno korišćenje',0,'{}'),('usage_status','rented','Izdato',1,'{}'),('usage_status','partial','Delimično izdato',2,'{}'),('usage_status','vacant','Slobodno',3,'{}'),('usage_status','building','U izgradnji',4,'{}'),('usage_status','renovation','U rekonstrukciji',5,'{}'),('usage_status','out','Van upotrebe',6,'{}'),('usage_status','other','Drugo',7,'{}'),
('permit_status','yes','Ima',0,'{}'),('permit_status','no','Nema',1,'{}'),('permit_status','pending','U postupku',2,'{}'),('permit_status','unknown','Nepoznato',3,'{}'),('permit_status','na','Nije primenljivo',4,'{}'),
('priority','urgent','Hitno',0,'{}'),('priority','high','Visok',1,'{}'),('priority','medium','Srednji',2,'{}'),('priority','low','Nizak',3,'{}'),
('registration_status','registered','Upisano',0,'{}'),('registration_status','partial','Delimično upisano',1,'{}'),('registration_status','not_registered','Nije upisano',2,'{}'),('registration_status','pending','Upis u toku',3,'{}'),('registration_status','unknown','Nepoznato',4,'{}'),
('proceedings_status','not_started','Nije pokrenut',0,'{}'),('proceedings_status','pending','U toku',1,'{"in_progress":true}'),('proceedings_status','supplement','Dopuna dokumentacije',2,'{"in_progress":true}'),('proceedings_status','waiting','Čeka odluku organa',3,'{"in_progress":true}'),('proceedings_status','done','Završen',4,'{}'),('proceedings_status','na','Nije primenljivo',5,'{}'),('proceedings_status','check','Proveriti',6,'{}'),
('encumbrances','yes','Da',0,'{}'),('encumbrances','no','Ne',1,'{}'),('encumbrances','unknown','Nepoznato',2,'{}'),
('acquisition_basis','purchase','Kupoprodaja',0,'{}'),('acquisition_basis','construction','Gradnja',1,'{}'),('acquisition_basis','gift','Poklon',2,'{}'),('acquisition_basis','inheritance','Nasleđivanje',3,'{}'),('acquisition_basis','capital','Unos u kapital',4,'{}'),('acquisition_basis','exchange','Deoba / razmena',5,'{}'),('acquisition_basis','other','Drugo',6,'{}'),
('action_status','not_started','Nije započeto',0,'{}'),('action_status','in_progress','U toku',1,'{}'),('action_status','documents','Čeka dokumentaciju',2,'{}'),('action_status','third_party','Čeka organ / treće lice',3,'{}'),('action_status','done','Završeno',4,'{"closed":true}'),('action_status','cancelled','Otkazano',5,'{"closed":true}'),
('case_status','submitted','Podnet',0,'{}'),('case_status','processing','U obradi',1,'{}'),('case_status','supplement','Potrebna dopuna',2,'{}'),('case_status','waiting','Čeka odluku',3,'{}'),('case_status','appeal','Žalba / prigovor',4,'{}'),('case_status','approved','Usvojen',5,'{"closed":true}'),('case_status','rejected','Odbijen / odbačen',6,'{"closed":true}'),('case_status','done','Završen / pravnosnažan',7,'{"closed":true}'),('case_status','withdrawn','Povučen',8,'{"closed":true}'),
('case_type','location','Lokacijski uslovi',0,'{}'),('case_type','construction','Građevinska dozvola',1,'{}'),('case_type','works','Odobrenje radova',2,'{}'),('case_type','occupancy','Upotrebna dozvola',3,'{}'),('case_type','legalisation','Ozakonjenje / evidentiranje',4,'{}'),('case_type','ownership','Upis prava svojine',5,'{}'),('case_type','building_registration','Upis objekta / posebnog dela',6,'{}'),('case_type','burden','Upis / brisanje tereta',7,'{}'),('case_type','conversion','Konverzija',8,'{}'),('case_type','correction','Ispravka podataka',9,'{}'),('case_type','other','Drugo',10,'{}'),
('document_type','cadastral','LN / izvod',0,'{}'),('document_type','acquisition','Isprava o sticanju',1,'{}'),('document_type','construction','Građevinska dozvola',2,'{}'),('document_type','occupancy','Upotrebna dozvola',3,'{}'),('document_type','legalisation','Rešenje o ozakonjenju',4,'{}'),('document_type','project','Projekat / elaborat',5,'{}'),('document_type','burden','Dokumentacija tereta',6,'{}'),('document_type','lease','Ugovor o zakupu',7,'{}'),('document_type','tax','Poresko rešenje',8,'{}'),('document_type','insurance','Polisa osiguranja',9,'{}'),('document_type','utility','Komunalni ugovor',10,'{}'),('document_type','other','Drugo',11,'{}'),
('document_status','exists','Postoji',0,'{}'),('document_status','missing','Nedostaje',1,'{}'),('document_status','pending','U pribavljanju',2,'{}'),('document_status','check','Proveriti',3,'{}'),('document_status','na','Nije primenljivo',4,'{}'),
('document_form','original','Original',0,'{}'),('document_form','certified','Overena kopija',1,'{}'),('document_form','copy','Kopija',2,'{}'),('document_form','digital','Sken / elektronski dokument',3,'{}'),
('utility_type','electricity','Električna energija',0,'{}'),('utility_type','water','Voda',1,'{}'),('utility_type','sewer','Kanalizacija',2,'{}'),('utility_type','heating','Grejanje',3,'{}'),('utility_type','gas','Gas',4,'{}'),('utility_type','waste','Odvoz otpada',5,'{}'),('utility_type','internet','Internet / telefon',6,'{}'),('utility_type','other','Drugo',7,'{}'),
('step_template','ozakonjenje','Ozakonjenje objekta',0,'{"steps":["Pribaviti izvod iz lista nepokretnosti i kopiju plana","Angažovati geodetu za elaborat i snimak objekta","Podneti zahtev za ozakonjenje","Dopuniti dokumentaciju po zahtevu organa","Pribaviti rešenje o ozakonjenju i upis u katastar"]}'),
('step_template','upis_svojine','Upis prava svojine',1,'{"steps":["Prikupiti ispravu o sticanju i dokaz o plaćenom porezu","Podneti zahtev za upis preko e-šaltera / javnog beležnika","Pratiti predmet u katastru","Proveriti upis u novom izvodu"]}'),
('step_template','upotrebna','Upotrebna dozvola',2,'{"steps":["Tehnički pregled objekta","Elaborat geodetskih radova za objekat i posebne delove","Podneti zahtev kroz CEOP","Pribaviti rešenje o upotrebnoj dozvoli","Proveriti upis objekta u katastru"]}'),
('step_template','brisanje_tereta','Brisanje tereta / hipoteke',3,'{"steps":["Pribaviti brisovnu dozvolu poverioca","Podneti zahtev za brisanje tereta","Proveriti brisanje u novom izvodu"]}')
) as v(kind,code,label,ord,flags)
on conflict(org_id,kind,code) do nothing;

-- ---------------------------------------------------------------------
-- 10. Prenos postojećih podataka iz 1.1.0
-- ---------------------------------------------------------------------
-- Google Maps linkovi koji su u 1.1.0 upisivani u „kompleks“ prelaze u novo polje maps_url
update public.bg_assets set maps_url=complex_name, complex_name=null
 where maps_url is null and complex_name ~ '^https://\S+$';
-- Boja pina za vlasnike koji je nemaju (admin je kasnije menja)
with ranked as (
 select id, row_number() over(partition by org_id order by code) as rn from public.bg_owners where color is null
)
update public.bg_owners o set color=(array['#1F6F8B','#C2410C','#4D7C0F','#7C3AED','#B91C1C','#0F766E','#A16207','#BE185D','#1D4ED8','#57534E'])[((r.rn-1)%10)+1]
from ranked r where o.id=r.id;

-- ---------------------------------------------------------------------
-- 11. Privatni Storage za priloge
-- ---------------------------------------------------------------------
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
 values('bg-estate-documents','bg-estate-documents',false,20971520,array['application/pdf','image/jpeg','image/png','image/webp','application/vnd.openxmlformats-officedocument.wordprocessingml.document','application/vnd.openxmlformats-officedocument.spreadsheetml.sheet','text/plain'])
 on conflict(id) do update set public=false,file_size_limit=20971520,allowed_mime_types=excluded.allowed_mime_types;
drop policy if exists bg_storage_read on storage.objects;
create policy bg_storage_read on storage.objects for select to authenticated using(
 bucket_id='bg-estate-documents' and (storage.foldername(storage.objects.name))[1]=(select bg_private.actor_org())::text
 and exists(select 1 from public.bg_assets a where a.org_id=(select bg_private.actor_org()) and a.id::text=(storage.foldername(storage.objects.name))[2])
);
drop policy if exists bg_storage_insert on storage.objects;
create policy bg_storage_insert on storage.objects for insert to authenticated with check(
 bucket_id='bg-estate-documents' and (select bg_private.actor_role()) in ('admin','editor')
 and (storage.foldername(storage.objects.name))[1]=(select bg_private.actor_org())::text
 and exists(select 1 from public.bg_assets a where a.org_id=(select bg_private.actor_org()) and a.id::text=(storage.foldername(storage.objects.name))[2])
);
drop policy if exists bg_storage_delete on storage.objects;
create policy bg_storage_delete on storage.objects for delete to authenticated using(
 bucket_id='bg-estate-documents' and (select bg_private.actor_role()) in ('admin','editor') and (storage.foldername(storage.objects.name))[1]=(select bg_private.actor_org())::text
);

revoke all on all functions in schema bg_private from public,anon;
grant execute on function bg_private.actor_org(),bg_private.actor_role() to authenticated;
commit;

-- =====================================================================
-- SAMO ZA NOVU INSTALACIJU: posle kreiranja prvog Auth korisnika pokrenuti
-- posebno, sa stvarnom adresom:
-- update public.bg_profiles set active=true,role='admin' where lower(email)=lower('ADMIN_EMAIL');
-- select email,role,active from public.bg_profiles;
-- =====================================================================
