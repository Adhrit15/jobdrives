-- Step 1.3: code lists, seeker profiles, account deletion (D-09 to D-12, D-22, D-41 to D-46)

-- Deleted accounts keep their row (foreign keys from enrollments and the audit log stay valid)
-- but lose their phone and email, so the identifier rule no longer applies to them.
ALTER TABLE users DROP CONSTRAINT users_has_identifier;
ALTER TABLE users ADD CONSTRAINT users_has_identifier
    CHECK (status = 'DELETED' OR phone IS NOT NULL OR email IS NOT NULL);
ALTER TABLE users ADD COLUMN deleted_at timestamptz;

-- Controlled code lists (D-10, D-12). Codes never change once used; retire one with active = false.
CREATE TABLE degrees (
    code       varchar(16) PRIMARY KEY,
    name       varchar(80) NOT NULL,
    level      varchar(8)  NOT NULL CHECK (level IN ('SCHOOL', 'DIPLOMA', 'UG', 'PG', 'OTHER')),
    sort_order int         NOT NULL,
    active     boolean     NOT NULL DEFAULT true
);

CREATE TABLE branches (
    code       varchar(16) PRIMARY KEY,
    name       varchar(80) NOT NULL,
    sort_order int         NOT NULL,
    active     boolean     NOT NULL DEFAULT true
);

CREATE TABLE cities (
    code       varchar(24) PRIMARY KEY,
    name       varchar(80) NOT NULL,
    state      varchar(40),
    sort_order int         NOT NULL,
    active     boolean     NOT NULL DEFAULT true
);

INSERT INTO degrees (code, name, level, sort_order) VALUES
    ('HSC',     'Class 12 (HSC / PUC)',                 'SCHOOL',  10),
    ('DIPLOMA', 'Diploma (Polytechnic)',                'DIPLOMA', 20),
    ('BE',      'B.E.',                                 'UG',      30),
    ('BTECH',   'B.Tech',                               'UG',      40),
    ('BCA',     'BCA',                                  'UG',      50),
    ('BSC',     'B.Sc',                                 'UG',      60),
    ('BCOM',    'B.Com',                                'UG',      70),
    ('BBA',     'BBA / BBM',                            'UG',      80),
    ('BA',      'B.A.',                                 'UG',      90),
    ('ME',      'M.E.',                                 'PG',     100),
    ('MTECH',   'M.Tech',                               'PG',     110),
    ('MCA',     'MCA',                                  'PG',     120),
    ('MSC',     'M.Sc',                                 'PG',     130),
    ('MCOM',    'M.Com',                                'PG',     140),
    ('MBA',     'MBA / PGDM',                           'PG',     150),
    ('MA',      'M.A.',                                 'PG',     160),
    ('OTHER',   'Other',                                'OTHER',  999);

INSERT INTO branches (code, name, sort_order) VALUES
    ('CSE',     'Computer Science and Engineering',     10),
    ('IT',      'Information Technology',               20),
    ('AIML',    'Artificial Intelligence and ML',       30),
    ('DS',      'Data Science',                         40),
    ('ECE',     'Electronics and Communication',        50),
    ('EEE',     'Electrical and Electronics',           60),
    ('EIE',     'Electronics and Instrumentation',      70),
    ('MECH',    'Mechanical',                           80),
    ('CIVIL',   'Civil',                                90),
    ('CHEM',    'Chemical',                            100),
    ('CS',      'Computer Science',                    110),
    ('MATHS',   'Mathematics',                         120),
    ('PHYSICS', 'Physics',                             130),
    ('CHEMSCI', 'Chemistry',                           140),
    ('STATS',   'Statistics',                          150),
    ('COMMERCE','Commerce',                            160),
    ('ACCFIN',  'Accounting and Finance',              170),
    ('ECON',    'Economics',                           180),
    ('ENGLISH', 'English',                             190),
    ('MGMT',    'Business Management',                 200),
    ('MKTG',    'Marketing',                           210),
    ('HR',      'Human Resources',                     220),
    ('GENERAL', 'General / no specialisation',         900),
    ('OTHER',   'Other',                               999);

INSERT INTO cities (code, name, state, sort_order) VALUES
    ('BENGALURU',        'Bengaluru',          'Karnataka',          10),
    ('HYDERABAD',        'Hyderabad',          'Telangana',          20),
    ('CHENNAI',          'Chennai',            'Tamil Nadu',         30),
    ('PUNE',             'Pune',               'Maharashtra',        40),
    ('MUMBAI',           'Mumbai',             'Maharashtra',        50),
    ('NAVI_MUMBAI',      'Navi Mumbai',        'Maharashtra',        60),
    ('DELHI',            'Delhi',              'Delhi',              70),
    ('NOIDA',            'Noida',              'Uttar Pradesh',      80),
    ('GREATER_NOIDA',    'Greater Noida',      'Uttar Pradesh',      90),
    ('GURUGRAM',         'Gurugram',           'Haryana',           100),
    ('KOLKATA',          'Kolkata',            'West Bengal',       110),
    ('KOCHI',            'Kochi',              'Kerala',            120),
    ('THIRUVANANTHAPURAM','Thiruvananthapuram','Kerala',            130),
    ('COIMBATORE',       'Coimbatore',         'Tamil Nadu',        140),
    ('MADURAI',          'Madurai',            'Tamil Nadu',        150),
    ('TIRUCHIRAPPALLI',  'Tiruchirappalli',    'Tamil Nadu',        160),
    ('SALEM',            'Salem',              'Tamil Nadu',        170),
    ('MYSURU',           'Mysuru',             'Karnataka',         180),
    ('MANGALURU',        'Mangaluru',          'Karnataka',         190),
    ('HUBBALLI',         'Hubballi-Dharwad',   'Karnataka',         200),
    ('BELAGAVI',         'Belagavi',           'Karnataka',         210),
    ('VISAKHAPATNAM',    'Visakhapatnam',      'Andhra Pradesh',    220),
    ('VIJAYAWADA',       'Vijayawada',         'Andhra Pradesh',    230),
    ('GUNTUR',           'Guntur',             'Andhra Pradesh',    240),
    ('TIRUPATI',         'Tirupati',           'Andhra Pradesh',    250),
    ('WARANGAL',         'Warangal',           'Telangana',         260),
    ('BHUBANESWAR',      'Bhubaneswar',        'Odisha',            270),
    ('AHMEDABAD',        'Ahmedabad',          'Gujarat',           280),
    ('VADODARA',         'Vadodara',           'Gujarat',           290),
    ('SURAT',            'Surat',              'Gujarat',           300),
    ('JAIPUR',           'Jaipur',             'Rajasthan',         310),
    ('CHANDIGARH',       'Chandigarh',         'Chandigarh',        320),
    ('MOHALI',           'Mohali',             'Punjab',            330),
    ('LUDHIANA',         'Ludhiana',           'Punjab',            340),
    ('DEHRADUN',         'Dehradun',           'Uttarakhand',       350),
    ('LUCKNOW',          'Lucknow',            'Uttar Pradesh',     360),
    ('KANPUR',           'Kanpur',             'Uttar Pradesh',     370),
    ('VARANASI',         'Varanasi',           'Uttar Pradesh',     380),
    ('INDORE',           'Indore',             'Madhya Pradesh',    390),
    ('BHOPAL',           'Bhopal',             'Madhya Pradesh',    400),
    ('NAGPUR',           'Nagpur',             'Maharashtra',       410),
    ('NASHIK',           'Nashik',             'Maharashtra',       420),
    ('AURANGABAD',       'Chhatrapati Sambhajinagar (Aurangabad)', 'Maharashtra', 430),
    ('KOLHAPUR',         'Kolhapur',           'Maharashtra',       440),
    ('RAIPUR',           'Raipur',             'Chhattisgarh',      450),
    ('PATNA',            'Patna',              'Bihar',             460),
    ('RANCHI',           'Ranchi',             'Jharkhand',         470),
    ('GUWAHATI',         'Guwahati',           'Assam',             480),
    ('GOA',              'Goa',                'Goa',               490),
    ('PUDUCHERRY',       'Puducherry',         'Puducherry',        500),
    ('JAMMU',            'Jammu',              'Jammu and Kashmir', 510),
    ('OTHER',            'Other',              NULL,                999);

-- One profile per seeker (D-09 to D-12). Free text for "Other" only when OTHER is chosen.
CREATE TABLE seeker_profiles (
    user_id            uuid          PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
    full_name          varchar(80)   NOT NULL,
    degree_code        varchar(16)   NOT NULL REFERENCES degrees (code),
    degree_other       varchar(60),
    branch_code        varchar(16)   NOT NULL REFERENCES branches (code),
    branch_other       varchar(60),
    batch_year         smallint      NOT NULL CHECK (batch_year BETWEEN 1950 AND 2100),
    aggregate_pct      numeric(5, 2) NOT NULL CHECK (aggregate_pct BETWEEN 0 AND 100),
    city_code          varchar(24)   NOT NULL REFERENCES cities (code),
    city_other         varchar(60),
    experience_months  int           NOT NULL DEFAULT 0 CHECK (experience_months BETWEEN 0 AND 600),
    experience_summary varchar(500),
    created_at         timestamptz   NOT NULL,
    updated_at         timestamptz   NOT NULL,
    CONSTRAINT seeker_degree_other CHECK ((degree_code = 'OTHER') = (degree_other IS NOT NULL)),
    CONSTRAINT seeker_branch_other CHECK ((branch_code = 'OTHER') = (branch_other IS NOT NULL)),
    CONSTRAINT seeker_city_other   CHECK ((city_code = 'OTHER') = (city_other IS NOT NULL))
);
