-- =============================================================
-- NoteServicr Database Schema
-- =============================================================

-- Enable pgcrypto for encryption helpers
create extension if not exists pgcrypto;

-- =============================================================
-- Custom types
-- =============================================================

create type payment_frequency as enum ('monthly', 'biweekly');
create type note_type as enum ('fixed_rate', 'interest_only', 'interest_only_balloon');
create type late_fee_type as enum ('flat', 'percentage');
create type note_status as enum ('active', 'paid_off', 'defaulted');
create type payment_status as enum ('on_time', 'late', 'partial', 'extra');
create type reminder_type as enum ('upcoming', 'due', 'late_3', 'late_15');
create type reminder_status as enum ('pending', 'sent', 'failed');

-- =============================================================
-- Profiles (extends auth.users)
-- =============================================================

create table profiles (
  id uuid references auth.users on delete cascade primary key,
  display_name text,
  phone text,
  address text,
  city text,
  state text,
  zip text,
  tin_encrypted text, -- SSN or EIN, encrypted at app level before storage
  created_at timestamptz default now() not null,
  updated_at timestamptz default now() not null
);

alter table profiles enable row level security;

create policy "Users can view own profile"
  on profiles for select using (auth.uid() = id);

create policy "Users can update own profile"
  on profiles for update using (auth.uid() = id);

create policy "Users can insert own profile"
  on profiles for insert with check (auth.uid() = id);

-- Auto-create profile on signup
create or replace function handle_new_user()
returns trigger
language plpgsql
security definer set search_path = ''
as $$
begin
  insert into public.profiles (id) values (new.id);
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function handle_new_user();

-- =============================================================
-- Notes
-- =============================================================

create table notes (
  id uuid default gen_random_uuid() primary key,
  user_id uuid references auth.users on delete cascade not null,
  borrower_name text not null,
  borrower_address text,
  borrower_city text,
  borrower_state text,
  borrower_zip text,
  borrower_tin_encrypted text, -- encrypted at app level
  property_address text,
  property_city text,
  property_state text,
  property_zip text,
  principal_amount numeric(12,2) not null,
  interest_rate numeric(5,4) not null, -- e.g. 0.0650 for 6.5%
  term_months integer not null,
  payment_amount numeric(10,2) not null,
  payment_frequency payment_frequency default 'monthly' not null,
  first_payment_date date not null,
  origination_date date not null,
  note_type note_type default 'fixed_rate' not null,
  late_fee_amount numeric(10,2),
  late_fee_type late_fee_type,
  grace_period_days integer default 15,
  status note_status default 'active' not null,
  created_at timestamptz default now() not null,
  updated_at timestamptz default now() not null
);

alter table notes enable row level security;

create policy "Users can view own notes"
  on notes for select using (auth.uid() = user_id);

create policy "Users can insert own notes"
  on notes for insert with check (auth.uid() = user_id);

create policy "Users can update own notes"
  on notes for update using (auth.uid() = user_id);

create policy "Users can delete own notes"
  on notes for delete using (auth.uid() = user_id);

create index idx_notes_user_id on notes(user_id);

-- =============================================================
-- Payments
-- =============================================================

create table payments (
  id uuid default gen_random_uuid() primary key,
  note_id uuid references notes on delete cascade not null,
  payment_date date not null,
  amount_received numeric(10,2) not null,
  principal_portion numeric(10,2) not null,
  interest_portion numeric(10,2) not null,
  late_fee_portion numeric(10,2) default 0,
  remaining_balance numeric(12,2) not null,
  payment_status payment_status default 'on_time' not null,
  notes text,
  created_at timestamptz default now() not null
);

alter table payments enable row level security;

create policy "Users can view payments on own notes"
  on payments for select
  using (note_id in (select id from notes where user_id = auth.uid()));

create policy "Users can insert payments on own notes"
  on payments for insert
  with check (note_id in (select id from notes where user_id = auth.uid()));

create policy "Users can update payments on own notes"
  on payments for update
  using (note_id in (select id from notes where user_id = auth.uid()));

create policy "Users can delete payments on own notes"
  on payments for delete
  using (note_id in (select id from notes where user_id = auth.uid()));

create index idx_payments_note_id on payments(note_id);

-- =============================================================
-- Reminders
-- =============================================================

create table reminders (
  id uuid default gen_random_uuid() primary key,
  note_id uuid references notes on delete cascade not null,
  reminder_type reminder_type not null,
  scheduled_date date not null,
  sent_at timestamptz,
  status reminder_status default 'pending' not null,
  created_at timestamptz default now() not null
);

alter table reminders enable row level security;

create policy "Users can view reminders on own notes"
  on reminders for select
  using (note_id in (select id from notes where user_id = auth.uid()));

create policy "Users can insert reminders on own notes"
  on reminders for insert
  with check (note_id in (select id from notes where user_id = auth.uid()));

create policy "Users can update reminders on own notes"
  on reminders for update
  using (note_id in (select id from notes where user_id = auth.uid()));

create policy "Users can delete reminders on own notes"
  on reminders for delete
  using (note_id in (select id from notes where user_id = auth.uid()));

create index idx_reminders_note_id on reminders(note_id);

-- =============================================================
-- Tax Documents
-- =============================================================

create table tax_documents (
  id uuid default gen_random_uuid() primary key,
  note_id uuid references notes on delete cascade not null,
  tax_year integer not null,
  document_type text default '1098' not null,
  file_url text,
  box1_interest numeric(10,2), -- Interest received
  box2_principal numeric(10,2), -- Outstanding mortgage principal
  generated_at timestamptz,
  created_at timestamptz default now() not null
);

alter table tax_documents enable row level security;

create policy "Users can view tax docs on own notes"
  on tax_documents for select
  using (note_id in (select id from notes where user_id = auth.uid()));

create policy "Users can insert tax docs on own notes"
  on tax_documents for insert
  with check (note_id in (select id from notes where user_id = auth.uid()));

create policy "Users can update tax docs on own notes"
  on tax_documents for update
  using (note_id in (select id from notes where user_id = auth.uid()));

create policy "Users can delete tax docs on own notes"
  on tax_documents for delete
  using (note_id in (select id from notes where user_id = auth.uid()));

create index idx_tax_documents_note_id on tax_documents(note_id);

-- =============================================================
-- Updated_at trigger
-- =============================================================

create or replace function update_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create trigger set_profiles_updated_at
  before update on profiles
  for each row execute function update_updated_at();

create trigger set_notes_updated_at
  before update on notes
  for each row execute function update_updated_at();
