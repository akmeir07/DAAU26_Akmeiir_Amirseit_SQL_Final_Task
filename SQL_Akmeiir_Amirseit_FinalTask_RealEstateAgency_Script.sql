/*
   Real Estate Agency Database (3NF)
   Database : real_estate_agency_db
   Schema   : real_estate_agency*/

-- CREATE DATABASE real_estate_agency_db;


--SECTION 2: SCHEMA CREATION & SEARCH PATH
CREATE SCHEMA IF NOT EXISTS real_estate_agency;

SET search_path TO real_estate_agency, public;


/* SECTION 3: PHYSICAL TABLE CREATION (DDL)
   Ordered strictly from parent tables to child tables to avoid FK errors.
   All tables adhere to 3NF:
     - Surrogate primary keys use BIGINT GENERATED ALWAYS AS IDENTITY.
     - Derived values use GENERATED ALWAYS AS (...) STORED to prevent
       update anomalies while satisfying computed-column requirements.
     - Natural keys carry UNIQUE constraints for idempotent lookups and DML. */

--  3.1 Parent Table: neighborhoods
-- Stores geographic and baseline neighborhood context separately from
-- properties to eliminate transitive dependencies (3NF).
CREATE TABLE IF NOT EXISTS real_estate_agency.neighborhoods (
    neighborhood_id   BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    neighborhood_code VARCHAR(20)   NOT NULL,
    neighborhood_name VARCHAR(100)  NOT NULL,
    city              VARCHAR(100)  NOT NULL,
    district          VARCHAR(100)  NOT NULL,
    safety_index      NUMERIC(4,2)  NOT NULL DEFAULT 7.50, -- Scale 0.00-10.00
    transit_score     SMALLINT      NOT NULL DEFAULT 70,   -- Scale 0-100
    created_at        TIMESTAMPTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_neighborhoods_code UNIQUE (neighborhood_code),
    CONSTRAINT uq_neighborhoods_name_city UNIQUE (neighborhood_name, city)
);

COMMENT ON TABLE real_estate_agency.neighborhoods IS
    'Geographic neighborhoods served by the agency; separated from properties for 3NF.';
-- 3.2 Parent Table: agents
-- Stores real estate agents and agency staff members.
-- Uses GENERATED ALWAYS AS (...) STORED for full_name to avoid duplication.
CREATE TABLE IF NOT EXISTS real_estate_agency.agents (
    agent_id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    license_number    VARCHAR(30)   NOT NULL,
    first_name        VARCHAR(60)   NOT NULL,
    last_name         VARCHAR(60)   NOT NULL,
    full_name         VARCHAR(121)  GENERATED ALWAYS AS (first_name || ' ' || last_name) STORED,
    staff_role        VARCHAR(40)   NOT NULL DEFAULT 'Real Estate Agent',
    email             VARCHAR(120)  NOT NULL,
    phone             VARCHAR(30)   NOT NULL,
    hire_date         DATE          NOT NULL DEFAULT CURRENT_DATE,
    base_commission_pct NUMERIC(5,2) NOT NULL DEFAULT 3.00, -- Percentage (e.g., 3.00%)
    is_active         BOOLEAN       NOT NULL DEFAULT TRUE,
    created_at        TIMESTAMPTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_agents_license UNIQUE (license_number),
    CONSTRAINT uq_agents_email UNIQUE (email)
);

COMMENT ON TABLE real_estate_agency.agents IS
    'Agency agents and staff members; license_number and email act as natural keys.';

-- 3.3 Parent Table: clients
-- Stores buyers, sellers, landlords, and tenants.
CREATE TABLE IF NOT EXISTS real_estate_agency.clients (
    client_id         BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    first_name        VARCHAR(60)   NOT NULL,
    last_name         VARCHAR(60)   NOT NULL,
    full_name         VARCHAR(121)  GENERATED ALWAYS AS (first_name || ' ' || last_name) STORED,
    client_role       VARCHAR(20)   NOT NULL, -- Buyer, Seller, Landlord, Tenant, Both
    email             VARCHAR(120)  NOT NULL,
    phone             VARCHAR(30)   NOT NULL,
    preferred_contact VARCHAR(20)   NOT NULL DEFAULT 'Email',
    registered_date   DATE          NOT NULL DEFAULT CURRENT_DATE,
    created_at        TIMESTAMPTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_clients_email UNIQUE (email)
);

COMMENT ON TABLE real_estate_agency.clients IS
    'Agency clients covering buyers, sellers, landlords, and tenants.';

-- 3.4 Parent Table: property_features
-- Catalog of standardized property amenities/features (part of M:N relation).
CREATE TABLE IF NOT EXISTS real_estate_agency.property_features (
    feature_id        BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    feature_code      VARCHAR(30)   NOT NULL,
    feature_name      VARCHAR(80)   NOT NULL,
    feature_category  VARCHAR(40)   NOT NULL DEFAULT 'General',
    CONSTRAINT uq_property_features_code UNIQUE (feature_code),
    CONSTRAINT uq_property_features_name UNIQUE (feature_name)
);

COMMENT ON TABLE real_estate_agency.property_features IS
    'Master list of property amenities/features used in the M:N relationship with properties.';

-- 3.5 Child Table: properties (depends on neighborhoods)
-- Detailed records of properties listed for sale or rent.
-- Includes STORED generated column price_per_sqm for fast analytical queries.
CREATE TABLE IF NOT EXISTS real_estate_agency.properties (
    property_id       BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    cadastral_number  VARCHAR(40)   NOT NULL, -- Natural key (unique property registry ID)
    neighborhood_id   BIGINT        NOT NULL,
    street_address    VARCHAR(200)  NOT NULL,
    property_type     VARCHAR(30)   NOT NULL, -- Apartment, House, Townhouse, Commercial, Studio
    listing_type      VARCHAR(10)   NOT NULL, -- Sale, Rent
    listing_status    VARCHAR(20)   NOT NULL DEFAULT 'Available',
    area_sqm          NUMERIC(10,2) NOT NULL,
    bedrooms          SMALLINT      NOT NULL DEFAULT 1,
    bathrooms         NUMERIC(3,1)  NOT NULL DEFAULT 1.0,
    year_built        SMALLINT      NOT NULL,
    listing_price     NUMERIC(14,2) NOT NULL, -- Exact decimal chosen over FLOAT for currency accuracy
    price_per_sqm     NUMERIC(12,2) GENERATED ALWAYS AS (ROUND(listing_price / NULLIF(area_sqm, 0), 2)) STORED,
    listed_date       DATE          NOT NULL DEFAULT CURRENT_DATE,
    description       TEXT,
    created_at        TIMESTAMPTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_properties_neighborhood
        FOREIGN KEY (neighborhood_id)
        REFERENCES real_estate_agency.neighborhoods (neighborhood_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT
);

COMMENT ON TABLE real_estate_agency.properties IS
    'Properties listed for sale or rent; uses NUMERIC(14,2) for exact monetary precision.';
-- 3.6 Junction Table: property_feature_map (depends on properties, property_features)
-- Resolves the Many-to-Many (M:N) relationship between properties and features.
-- Uses a composite primary key (property_id, feature_id) to guarantee uniqueness.
CREATE TABLE IF NOT EXISTS real_estate_agency.property_feature_map (
    property_id       BIGINT        NOT NULL,
    feature_id        BIGINT        NOT NULL,
    verified_date     DATE          NOT NULL DEFAULT CURRENT_DATE,
    feature_notes     VARCHAR(150),
    CONSTRAINT pk_property_feature_map PRIMARY KEY (property_id, feature_id),
    CONSTRAINT fk_pfm_property
        FOREIGN KEY (property_id)
        REFERENCES real_estate_agency.properties (property_id)
        ON UPDATE CASCADE
        ON DELETE CASCADE,
    CONSTRAINT fk_pfm_feature
        FOREIGN KEY (feature_id)
        REFERENCES real_estate_agency.property_features (feature_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT
);

COMMENT ON TABLE real_estate_agency.property_feature_map IS
    'Associative junction table resolving the M:N relationship between properties and property_features.';

-- 3.7 Child Table: transactions (depends on properties, agents, clients)
-- Records all real estate sale and rental deals facilitated by the agency.
-- commission_amount is GENERATED ALWAYS AS (...) STORED to ensure consistency.
CREATE TABLE IF NOT EXISTS real_estate_agency.transactions (
    transaction_id     BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    transaction_code   VARCHAR(30)   NOT NULL, -- Natural key (e.g., TXN-2026-0001)
    property_id        BIGINT        NOT NULL,
    agent_id           BIGINT        NOT NULL,
    buyer_tenant_id    BIGINT        NOT NULL,
    seller_landlord_id BIGINT        NOT NULL,
    transaction_type   VARCHAR(10)   NOT NULL, -- Sale, Rent
    transaction_date   DATE          NOT NULL DEFAULT CURRENT_DATE,
    deal_price         NUMERIC(14,2) NOT NULL,
    commission_rate    NUMERIC(5,2)  NOT NULL DEFAULT 3.00,
    commission_amount  NUMERIC(14,2) GENERATED ALWAYS AS (ROUND(deal_price * commission_rate / 100.0, 2)) STORED,
    payment_method     VARCHAR(30)   NOT NULL DEFAULT 'Bank Transfer',
    notes              TEXT,
    created_at         TIMESTAMPTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_transactions_code UNIQUE (transaction_code),
    CONSTRAINT fk_transactions_property
        FOREIGN KEY (property_id)
        REFERENCES real_estate_agency.properties (property_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,
    CONSTRAINT fk_transactions_agent
        FOREIGN KEY (agent_id)
        REFERENCES real_estate_agency.agents (agent_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,
    CONSTRAINT fk_transactions_buyer_tenant
        FOREIGN KEY (buyer_tenant_id)
        REFERENCES real_estate_agency.clients (client_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,
    CONSTRAINT fk_transactions_seller_landlord
        FOREIGN KEY (seller_landlord_id)
        REFERENCES real_estate_agency.clients (client_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT
);

COMMENT ON TABLE real_estate_agency.transactions IS
    'Real estate sale and rental transactions linking properties, agents, and both client parties.';

-- 3.8 Child Table: financial_records (depends on transactions, agents)
-- Tracks commissions earned, service fees, and agency operating expenses.
-- signed_amount is GENERATED ALWAYS AS (...) STORED so SUM(signed_amount)
-- directly computes agency profitability.
CREATE TABLE IF NOT EXISTS real_estate_agency.financial_records (
    record_id         BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    record_code       VARCHAR(30)   NOT NULL, -- Natural key (e.g., FIN-2026-0001)
    transaction_id    BIGINT,                 -- Nullable for general agency overhead/marketing expenses
    agent_id          BIGINT,                 -- Nullable for office-wide expenses
    record_type       VARCHAR(20)   NOT NULL, -- Commission, Fee, Expense
    category          VARCHAR(50)   NOT NULL, -- e.g., Deal Commission, Legal Fee, Marketing, Office Rent
    record_date       DATE          NOT NULL DEFAULT CURRENT_DATE,
    amount            NUMERIC(14,2) NOT NULL, -- Stored as positive magnitude; direction enforced by signed_amount
    signed_amount     NUMERIC(14,2) GENERATED ALWAYS AS (
                          CASE WHEN record_type = 'Expense' THEN -amount ELSE amount END
                      ) STORED,
    description       VARCHAR(250),
    created_at        TIMESTAMPTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_financial_records_code UNIQUE (record_code),
    CONSTRAINT fk_financial_records_transaction
        FOREIGN KEY (transaction_id)
        REFERENCES real_estate_agency.transactions (transaction_id)
        ON UPDATE CASCADE
        ON DELETE SET NULL,
    CONSTRAINT fk_financial_records_agent
        FOREIGN KEY (agent_id)
        REFERENCES real_estate_agency.agents (agent_id)
        ON UPDATE CASCADE
        ON DELETE SET NULL
);

COMMENT ON TABLE real_estate_agency.financial_records IS
    'Agency financial ledger logging commissions earned, fees, and expenses for profitability tracking.';

-- 3.9 Child Table: market_snapshots (depends on neighborhoods)
-- Stores periodic market trends, pricing history, and neighborhood statistics.
CREATE TABLE IF NOT EXISTS real_estate_agency.market_snapshots (
    snapshot_id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    neighborhood_id      BIGINT        NOT NULL,
    snapshot_date        DATE          NOT NULL,
    property_type        VARCHAR(30)   NOT NULL,
    avg_price_per_sqm    NUMERIC(12,2) NOT NULL,
    median_listing_price NUMERIC(14,2) NOT NULL,
    avg_days_on_market   SMALLINT      NOT NULL DEFAULT 30,
    active_listings_cnt  INTEGER       NOT NULL DEFAULT 0,
    yoy_price_change_pct NUMERIC(5,2)  NOT NULL DEFAULT 0.00,
    created_at           TIMESTAMPTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_market_snapshots_natural UNIQUE (neighborhood_id, snapshot_date, property_type),
    CONSTRAINT fk_market_snapshots_neighborhood
        FOREIGN KEY (neighborhood_id)
        REFERENCES real_estate_agency.neighborhoods (neighborhood_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT
);

COMMENT ON TABLE real_estate_agency.market_snapshots IS
    'Time-series market analytics tracking neighborhood pricing history, demand, and YoY trends.';


/* 
   SECTION 4: ALTER TABLE CONSTRAINTS (CHECK, UNIQUE, NOT NULL)
   Idempotent DO block ensures every constraint is added cleanly via ALTER TABLE
   and can be re-executed safely without duplicate-constraint errors. */
DO $$
BEGIN
    -- 1. UNIQUE constraint via ALTER TABLE on properties natural key
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'uq_properties_cadastral_number') THEN
        ALTER TABLE real_estate_agency.properties
            ADD CONSTRAINT uq_properties_cadastral_number UNIQUE (cadastral_number);
    END IF;

    -- 2. Explicit NOT NULL enforcement via ALTER TABLE
    ALTER TABLE real_estate_agency.properties
        ALTER COLUMN street_address SET NOT NULL;

    -- 3. CHECK: Date must be strictly greater than January 1, 2026
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'chk_transactions_date_after_2026') THEN
        ALTER TABLE real_estate_agency.transactions
            ADD CONSTRAINT chk_transactions_date_after_2026
            CHECK (transaction_date > DATE '2026-01-01');
    END IF;

    -- 4. CHECK: Measured values (listing_price, area_sqm, bedrooms, bathrooms) cannot be negative
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'chk_properties_non_negative_metrics') THEN
        ALTER TABLE real_estate_agency.properties
            ADD CONSTRAINT chk_properties_non_negative_metrics
            CHECK (listing_price >= 0 AND area_sqm > 0 AND bedrooms >= 0 AND bathrooms >= 0);
    END IF;

    -- 5. CHECK: Allowed values for property listing_status and listing_type
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'chk_properties_allowed_values') THEN
        ALTER TABLE real_estate_agency.properties
            ADD CONSTRAINT chk_properties_allowed_values
            CHECK (
                listing_type IN ('Sale', 'Rent')
                AND listing_status IN ('Available', 'Under Contract', 'Sold', 'Rented', 'Off Market')
                AND property_type IN ('Apartment', 'House', 'Townhouse', 'Commercial', 'Studio')
            );
    END IF;

    -- 6. CHECK: Transaction business rules (valid type, non-negative deal price, valid commission %, distinct parties)
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'chk_transactions_business_rules') THEN
        ALTER TABLE real_estate_agency.transactions
            ADD CONSTRAINT chk_transactions_business_rules
            CHECK (
                transaction_type IN ('Sale', 'Rent')
                AND deal_price > 0
                AND commission_rate >= 0 AND commission_rate <= 25.00
                AND buyer_tenant_id <> seller_landlord_id
            );
    END IF;

    -- 7. CHECK: Financial record type whitelist, positive amount, and date > 2026-01-01
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'chk_financial_records_valid') THEN
        ALTER TABLE real_estate_agency.financial_records
            ADD CONSTRAINT chk_financial_records_valid
            CHECK (
                record_type IN ('Commission', 'Fee', 'Expense')
                AND amount > 0
                AND record_date > DATE '2026-01-01'
            );
    END IF;

    -- 8. CHECK: Client role whitelist
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'chk_clients_role_allowed') THEN
        ALTER TABLE real_estate_agency.clients
            ADD CONSTRAINT chk_clients_role_allowed
            CHECK (client_role IN ('Buyer', 'Seller', 'Landlord', 'Tenant', 'Both'));
    END IF;

    -- 9. CHECK: Market snapshot date > 2026-01-01 and non-negative metrics
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'chk_market_snapshots_valid') THEN
        ALTER TABLE real_estate_agency.market_snapshots
            ADD CONSTRAINT chk_market_snapshots_valid
            CHECK (
                snapshot_date > DATE '2026-01-01'
                AND avg_price_per_sqm >= 0
                AND median_listing_price >= 0
                AND avg_days_on_market >= 0
                AND active_listings_cnt >= 0
            );
    END IF;

    -- 10. CHECK: Neighborhood scores within valid bounds
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'chk_neighborhoods_score_bounds') THEN
        ALTER TABLE real_estate_agency.neighborhoods
            ADD CONSTRAINT chk_neighborhoods_score_bounds
            CHECK (safety_index >= 0 AND safety_index <= 10.00 AND transit_score BETWEEN 0 AND 100);
    END IF;

    -- 11. CHECK: Realistic construction year for properties
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'chk_properties_year_built_valid') THEN
        ALTER TABLE real_estate_agency.properties
            ADD CONSTRAINT chk_properties_year_built_valid
            CHECK (year_built BETWEEN 1850 AND 2030);
    END IF;

    -- 12. CHECK: Agent base commission percentage within realistic bounds
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'chk_agents_commission_bounds') THEN
        ALTER TABLE real_estate_agency.agents
            ADD CONSTRAINT chk_agents_commission_bounds
            CHECK (base_commission_pct >= 0 AND base_commission_pct <= 25.00);
    END IF;
END $$;

-- Supporting indexes on foreign keys and analytics date columns
CREATE INDEX IF NOT EXISTS idx_properties_neighborhood_id   ON real_estate_agency.properties (neighborhood_id);
CREATE INDEX IF NOT EXISTS idx_transactions_date            ON real_estate_agency.transactions (transaction_date);
CREATE INDEX IF NOT EXISTS idx_transactions_property_id     ON real_estate_agency.transactions (property_id);
CREATE INDEX IF NOT EXISTS idx_transactions_agent_id        ON real_estate_agency.transactions (agent_id);
CREATE INDEX IF NOT EXISTS idx_financial_records_txn_id     ON real_estate_agency.financial_records (transaction_id);
CREATE INDEX IF NOT EXISTS idx_market_snapshots_nbhd_date   ON real_estate_agency.market_snapshots (neighborhood_id, snapshot_date);


/* SECTION 5: SAMPLE DATA POPULATION (DML)
   - At least 6+ rows per table (60+ total rows across 9 tables).
   - Data spans the last 3 months (September 2026 - December 2026).
   - Zero surrogate key values supplied (generated dynamically by IDENTITY).
   - Foreign keys resolved via natural keys (no hardcoded IDs).
   - DEFAULT values specified explicitly where appropriate.
   - Fully idempotent (ON CONFLICT DO NOTHING) -> zero duplicates on rerun. */

-- 5.1 neighborhoods (6 rows)
INSERT INTO real_estate_agency.neighborhoods
    (neighborhood_code, neighborhood_name, city, district, safety_index, transit_score, created_at)
VALUES
    ('NBH-ALM-01', 'Medeu Hills',      'Almaty', 'Medeu',      9.20, 82, DEFAULT),
    ('NBH-ALM-02', 'Bostandyk Park',   'Almaty', 'Bostandyk',  8.70, 91, DEFAULT),
    ('NBH-ALM-03', 'Almaly Center',    'Almaty', 'Almaly',     8.40, 96, DEFAULT),
    ('NBH-ALM-04', 'Esentai River',    'Almaty', 'Bostandyk',  9.40, 88, DEFAULT),
    ('NBH-ALM-05', 'Samal Gardens',    'Almaty', 'Medeu',      8.90, 90, DEFAULT),
    ('NBH-ALM-06', 'Auezov West',      'Almaty', 'Auezov',     DEFAULT, DEFAULT, DEFAULT)
ON CONFLICT (neighborhood_code) DO NOTHING;

-- 5.2 agents (6 rows)
INSERT INTO real_estate_agency.agents
    (license_number, first_name, last_name, staff_role, email, phone, hire_date, base_commission_pct, is_active)
VALUES
    ('LIC-2024-101', 'Amina',   'Suleimenova', 'Senior Agent',      'amina.s@primeestate.kz',   '+7-701-555-0101', DATE '2024-03-15', 3.50, DEFAULT),
    ('LIC-2024-102', 'Timur',   'Kassymov',    DEFAULT,             'timur.k@primeestate.kz',   '+7-701-555-0102', DATE '2024-06-01', DEFAULT, DEFAULT),
    ('LIC-2025-103', 'Elena',   'Morozova',    'Commercial Agent',  'elena.m@primeestate.kz',   '+7-701-555-0103', DATE '2025-01-20', 4.00, DEFAULT),
    ('LIC-2025-104', 'Daniyar', 'Nurlanov',    DEFAULT,             'daniyar.n@primeestate.kz', '+7-701-555-0104', DATE '2025-04-10', DEFAULT, DEFAULT),
    ('LIC-2025-105', 'Madina',  'Akhmetova',   'Leasing Specialist','madina.a@primeestate.kz',  '+7-701-555-0105', DATE '2025-08-05', 2.50, DEFAULT),
    ('LIC-2026-106', 'Ruslan',  'Bekturov',    'Agency Manager',    'ruslan.b@primeestate.kz',  '+7-701-555-0106', DATE '2026-02-01', 2.00, DEFAULT)
ON CONFLICT (license_number) DO NOTHING;

-- 5.3 clients (8 rows covering Buyer, Seller, Landlord, Tenant, Both)
INSERT INTO real_estate_agency.clients
    (first_name, last_name, client_role, email, phone, preferred_contact, registered_date)
VALUES
    ('Arman',    'Tulegenov',  'Buyer',    'arman.t@mail.kz',      '+7-707-111-2001', DEFAULT,   DATE '2026-09-05'),
    ('Saule',    'Ospanova',   'Seller',   'saule.o@mail.kz',      '+7-707-111-2002', 'Phone',   DATE '2026-09-06'),
    ('Marat',    'Zhunusov',   'Landlord', 'marat.z@mail.kz',      '+7-707-111-2003', 'Email',   DATE '2026-09-10'),
    ('Aigerim',  'Serikbay',   'Tenant',   'aigerim.s@mail.kz',    '+7-707-111-2004', 'WhatsApp',DATE '2026-09-12'),
    ('Viktor',   'Petrov',     'Buyer',    'viktor.p@mail.kz',     '+7-707-111-2005', DEFAULT,   DATE '2026-10-02'),
    ('Dinara',   'Baimukhan',  'Seller',   'dinara.b@mail.kz',     '+7-707-111-2006', 'Phone',   DATE '2026-10-04'),
    ('Nursultan','Alimov',     'Both',     'nursultan.a@mail.kz',  '+7-707-111-2007', DEFAULT,   DATE '2026-10-15'),
    ('Klara',    'Ismailova',  'Tenant',   'klara.i@mail.kz',      '+7-707-111-2008', 'WhatsApp',DATE '2026-11-01')
ON CONFLICT (email) DO NOTHING;

-- 5.4 property_features (7 rows)
INSERT INTO real_estate_agency.property_features
    (feature_code, feature_name, feature_category)
VALUES
    ('FEAT-PARK', 'Underground Parking', 'Parking'),
    ('FEAT-SEC',  '24/7 Security',       'Security'),
    ('FEAT-BALC', 'Panoramic Balcony',   'Exterior'),
    ('FEAT-SMRT', 'Smart Home System',   'Technology'),
    ('FEAT-FURN', 'Fully Furnished',     'Interior'),
    ('FEAT-GYM',  'Resident Fitness Gym','Amenities'),
    ('FEAT-HEAT', 'Floor Heating',       DEFAULT)
ON CONFLICT (feature_code) DO NOTHING;

-- 5.5 properties (8 rows - FKs resolved via neighborhoods.neighborhood_code)
INSERT INTO real_estate_agency.properties
    (cadastral_number, neighborhood_id, street_address, property_type, listing_type,
     listing_status, area_sqm, bedrooms, bathrooms, year_built, listing_price, listed_date, description)
SELECT v.cadastral_number, n.neighborhood_id, v.street_address, v.property_type, v.listing_type,
       v.listing_status, v.area_sqm, v.bedrooms, v.bathrooms, v.year_built, v.listing_price, v.listed_date, v.description
FROM (VALUES
    ('CAD-2026-001', 'NBH-ALM-01', '14 Dostyk Ave, Apt 42',        'Apartment',  'Sale', 'Sold',      115.50, 3, 2.0, 2022, 245000.00, DATE '2026-09-08', 'Mountain-view 3BR apartment in Medeu Hills'),
    ('CAD-2026-002', 'NBH-ALM-02', '88 Al-Farabi Ave, Unit 12',    'Apartment',  'Rent', 'Rented',     78.00, 2, 1.5, 2021,   1850.00, DATE '2026-09-14', 'Modern 2BR near Bostandyk Park'),
    ('CAD-2026-003', 'NBH-ALM-04', '5 Esentai Walk, Villa 3',      'Townhouse',  'Sale', 'Sold',      240.00, 4, 3.5, 2023, 560000.00, DATE '2026-10-03', 'Luxury riverside townhouse with private terrace'),
    ('CAD-2026-004', 'NBH-ALM-03', '102 Abylai Khan St, Suite 4',  'Commercial', 'Sale', 'Sold',      165.00, 0, 2.0, 2019, 390000.00, DATE '2026-10-12', 'Prime ground-floor retail space in Almaly Center'),
    ('CAD-2026-005', 'NBH-ALM-05', '27 Samal-2 Microdistrict',     'Apartment',  'Rent', 'Rented',     92.00, 2, 2.0, 2020,   2200.00, DATE '2026-11-02', 'Renovated 2BR apartment with panoramic balcony'),
    ('CAD-2026-006', 'NBH-ALM-06', '45 Abay Ave, Apt 19',          'Studio',     'Sale', 'Sold',       44.00, 1, 1.0, 2024,  78000.00, DATE '2026-11-10', 'Compact investment studio close to metro'),
    ('CAD-2026-007', 'NBH-ALM-01', '71 Omarova St, Residence 8',   'House',      'Sale', 'Available', 310.00, 5, 4.0, 2024, 720000.00, DATE '2026-11-22', 'Detached family home with landscaped garden'),
    ('CAD-2026-008', 'NBH-ALM-02', '19 Rozybakiev St, Apt 65',     'Apartment',  'Rent', 'Available',  68.50, 2, 1.0, 2023,   1600.00, DATE '2026-11-28', 'Bright 2BR apartment ready for immediate move-in')
) AS v(cadastral_number, neighborhood_code, street_address, property_type, listing_type,
       listing_status, area_sqm, bedrooms, bathrooms, year_built, listing_price, listed_date, description)
JOIN real_estate_agency.neighborhoods n ON n.neighborhood_code = v.neighborhood_code
ON CONFLICT (cadastral_number) DO NOTHING;

-- 5.6 property_feature_map (12 rows - M:N associations resolved via natural keys)
INSERT INTO real_estate_agency.property_feature_map
    (property_id, feature_id, verified_date, feature_notes)
SELECT p.property_id, f.feature_id, v.verified_date, v.feature_notes
FROM (VALUES
    ('CAD-2026-001', 'FEAT-PARK', DATE '2026-09-08', '2 dedicated underground bays'),
    ('CAD-2026-001', 'FEAT-SEC',  DATE '2026-09-08', 'Gated complex with concierge'),
    ('CAD-2026-001', 'FEAT-BALC', DATE '2026-09-08', 'South-facing mountain view'),
    ('CAD-2026-002', 'FEAT-FURN', DATE '2026-09-14', 'Includes washer, dryer, dishwasher'),
    ('CAD-2026-002', 'FEAT-GYM',  DATE '2026-09-14', 'Free access for tenants'),
    ('CAD-2026-003', 'FEAT-PARK', DATE '2026-10-03', 'Private heated 2-car garage'),
    ('CAD-2026-003', 'FEAT-SMRT', DATE '2026-10-03', 'Climate and lighting automation'),
    ('CAD-2026-003', 'FEAT-HEAT', DATE '2026-10-03', 'Hydronic underfloor heating'),
    ('CAD-2026-004', 'FEAT-SEC',  DATE '2026-10-12', 'CCTV and alarm installed'),
    ('CAD-2026-005', 'FEAT-BALC', DATE '2026-11-02', 'Glazed loggia'),
    ('CAD-2026-005', 'FEAT-FURN', DATE '2026-11-02', 'Designer furniture package'),
    ('CAD-2026-007', 'FEAT-SMRT', DATE '2026-11-22', 'Full solar + smart home integration')
) AS v(cadastral_number, feature_code, verified_date, feature_notes)
JOIN real_estate_agency.properties p        ON p.cadastral_number = v.cadastral_number
JOIN real_estate_agency.property_features f ON f.feature_code     = v.feature_code
ON CONFLICT (property_id, feature_id) DO NOTHING;

-- 5.7 transactions (6 rows spanning last 3 months: Sep, Oct, Nov, Dec 2026)
INSERT INTO real_estate_agency.transactions
    (transaction_code, property_id, agent_id, buyer_tenant_id, seller_landlord_id,
     transaction_type, transaction_date, deal_price, commission_rate, payment_method, notes)
SELECT v.transaction_code, p.property_id, a.agent_id, cb.client_id, cs.client_id,
       v.transaction_type, v.transaction_date, v.deal_price, v.commission_rate, v.payment_method, v.notes
FROM (VALUES
    ('TXN-2026-001', 'CAD-2026-001', 'LIC-2024-101', 'arman.t@mail.kz',     'saule.o@mail.kz',     'Sale', DATE '2026-09-18', 240000.00, 3.50, 'Mortgage',      'Closed within 10 days of listing'),
    ('TXN-2026-002', 'CAD-2026-002', 'LIC-2025-105', 'aigerim.s@mail.kz',   'marat.z@mail.kz',     'Rent', DATE '2026-09-25',   1850.00, 5.00, 'Bank Transfer', '12-month residential lease'),
    ('TXN-2026-003', 'CAD-2026-003', 'LIC-2024-101', 'viktor.p@mail.kz',    'dinara.b@mail.kz',    'Sale', DATE '2026-10-15', 550000.00, 3.50, 'Bank Transfer', 'Cash buyer, expedited closing'),
    ('TXN-2026-004', 'CAD-2026-004', 'LIC-2025-103', 'nursultan.a@mail.kz', 'saule.o@mail.kz',     'Sale', DATE '2026-10-28', 385000.00, 4.00, 'Bank Transfer', 'Commercial acquisition'),
    ('TXN-2026-005', 'CAD-2026-005', 'LIC-2025-105', 'klara.i@mail.kz',     'marat.z@mail.kz',     'Rent', DATE '2026-11-12',   2200.00, 5.00, 'Bank Transfer', 'Corporate relocation lease'),
    ('TXN-2026-006', 'CAD-2026-006', 'LIC-2024-102', 'arman.t@mail.kz',     'nursultan.a@mail.kz', 'Sale', DATE '2026-12-01',  76500.00, 3.00, 'Mortgage',      'First-week December closing')
) AS v(transaction_code, cadastral_number, license_number, buyer_email, seller_email,
       transaction_type, transaction_date, deal_price, commission_rate, payment_method, notes)
JOIN real_estate_agency.properties p ON p.cadastral_number = v.cadastral_number
JOIN real_estate_agency.agents a     ON a.license_number   = v.license_number
JOIN real_estate_agency.clients cb   ON cb.email           = v.buyer_email
JOIN real_estate_agency.clients cs   ON cs.email           = v.seller_email
ON CONFLICT (transaction_code) DO NOTHING;

-- 5.8 financial_records (10 rows: commissions, legal/staging fees, and expenses)
INSERT INTO real_estate_agency.financial_records
    (record_code, transaction_id, agent_id, record_type, category, record_date, amount, description)
SELECT v.record_code, t.transaction_id, a.agent_id, v.record_type, v.category, v.record_date, v.amount, v.description
FROM (VALUES
    ('FIN-2026-001', 'TXN-2026-001', 'LIC-2024-101', 'Commission', 'Sale Commission',   DATE '2026-09-18',  8400.00, '3.5% commission on CAD-2026-001'),
    ('FIN-2026-002', 'TXN-2026-002', 'LIC-2025-105', 'Commission', 'Leasing Commission',DATE '2026-09-25',    92.50, '5.0% leasing commission on CAD-2026-002'),
    ('FIN-2026-003', NULL,           'LIC-2026-106', 'Expense',    'Digital Marketing', DATE '2026-09-30',  1200.00, 'September portal & social media ads'),
    ('FIN-2026-004', 'TXN-2026-003', 'LIC-2024-101', 'Commission', 'Sale Commission',   DATE '2026-10-15', 19250.00, '3.5% commission on Esentai Villa 3'),
    ('FIN-2026-005', 'TXN-2026-003', 'LIC-2024-101', 'Fee',        'Legal & Escrow Fee',DATE '2026-10-15',   650.00, 'Document verification & closing support'),
    ('FIN-2026-006', 'TXN-2026-004', 'LIC-2025-103', 'Commission', 'Commercial Comm.',  DATE '2026-10-28', 15400.00, '4.0% commercial sale commission'),
    ('FIN-2026-007', 'TXN-2026-004', 'LIC-2025-103', 'Expense',    'Property Staging',  DATE '2026-10-20',   850.00, 'Commercial photography & floor plan'),
    ('FIN-2026-008', 'TXN-2026-005', 'LIC-2025-105', 'Commission', 'Leasing Commission',DATE '2026-11-12',   110.00, '5.0% leasing commission on Samal-2'),
    ('FIN-2026-009', NULL,           'LIC-2026-106', 'Expense',    'Office Operations', DATE '2026-11-30',  2400.00, 'November office rent and utilities'),
    ('FIN-2026-010', 'TXN-2026-006', 'LIC-2024-102', 'Commission', 'Sale Commission',   DATE '2026-12-01',  2295.00, '3.0% commission on Auezov studio')
) AS v(record_code, transaction_code, license_number, record_type, category, record_date, amount, description)
LEFT JOIN real_estate_agency.transactions t ON t.transaction_code = v.transaction_code
LEFT JOIN real_estate_agency.agents a       ON a.license_number   = v.license_number
ON CONFLICT (record_code) DO NOTHING;

-- 5.9 market_snapshots (8 rows spanning Sep, Oct, Nov, Dec 2026)
INSERT INTO real_estate_agency.market_snapshots
    (neighborhood_id, snapshot_date, property_type, avg_price_per_sqm,
     median_listing_price, avg_days_on_market, active_listings_cnt, yoy_price_change_pct)
SELECT n.neighborhood_id, v.snapshot_date, v.property_type, v.avg_price_per_sqm,
       v.median_listing_price, v.avg_days_on_market, v.active_listings_cnt, v.yoy_price_change_pct
FROM (VALUES
    ('NBH-ALM-01', DATE '2026-09-30', 'Apartment',  2100.00, 240000.00, 24, 48,  6.40),
    ('NBH-ALM-02', DATE '2026-09-30', 'Apartment',  1950.00, 175000.00, 19, 62,  5.80),
    ('NBH-ALM-04', DATE '2026-10-31', 'Townhouse',  2350.00, 545000.00, 31, 14,  8.10),
    ('NBH-ALM-03', DATE '2026-10-31', 'Commercial', 2400.00, 395000.00, 38, 22,  4.50),
    ('NBH-ALM-05', DATE '2026-11-30', 'Apartment',  2050.00, 210000.00, 21, 35,  6.10),
    ('NBH-ALM-06', DATE '2026-11-30', 'Studio',     1750.00,  79000.00, 16, 54,  7.20),
    ('NBH-ALM-01', DATE '2026-12-01', 'House',      2320.00, 710000.00, 42, 11,  7.90),
    ('NBH-ALM-02', DATE '2026-12-01', 'Apartment',  1990.00, 180000.00, 18, 59,  6.05)
) AS v(neighborhood_code, snapshot_date, property_type, avg_price_per_sqm,
       median_listing_price, avg_days_on_market, active_listings_cnt, yoy_price_change_pct)
JOIN real_estate_agency.neighborhoods n ON n.neighborhood_code = v.neighborhood_code
ON CONFLICT (neighborhood_id, snapshot_date, property_type) DO NOTHING;


/* ============================================================================
   SECTION 6: FUNCTIONS
   ============================================================================ */

-- ----------------------------------------------------------------------------
-- 6.1 Dynamic Update Function
-- Updates a single specified column for a given property_id.
-- Uses strict column whitelisting and format('%I') to prevent SQL injection.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION real_estate_agency.fn_update_property_attribute(
    p_property_id BIGINT,
    p_column_name TEXT,
    p_new_value   TEXT
)
RETURNS VOID
LANGUAGE plpgsql
AS $$
DECLARE
    v_col_type TEXT;
    v_sql      TEXT;
    v_rowcount INTEGER;
BEGIN
    -- Validate column against an explicit whitelist of updatable columns
    -- (prevents updating PK, generated columns, or SQL injection)
    SELECT data_type
    INTO v_col_type
    FROM information_schema.columns
    WHERE table_schema = 'real_estate_agency'
      AND table_name   = 'properties'
      AND column_name  = lower(p_column_name)
      AND column_name IN (
          'street_address', 'property_type', 'listing_type',
          'listing_status', 'area_sqm', 'bedrooms',
          'bathrooms', 'year_built', 'listing_price',
          'listed_date', 'description'
      );

    IF v_col_type IS NULL THEN
        RAISE EXCEPTION 'Column "%" is either invalid or not updatable on properties.', p_column_name;
    END IF;

    -- Build type-safe dynamic UPDATE statement
    v_sql := format(
        'UPDATE real_estate_agency.properties SET %I = CAST($1 AS %s) WHERE property_id = $2',
        lower(p_column_name),
        v_col_type
    );

    EXECUTE v_sql USING p_new_value, p_property_id;
    GET DIAGNOSTICS v_rowcount = ROW_COUNT;

    IF v_rowcount = 0 THEN
        RAISE EXCEPTION 'No property found with property_id = %.', p_property_id;
    END IF;

    RAISE NOTICE 'Property ID % updated successfully: % = %.',
        p_property_id, lower(p_column_name), p_new_value;
END;
$$;

COMMENT ON FUNCTION real_estate_agency.fn_update_property_attribute(BIGINT, TEXT, TEXT) IS
    'Safely updates a whitelisted column in properties using primary key, column name, and new value.';

-- 6.2 Add New Transaction Function
-- Inserts a new transaction using natural keys for all referenced entities,
-- automatically updates property status, and logs the agency commission.
-- Returns VOID and confirms insertion via RAISE NOTICE.
CREATE OR REPLACE FUNCTION real_estate_agency.fn_add_transaction(
    p_transaction_code     VARCHAR,
    p_cadastral_number     VARCHAR,
    p_agent_license        VARCHAR,
    p_buyer_tenant_email   VARCHAR,
    p_seller_landlord_email VARCHAR,
    p_transaction_type     VARCHAR,
    p_deal_price           NUMERIC,
    p_commission_rate      NUMERIC DEFAULT 3.00,
    p_transaction_date     DATE    DEFAULT CURRENT_DATE,
    p_payment_method       VARCHAR DEFAULT 'Bank Transfer',
    p_notes                TEXT    DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
AS $$
DECLARE
    v_property_id        BIGINT;
    v_agent_id           BIGINT;
    v_buyer_tenant_id    BIGINT;
    v_seller_landlord_id BIGINT;
    v_transaction_id     BIGINT;
    v_commission_amt     NUMERIC(14,2);
    v_new_status         VARCHAR(20);
BEGIN
    -- Resolve all foreign keys dynamically via natural keys (no hardcoded IDs)
    SELECT property_id INTO v_property_id
    FROM real_estate_agency.properties
    WHERE cadastral_number = p_cadastral_number;

    IF v_property_id IS NULL THEN
        RAISE EXCEPTION 'Property with cadastral number "%" not found.', p_cadastral_number;
    END IF;

    SELECT agent_id INTO v_agent_id
    FROM real_estate_agency.agents
    WHERE license_number = p_agent_license;

    IF v_agent_id IS NULL THEN
        RAISE EXCEPTION 'Agent with license number "%" not found.', p_agent_license;
    END IF;

    SELECT client_id INTO v_buyer_tenant_id
    FROM real_estate_agency.clients
    WHERE email = p_buyer_tenant_email;

    IF v_buyer_tenant_id IS NULL THEN
        RAISE EXCEPTION 'Buyer/Tenant client with email "%" not found.', p_buyer_tenant_email;
    END IF;

    SELECT client_id INTO v_seller_landlord_id
    FROM real_estate_agency.clients
    WHERE email = p_seller_landlord_email;

    IF v_seller_landlord_id IS NULL THEN
        RAISE EXCEPTION 'Seller/Landlord client with email "%" not found.', p_seller_landlord_email;
    END IF;

    -- Insert transaction (idempotency check via transaction_code)
    IF EXISTS (
        SELECT 1 FROM real_estate_agency.transactions
        WHERE transaction_code = p_transaction_code
    ) THEN
        RAISE NOTICE 'Transaction "%" already exists; skipping duplicate insert.', p_transaction_code;
        RETURN;
    END IF;

    INSERT INTO real_estate_agency.transactions (
        transaction_code, property_id, agent_id,
        buyer_tenant_id, seller_landlord_id,
        transaction_type, transaction_date, deal_price,
        commission_rate, payment_method, notes
    )
    VALUES (
        p_transaction_code, v_property_id, v_agent_id,
        v_buyer_tenant_id, v_seller_landlord_id,
        p_transaction_type, p_transaction_date, p_deal_price,
        p_commission_rate, p_payment_method, p_notes
    )
    RETURNING transaction_id, commission_amount
    INTO v_transaction_id, v_commission_amt;

    -- Update property listing status accordingly
    v_new_status := CASE WHEN p_transaction_type = 'Sale' THEN 'Sold' ELSE 'Rented' END;
    UPDATE real_estate_agency.properties
    SET listing_status = v_new_status
    WHERE property_id = v_property_id;

    -- Automatically log the earned commission in financial_records
    INSERT INTO real_estate_agency.financial_records (
        record_code, transaction_id, agent_id,
        record_type, category, record_date, amount, description
    )
    VALUES (
        'FIN-' || p_transaction_code, v_transaction_id, v_agent_id,
        'Commission',
        CASE WHEN p_transaction_type = 'Sale' THEN 'Sale Commission' ELSE 'Leasing Commission' END,
        p_transaction_date, v_commission_amt,
        format('Auto-logged commission for %s (%s)', p_transaction_code, p_cadastral_number)
    )
    ON CONFLICT (record_code) DO NOTHING;

    RAISE NOTICE 'Transaction "%" successfully inserted (deal price: %, commission: %, property status -> %).',
        p_transaction_code, p_deal_price, v_commission_amt, v_new_status;
END;
$$;

COMMENT ON FUNCTION real_estate_agency.fn_add_transaction(VARCHAR, VARCHAR, VARCHAR, VARCHAR, VARCHAR, VARCHAR, NUMERIC, NUMERIC, DATE, VARCHAR, TEXT) IS
    'Adds a new transaction using natural keys, updates property status, logs commission, and confirms insertion.';


/* SECTION 7: ANALYTICS VIEW FOR THE MOST RECENTLY ADDED QUARTER
   - Dynamically determines the latest quarter from transactions.transaction_date
     (zero hardcoded dates).
   - Pre-aggregates financial_records and market_snapshots in CTEs to guarantee
     zero duplicate rows or fan-out inflation.
   - Excludes all surrogate keys (*_id).*/
CREATE OR REPLACE VIEW real_estate_agency.vw_latest_quarter_analytics AS
WITH latest_quarter AS (
    SELECT DATE_TRUNC('quarter', MAX(transaction_date))::DATE AS quarter_start,
           (DATE_TRUNC('quarter', MAX(transaction_date)) + INTERVAL '3 months' - INTERVAL '1 day')::DATE AS quarter_end
    FROM real_estate_agency.transactions
),
txn_financials AS (
    -- Pre-aggregate transaction-linked financial impact to prevent join fan-out
    SELECT
        fr.transaction_id,
        SUM(fr.signed_amount) AS net_financial_impact
    FROM real_estate_agency.financial_records fr
    WHERE fr.transaction_id IS NOT NULL
    GROUP BY fr.transaction_id
),
latest_market AS (
    -- Most recent market snapshot per neighborhood AND property type up to the latest quarter
    SELECT DISTINCT ON (ms.neighborhood_id, ms.property_type)
        ms.neighborhood_id,
        ms.property_type,
        ms.avg_price_per_sqm    AS market_avg_price_per_sqm,
        ms.avg_days_on_market   AS market_avg_days_on_market,
        ms.yoy_price_change_pct AS market_yoy_change_pct
    FROM real_estate_agency.market_snapshots ms
    CROSS JOIN latest_quarter lq
    WHERE ms.snapshot_date <= lq.quarter_end
    ORDER BY ms.neighborhood_id, ms.property_type, ms.snapshot_date DESC
)
SELECT
    TO_CHAR(lq.quarter_start, 'YYYY-"Q"Q')                    AS analytics_quarter,
    n.neighborhood_name,
    n.city,
    n.district,
    p.property_type,
    t.transaction_type,
    COUNT(DISTINCT t.transaction_code)                        AS total_transactions,
    COUNT(DISTINCT a.license_number)                          AS active_agents_count,
    ROUND(SUM(t.deal_price), 2)                               AS total_deal_volume,
    ROUND(AVG(t.deal_price), 2)                               AS avg_deal_price,
    ROUND(SUM(t.commission_amount), 2)                        AS total_commission_earned,
    ROUND(AVG(t.deal_price / NULLIF(p.area_sqm, 0)), 2)       AS realized_avg_price_per_sqm,
    ROUND(COALESCE(SUM(tf.net_financial_impact), 0), 2)       AS net_deal_profit_impact,
    lm.market_avg_price_per_sqm,
    lm.market_avg_days_on_market,
    lm.market_yoy_change_pct
FROM real_estate_agency.transactions t
CROSS JOIN latest_quarter lq
JOIN real_estate_agency.properties p     ON p.property_id     = t.property_id
JOIN real_estate_agency.neighborhoods n  ON n.neighborhood_id = p.neighborhood_id
JOIN real_estate_agency.agents a         ON a.agent_id        = t.agent_id
LEFT JOIN txn_financials tf              ON tf.transaction_id = t.transaction_id
LEFT JOIN latest_market lm               ON lm.neighborhood_id = n.neighborhood_id
                                        AND lm.property_type   = p.property_type
WHERE t.transaction_date BETWEEN lq.quarter_start AND lq.quarter_end
GROUP BY
    lq.quarter_start,
    n.neighborhood_name,
    n.city,
    n.district,
    p.property_type,
    t.transaction_type,
    lm.market_avg_price_per_sqm,
    lm.market_avg_days_on_market,
    lm.market_yoy_change_pct
ORDER BY total_deal_volume DESC, n.neighborhood_name;

COMMENT ON VIEW real_estate_agency.vw_latest_quarter_analytics IS
    'Quarterly executive analytics for the most recently added quarter; excludes surrogate keys and duplicates.';


/*  SECTION 8: READ-ONLY MANAGER ROLE & SECURITY BEST PRACTICES
   - Least-privilege login role: NOSUPERUSER, NOCREATEDB, NOCREATEROLE,
     NOINHERIT, NOREPLICATION, connection cap, and statement timeout.
   - Grants SELECT on all current and future tables/views in the domain schema.
   - Password should be rotated immediately or injected via a secrets manager. */
DO $$
BEGIN
    -- Read-only login role (no plaintext password stored in version control).
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'agency_manager') THEN
        CREATE ROLE agency_manager
            LOGIN
            NOSUPERUSER
            NOCREATEDB
            NOCREATEROLE
            NOINHERIT
            NOREPLICATION
            CONNECTION LIMIT 10;
    END IF;
END $$;

-- Protect against runaway analytical queries from reporting sessions
ALTER ROLE agency_manager SET statement_timeout = '30s';
ALTER ROLE agency_manager SET search_path TO real_estate_agency;

-- Apply principle of least privilege: revoke broad defaults, grant read-only access
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
REVOKE ALL ON SCHEMA real_estate_agency FROM agency_manager;
REVOKE ALL ON ALL TABLES IN SCHEMA real_estate_agency FROM agency_manager;

DO $$
BEGIN
    EXECUTE format('GRANT CONNECT ON DATABASE %I TO agency_manager', current_database());
END $$;

GRANT USAGE  ON SCHEMA real_estate_agency TO agency_manager;
GRANT SELECT ON ALL TABLES IN SCHEMA real_estate_agency TO agency_manager;

-- Ensure future tables and views created in this schema are also readable by agency_manager
ALTER DEFAULT PRIVILEGES IN SCHEMA real_estate_agency
    GRANT SELECT ON TABLES TO agency_manager;
