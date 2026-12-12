USE HospitalReadmissionDB;
GO

DROP VIEW IF EXISTS dbo.vw_ML_Readmission_Features;
GO

CREATE VIEW dbo.vw_ML_Readmission_Features AS
WITH AdmissionsOrdered AS (
    SELECT
        a.subject_id,
        a.hadm_id,
        p.gender,
        p.age,
        CAST(a.admittime AS DATETIME2) AS admittime_dt,
        CAST(a.dischtime AS DATETIME2) AS dischtime_dt,
        a.admission_type,
        a.discharge_location,
        a.insurance,
        a.hospital_expire_flag,
        -- مدة الإقامة في المستشفى بالأيام
        CAST(
            DATEDIFF(MINUTE, CAST(a.admittime AS DATETIME2), CAST(a.dischtime AS DATETIME2)) / 1440.0
            AS DECIMAL(10,2)
        ) AS los_days,
        -- عدد الزيارات السابقة لنفس المريض قبل الزيارة الحالية
        ROW_NUMBER() OVER (
            PARTITION BY a.subject_id
            ORDER BY CAST(a.admittime AS DATETIME2), a.hadm_id
        ) - 1 AS prev_admissions_cnt,
        -- موعد الدخول التالي لحساب إعادة الدخول خلال 30 يوماً
        LEAD(CAST(a.admittime AS DATETIME2)) OVER (
            PARTITION BY a.subject_id
            ORDER BY CAST(a.admittime AS DATETIME2), a.hadm_id
        ) AS next_admittime_dt
    FROM [2_admissions] a
    JOIN [1_patients] p
        ON a.subject_id = p.subject_id
),
IcuAgg AS (
    -- حساب إجمالي أيام العناية المركزة لكل زيارة من intime و outtime
    SELECT
        hadm_id,
        1 AS had_icu_flag,
        CAST(
            ISNULL(
                SUM(DATEDIFF(MINUTE, CAST(intime AS DATETIME2), CAST(outtime AS DATETIME2)) / 1440.0),
                0
            ) AS DECIMAL(10,2)
        ) AS icu_los_days
    FROM [7_icu_stays]
    GROUP BY hadm_id
),
DrgAgg AS (
    -- أعلى درجة خطورة ووفيات مسجلة في الزيارة
    SELECT
        hadm_id,
        MAX(TRY_CAST(drg_severity AS INT)) AS max_drg_severity,
        MAX(TRY_CAST(drg_mortality AS INT)) AS max_drg_mortality
    FROM [6_drg_severity]
    GROUP BY hadm_id
),
DiagAgg AS (
    -- عدد التشخيصات ووجود تشخيصات بارزة مرتبطة بإعادة الدخول
    SELECT
        hadm_id,
        COUNT(*) AS diagnoses_cnt,
        MAX(CASE WHEN icd_code = 'N179' THEN 1 ELSE 0 END) AS has_acute_kidney_flag,
        MAX(CASE WHEN icd_code = 'F329' THEN 1 ELSE 0 END) AS has_depression_flag
    FROM [3_diagnoses]
    GROUP BY hadm_id
),
LabsAgg AS (
    -- إجمالي التحاليل وعدد التحاليل غير الطبيعية في الزيارة
    SELECT
        hadm_id,
        COUNT(*) AS labs_total_cnt,
        SUM(CASE WHEN flag = 'abnormal' THEN 1 ELSE 0 END) AS abnormal_labs_cnt
    FROM [4_labs]
    GROUP BY hadm_id
)
SELECT
    ao.subject_id,
    ao.hadm_id,
    ao.gender,
    ao.age,
    ao.admission_type,
    ao.discharge_location,
    ao.insurance,
    ao.los_days,
    ao.prev_admissions_cnt,
    ISNULL(icu.had_icu_flag, 0) AS had_icu_flag,
    ISNULL(icu.icu_los_days, 0.00) AS icu_los_days,
    ISNULL(drg.max_drg_severity, 0) AS max_drg_severity,
    ISNULL(drg.max_drg_mortality, 0) AS max_drg_mortality,
    ISNULL(dg.diagnoses_cnt, 0) AS diagnoses_cnt,
    ISNULL(dg.has_acute_kidney_flag, 0) AS has_acute_kidney_flag,
    ISNULL(dg.has_depression_flag, 0) AS has_depression_flag,
    ISNULL(lb.labs_total_cnt, 0) AS labs_total_cnt,
    ISNULL(lb.abnormal_labs_cnt, 0) AS abnormal_labs_cnt,
    -- المتغير الهدف (Target): 1 لو رجع خلال 30 يوم، 0 لو لأ
    CASE
        WHEN ao.next_admittime_dt IS NOT NULL
         AND (DATEDIFF(MINUTE, ao.dischtime_dt, ao.next_admittime_dt) / 1440.0) BETWEEN 0 AND 30
        THEN 1 ELSE 0
    END AS readm_30d
FROM AdmissionsOrdered ao
LEFT JOIN IcuAgg icu
    ON ao.hadm_id = icu.hadm_id
LEFT JOIN DrgAgg drg
    ON ao.hadm_id = drg.hadm_id
LEFT JOIN DiagAgg dg
    ON ao.hadm_id = dg.hadm_id
LEFT JOIN LabsAgg lb
    ON ao.hadm_id = lb.hadm_id
-- استبعاد حالات الوفاة داخل المستشفى لأنها لا تدخل ضمن حساب إعادة الدخول
WHERE ao.hospital_expire_flag = 0;

SELECT TOP 20 *
FROM dbo.vw_ML_Readmission_Features
ORDER BY subject_id, hadm_id;