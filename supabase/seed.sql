-- =============================================================
-- Seed: Robert & Linda Chen — $185K, 15yr fixed @ 6.5%
-- =============================================================
-- NOTE: Run this AFTER creating a test user via the Supabase dashboard
-- or auth signup. Replace the user_id below with the actual auth.users UUID.
--
-- To use: update the @user_id variable, then run via Supabase SQL Editor.
-- =============================================================

-- Replace this UUID with your test user's auth.users id
do $$
declare
  v_user_id uuid := '00000000-0000-0000-0000-000000000001'; -- REPLACE ME
  v_note_id uuid := gen_random_uuid();
  v_principal numeric(12,2) := 185000.00;
  v_rate numeric(5,4) := 0.0650;
  v_term_months int := 180; -- 15 years
  v_payment numeric(10,2) := 1611.02; -- calculated P&I for 185K/6.5%/15yr
  v_balance numeric(12,2) := 185000.00;
  v_monthly_rate numeric := 0.0650 / 12;
  v_interest numeric(10,2);
  v_principal_paid numeric(10,2);
  v_payment_date date;
begin
  -- Insert the note
  insert into notes (
    id, user_id, borrower_name, borrower_address, borrower_city,
    borrower_state, borrower_zip, borrower_tin_encrypted,
    property_address, property_city, property_state, property_zip,
    principal_amount, interest_rate, term_months, payment_amount,
    payment_frequency, first_payment_date, origination_date,
    note_type, late_fee_amount, late_fee_type, grace_period_days, status
  ) values (
    v_note_id, v_user_id, 'Robert & Linda Chen',
    '4521 Maple Ridge Dr', 'Austin', 'TX', '78745',
    'encrypted:placeholder', -- TIN would be encrypted by the app
    '1287 Sunstone Way', 'Round Rock', 'TX', '78664',
    v_principal, v_rate, v_term_months, v_payment,
    'monthly', '2025-02-01', '2025-01-15',
    'fixed_rate', 80.55, 'flat', 15, 'active'
  );

  -- Generate 12 months of payment history (Feb 2025 → Jan 2026)
  for i in 0..11 loop
    v_payment_date := '2025-02-01'::date + (i || ' months')::interval;
    v_interest := round(v_balance * v_monthly_rate, 2);
    v_principal_paid := v_payment - v_interest;
    v_balance := v_balance - v_principal_paid;

    insert into payments (
      note_id, payment_date, amount_received,
      principal_portion, interest_portion, late_fee_portion,
      remaining_balance, payment_status, notes
    ) values (
      v_note_id, v_payment_date, v_payment,
      v_principal_paid, v_interest, 0,
      round(v_balance, 2),
      case when i = 4 then 'late' else 'on_time' end, -- June was late
      case when i = 4 then 'Received 5 days after grace period' else null end
    );
  end loop;

  -- Add a tax document stub for 2025
  insert into tax_documents (
    note_id, tax_year, document_type, box1_interest, box2_principal
  ) values (
    v_note_id, 2025, '1098', null, null -- will be calculated at year-end
  );

  raise notice 'Seed complete. Note ID: %', v_note_id;
end $$;
