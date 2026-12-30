-- Raw layer: every column is text and matches the FDA file order exactly.
-- Cleaning and typing happen in later layers.
CREATE SCHEMA IF NOT EXISTS raw;

CREATE TABLE IF NOT EXISTS raw.demo (
    primaryid text, caseid text, caseversion text, i_f_code text, event_dt text,
    mfr_dt text, init_fda_dt text, fda_dt text, rept_cod text, auth_num text,
    mfr_num text, mfr_sndr text, lit_ref text, age text, age_cod text,
    age_grp text, sex text, e_sub text, wt text, wt_cod text, rept_dt text,
    to_mfr text, occp_cod text, reporter_country text, occr_country text,
    source_quarter text NOT NULL
);

CREATE TABLE IF NOT EXISTS raw.drug (
    primaryid text, caseid text, drug_seq text, role_cod text, drugname text,
    prod_ai text, val_vbm text, route text, dose_vbm text, cum_dose_chr text,
    cum_dose_unit text, dechal text, rechal text, lot_num text, exp_dt text,
    nda_num text, dose_amt text, dose_unit text, dose_form text, dose_freq text,
    source_quarter text NOT NULL
);

CREATE TABLE IF NOT EXISTS raw.reac (
    primaryid text, caseid text, pt text, drug_rec_act text,
    source_quarter text NOT NULL
);

CREATE TABLE IF NOT EXISTS raw.outc (
    primaryid text, caseid text, outc_cod text,
    source_quarter text NOT NULL
);

CREATE TABLE IF NOT EXISTS raw.rpsr (
    primaryid text, caseid text, rpsr_cod text,
    source_quarter text NOT NULL
);

CREATE TABLE IF NOT EXISTS raw.ther (
    primaryid text, caseid text, dsg_drug_seq text, start_dt text, end_dt text,
    dur text, dur_cod text,
    source_quarter text NOT NULL
);

CREATE TABLE IF NOT EXISTS raw.indi (
    primaryid text, caseid text, indi_drug_seq text, indi_pt text,
    source_quarter text NOT NULL
);

CREATE TABLE IF NOT EXISTS raw.deleted (
    caseid text,
    source_quarter text NOT NULL
);
