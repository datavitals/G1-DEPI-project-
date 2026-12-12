USE HospitalReadmissionDB;
GO

DROP VIEW IF EXISTS dbo.vw_Admissions_Enriched;
GO

CREATE VIEW dbo.vw_Admissions_Enriched AS
WITH AdmissionsOrdered AS (
    SELECT
        a.subject_id,
        a.hadm_id,
        p.gender,
        p.age,
        CASE
            WHEN p.age < 40 THEN 'Under 40'
            WHEN p.age BETWEEN 40 AND 59 THEN '40-59'
            WHEN p.age BETWEEN 60 AND 74 THEN '60-74'
            ELSE '75+'
        END AS age_group,
        CAST(a.admittime AS DATETIME2) AS admittime_dt,
        CAST(a.dischtime AS DATETIME2) AS dischtime_dt,
        a.admission_type,
        a.admission_location,
        a.discharge_location,
        a.insurance,
        a.marital_status,
        a.race,
        a.hospital_expire_flag,
        CAST(
            DATEDIFF(MINUTE, CAST(a.admittime AS DATETIME2), CAST(a.dischtime AS DATETIME2)) / 1440.0
            AS DECIMAL(10,2)
        ) AS los_days,
        LEAD(CAST(a.admittime AS DATETIME2)) OVER (
            PARTITION BY a.subject_id
            ORDER BY CAST(a.admittime AS DATETIME2), a.hadm_id
        ) AS next_admittime_dt
    FROM [2_admissions] a
    JOIN [1_patients] p
        ON a.subject_id = p.subject_id
),
IcuDistinct AS (
    SELECT DISTINCT hadm_id
    FROM [7_icu_stays]
)
SELECT
    ao.subject_id,
    ao.hadm_id,
    ao.gender,
    ao.age,
    ao.age_group,
    ao.admittime_dt,
    ao.dischtime_dt,
    ao.admission_type,
    ao.admission_location,
    ao.discharge_location,
    ao.insurance,
    ao.marital_status,
    ao.race,
    ao.hospital_expire_flag,
    ao.los_days,
    CASE
        WHEN ao.next_admittime_dt IS NOT NULL
        THEN CAST(DATEDIFF(MINUTE, ao.dischtime_dt, ao.next_admittime_dt) / 1440.0 AS DECIMAL(10,2))
    END AS days_to_next_adm,
    CASE
        WHEN ao.hospital_expire_flag = 0
         AND ao.next_admittime_dt IS NOT NULL
         AND (DATEDIFF(MINUTE, ao.dischtime_dt, ao.next_admittime_dt) / 1440.0) BETWEEN 0 AND 30
        THEN 1 ELSE 0
    END AS readm_30d,
    CASE
        WHEN ao.hospital_expire_flag = 1 THEN 'Expired in Hospital'
        WHEN ao.next_admittime_dt IS NOT NULL
         AND (DATEDIFF(MINUTE, ao.dischtime_dt, ao.next_admittime_dt) / 1440.0) BETWEEN 0 AND 30
        THEN 'Readmitted (<= 30d)'
        ELSE 'Not Readmitted (<= 30d)'
    END AS readm_30d_status,
    CASE WHEN icu.hadm_id IS NOT NULL THEN 1 ELSE 0 END AS had_icu_flag,
    CASE WHEN icu.hadm_id IS NOT NULL THEN 'Had ICU Stay' ELSE 'No ICU Stay' END AS icu_status
FROM AdmissionsOrdered ao
LEFT JOIN IcuDistinct icu
    ON ao.hadm_id = icu.hadm_id;
