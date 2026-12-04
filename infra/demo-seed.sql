-- LOCAL DEMO DATA ONLY. Never run against a real database.
-- Adds a demo company, a demo recruiter and two open drives so the app can be shown
-- without first clicking through the admin screens. Safe to run more than once.
--
--   docker compose -f infra/docker-compose.yml exec -T postgres sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB"' < infra/demo-seed.sql
-- PowerShell:
--   Get-Content infra\demo-seed.sql | docker compose -f infra/docker-compose.yml exec -T postgres sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB"'
--
-- Demo recruiter sign-in (Staff sign-in):  recruiter@demo.example / Demo-Recruiter-2026
-- Needs the backend to have started once (it creates the admin and loads the skill list).

BEGIN;

INSERT INTO companies (id, name, slug, active, created_at, updated_at)
VALUES ('00000000-0000-4000-8000-00000000c001', 'Wipro (demo)', 'wipro-demo', true, now(), now())
ON CONFLICT DO NOTHING;

INSERT INTO users (id, role, email, password_hash, status, created_at, updated_at, must_change_password)
VALUES ('00000000-0000-4000-8000-00000000a001', 'RECRUITER', 'recruiter@demo.example',
        '$2a$10$2aAZUqPBDHziqgxlKZSgW.XdqUp7E7H7a5EAD/2evh0KHm2HbC3CO', 'ACTIVE', now(), now(), false)
ON CONFLICT DO NOTHING;

INSERT INTO recruiter_profiles (user_id, company_id, display_name, created_at, created_by)
SELECT '00000000-0000-4000-8000-00000000a001', '00000000-0000-4000-8000-00000000c001', 'Priya Sharma', now(),
       (SELECT id FROM users WHERE role = 'ADMIN' ORDER BY created_at LIMIT 1)
ON CONFLICT DO NOTHING;

-- Drive 1: automatic confirmation, two roles.
INSERT INTO drives (id, company_id, created_by, title, description, venue_name, venue_address, venue_city,
                    starts_at, reporting_at, enrollment_cap, approval_mode, status, active_count,
                    created_at, updated_at, opened_at)
VALUES ('00000000-0000-4000-8000-00000000d001', '00000000-0000-4000-8000-00000000c001',
        '00000000-0000-4000-8000-00000000a001',
        'Freshers walk-in: Java and Technical Support',
        'Walk-in interviews for 2024 to 2026 graduates. Aptitude test, technical round and HR round on the same day.',
        'Wipro Electronic City Campus', 'Doddakannelli, Sarjapur Road', 'BENGALURU',
        timestamptz '2026-12-18 10:00 Asia/Kolkata', timestamptz '2026-12-18 09:00 Asia/Kolkata',
        100, 'AUTO', 'OPEN', 0, now(), now(), now())
ON CONFLICT DO NOTHING;

INSERT INTO drive_roles (id, drive_id, position, name, description, openings, min_experience_months, min_pct,
                         degrees, branches, batch_years)
VALUES ('00000000-0000-4000-8000-00000000e001', '00000000-0000-4000-8000-00000000d001', 0, 'Java Developer',
        'Build and test backend services in Java and Spring.', 6, 0, 60, '{}', '{}', '{2024,2025,2026}'),
       ('00000000-0000-4000-8000-00000000e002', '00000000-0000-4000-8000-00000000d001', 1, 'Technical Support',
        'Help customers solve product issues over chat and phone.', 4, 0, 50, '{}', '{}', '{}')
ON CONFLICT DO NOTHING;

INSERT INTO drive_role_skills (role_id, skill_code, kind) VALUES
  ('00000000-0000-4000-8000-00000000e001', 'JAVA', 'REQUIRED'),
  ('00000000-0000-4000-8000-00000000e001', 'SQL', 'REQUIRED'),
  ('00000000-0000-4000-8000-00000000e001', 'SPRING', 'PREFERRED'),
  ('00000000-0000-4000-8000-00000000e001', 'GIT', 'PREFERRED'),
  ('00000000-0000-4000-8000-00000000e002', 'TECH_SUPPORT', 'REQUIRED'),
  ('00000000-0000-4000-8000-00000000e002', 'ENGLISH_COMMUNICATION', 'REQUIRED'),
  ('00000000-0000-4000-8000-00000000e002', 'TICKETING', 'PREFERRED')
ON CONFLICT DO NOTHING;

INSERT INTO drive_faqs (id, drive_id, position, question, answer) VALUES
  ('00000000-0000-4000-8000-00000000f001', '00000000-0000-4000-8000-00000000d001', 0,
   'What should I bring?', 'Two printed copies of your CV, a photo ID and your mark sheets.'),
  ('00000000-0000-4000-8000-00000000f002', '00000000-0000-4000-8000-00000000d001', 1,
   'How long will it take?', 'Plan for the whole day. Results are shared the same evening.')
ON CONFLICT DO NOTHING;

-- Drive 2: the recruiter approves each enrollment (Phase 2 manual approval).
INSERT INTO drives (id, company_id, created_by, title, description, venue_name, venue_address, venue_city,
                    starts_at, reporting_at, enrollment_cap, approval_mode, status, active_count,
                    created_at, updated_at, opened_at)
VALUES ('00000000-0000-4000-8000-00000000d002', '00000000-0000-4000-8000-00000000c001',
        '00000000-0000-4000-8000-00000000a001',
        'Customer Support walk-in (voice and non-voice)',
        'Any graduate can apply. Communication round, typing test and HR round.',
        'Wipro Kodathi Campus', 'Sarjapur Road, Kodathi', 'BENGALURU',
        timestamptz '2026-12-20 10:30 Asia/Kolkata', timestamptz '2026-12-20 09:30 Asia/Kolkata',
        40, 'MANUAL', 'OPEN', 0, now(), now(), now())
ON CONFLICT DO NOTHING;

INSERT INTO drive_roles (id, drive_id, position, name, description, openings, min_experience_months, min_pct,
                         degrees, branches, batch_years)
VALUES ('00000000-0000-4000-8000-00000000e003', '00000000-0000-4000-8000-00000000d002', 0, 'Customer Support Associate',
        'Answer customer calls and chats in English.', 10, 0, NULL, '{}', '{}', '{}')
ON CONFLICT DO NOTHING;

INSERT INTO drive_role_skills (role_id, skill_code, kind) VALUES
  ('00000000-0000-4000-8000-00000000e003', 'CUSTOMER_SUPPORT', 'REQUIRED'),
  ('00000000-0000-4000-8000-00000000e003', 'ENGLISH_COMMUNICATION', 'PREFERRED')
ON CONFLICT DO NOTHING;

COMMIT;
