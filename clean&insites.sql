CREATE DATABASE HospitalReadmissionDB;

USE HospitalReadmissionDB;

SELECT '1_patients' AS table_name, COUNT(*) AS row_count FROM [1_patients]
UNION ALL SELECT '2_admissions', COUNT(*) FROM [2_admissions]
UNION ALL SELECT '3_diagnoses', COUNT(*) FROM [3_diagnoses]
UNION ALL SELECT '4_labs', COUNT(*) FROM [4_labs]
UNION ALL SELECT '5_prescriptions', COUNT(*) FROM [5_prescriptions]
UNION ALL SELECT '6_drg_severity', COUNT(*) FROM [6_drg_severity]
UNION ALL SELECT '7_icu_stays', COUNT(*) FROM [7_icu_stays]
UNION ALL SELECT '8_services', COUNT(*) FROM [8_services];

-- 1. تنظيف جدول المرضى [1_patients]
UPDATE [1_patients]
SET gender = LTRIM(RTRIM(gender));

-- فحص جدول المرضى بعد التنظيف
SELECT
    COUNT(*) AS total_patients,
    COUNT(DISTINCT subject_id) AS unique_subjects,
    MIN(age) AS min_age,
    MAX(age) AS max_age,
    SUM(CASE WHEN gender NOT IN ('M', 'F') OR gender IS NULL THEN 1 ELSE 0 END) AS invalid_gender_cnt
FROM [1_patients];


-- 2. تنظيف جدول الزيارات [2_admissions]
UPDATE [2_admissions]
SET
    admission_type     = LTRIM(RTRIM(admission_type)),
    admission_location = LTRIM(RTRIM(admission_location)),
    discharge_location = LTRIM(RTRIM(discharge_location)),
    insurance          = LTRIM(RTRIM(insurance)),
    marital_status     = LTRIM(RTRIM(marital_status)),
    race               = LTRIM(RTRIM(race));

-- فحص جدول الزيارات بعد التنظيف
SELECT
    COUNT(*) AS total_admissions,
    COUNT(DISTINCT hadm_id) AS unique_hadm,
    SUM(CASE WHEN TRY_CAST(admittime AS DATETIME2) IS NULL THEN 1 ELSE 0 END) AS bad_admittime,
    SUM(CASE WHEN TRY_CAST(dischtime AS DATETIME2) IS NULL THEN 1 ELSE 0 END) AS bad_dischtime,
    SUM(CASE WHEN TRY_CAST(dischtime AS DATETIME2) < TRY_CAST(admittime AS DATETIME2) THEN 1 ELSE 0 END) AS disch_before_adm
FROM [2_admissions];

-- 3. تنظيف وفحص جدول التشخيصات [3_diagnoses]
UPDATE [3_diagnoses]
SET
    icd_code       = LTRIM(RTRIM(icd_code)),
    diagnosis_name = LTRIM(RTRIM(diagnosis_name));

SELECT
    COUNT(*) AS total_diagnoses,
    SUM(CASE WHEN d.icd_code IS NULL OR LTRIM(RTRIM(d.icd_code)) = '' THEN 1 ELSE 0 END) AS missing_icd_code,
    SUM(CASE WHEN d.diagnosis_name IS NULL OR LTRIM(RTRIM(d.diagnosis_name)) = '' THEN 1 ELSE 0 END) AS missing_diag_name,
    SUM(CASE WHEN a.hadm_id IS NULL THEN 1 ELSE 0 END) AS orphan_hadm_cnt
FROM [3_diagnoses] d
LEFT JOIN [2_admissions] a
    ON d.hadm_id = a.hadm_id;

-- 4. تنظيف وفحص جدول التحاليل [4_labs]
UPDATE [4_labs]
SET
    valueuom = CASE
                 WHEN valueuom IS NULL OR LTRIM(RTRIM(valueuom)) = '' THEN 'Unknown'
                 ELSE LTRIM(RTRIM(valueuom))
               END,
    flag     = LOWER(LTRIM(RTRIM(flag))),
    lab_name = LTRIM(RTRIM(lab_name)),
    category = LTRIM(RTRIM(category));
SELECT
    COUNT(*) AS total_labs,
    SUM(CASE WHEN l.valuenum IS NULL THEN 1 ELSE 0 END) AS null_valuenum_cnt,
    SUM(CASE WHEN l.valueuom = 'Unknown' THEN 1 ELSE 0 END) AS unknown_valueuom_cnt,
    SUM(CASE WHEN l.flag NOT IN ('normal', 'abnormal') OR l.flag IS NULL THEN 1 ELSE 0 END) AS unexpected_flag_cnt,
    SUM(CASE WHEN a.hadm_id IS NULL THEN 1 ELSE 0 END) AS orphan_hadm_cnt
FROM [4_labs] l
LEFT JOIN [2_admissions] a
    ON l.hadm_id = a.hadm_id;


    -- 5. تنظيف وفحص جدول الأدوية [5_prescriptions]
UPDATE [5_prescriptions]
SET
    drug_type = LTRIM(RTRIM(drug_type)),
    drug      = LTRIM(RTRIM(drug)),
    route     = CASE
                  WHEN route IS NULL OR LTRIM(RTRIM(route)) = '' THEN 'Unknown'
                  ELSE LTRIM(RTRIM(route))
                END;

SELECT
    COUNT(*) AS total_prescriptions,
    SUM(CASE WHEN p.drug IS NULL OR p.drug = '' THEN 1 ELSE 0 END) AS missing_drug_cnt,
    SUM(CASE WHEN p.route = 'Unknown' THEN 1 ELSE 0 END) AS unknown_route_cnt,
    SUM(CASE WHEN a.hadm_id IS NULL THEN 1 ELSE 0 END) AS orphan_hadm_cnt
FROM [5_prescriptions] p
LEFT JOIN [2_admissions] a
    ON p.hadm_id = a.hadm_id;

-- 6. تنظيف وفحص جدول خطورة الحالة [6_drg_severity]
UPDATE [6_drg_severity]
SET
    drg_type    = LTRIM(RTRIM(drg_type)),
    description = LTRIM(RTRIM(description));

SELECT
    COUNT(*) AS total_drg,
    SUM(CASE WHEN g.drg_severity IS NULL THEN 1 ELSE 0 END) AS null_severity_cnt,
    SUM(CASE WHEN g.drg_mortality IS NULL THEN 1 ELSE 0 END) AS null_mortality_cnt,
    SUM(CASE WHEN a.hadm_id IS NULL THEN 1 ELSE 0 END) AS orphan_hadm_cnt
FROM [6_drg_severity] g
LEFT JOIN [2_admissions] a
    ON g.hadm_id = a.hadm_id;


    -- 7. تنظيف وفحص جدول العناية المركزة [7_icu_stays]
UPDATE [7_icu_stays]
SET
    first_careunit = LTRIM(RTRIM(first_careunit));

SELECT
    COUNT(*) AS total_icu_stays,
    SUM(CASE WHEN i.first_careunit IS NULL OR i.first_careunit = '' THEN 1 ELSE 0 END) AS missing_careunit_cnt,
    SUM(CASE WHEN i.icu_length_of_stay_days IS NULL OR i.icu_length_of_stay_days < 0 THEN 1 ELSE 0 END) AS bad_icu_los_cnt,
    SUM(CASE WHEN TRY_CAST(i.outtime AS DATETIME2) < TRY_CAST(i.intime AS DATETIME2) THEN 1 ELSE 0 END) AS out_before_in_cnt,
    SUM(CASE WHEN a.hadm_id IS NULL THEN 1 ELSE 0 END) AS orphan_hadm_cnt
FROM [7_icu_stays] i
LEFT JOIN [2_admissions] a
    ON i.hadm_id = a.hadm_id;

-- 8. تنظيف وفحص جدول الأقسام الطبية [8_services]
UPDATE [8_services]
SET
    department = LTRIM(RTRIM(department));

SELECT
    COUNT(*) AS total_services,
    SUM(CASE WHEN s.department IS NULL OR s.department = '' THEN 1 ELSE 0 END) AS missing_dept_cnt,
    SUM(CASE WHEN TRY_CAST(s.transfertime AS DATETIME2) IS NULL THEN 1 ELSE 0 END) AS bad_transfertime_cnt,
    SUM(CASE WHEN a.hadm_id IS NULL THEN 1 ELSE 0 END) AS orphan_hadm_cnt
FROM [8_services] s
LEFT JOIN [2_admissions] a
    ON s.hadm_id = a.hadm_id;



    -- 1. ضبط PRIMARY KEY على [1_patients].subject_id
ALTER TABLE [1_patients] ALTER COLUMN subject_id INT NOT NULL;
ALTER TABLE [1_patients] ADD CONSTRAINT PK_patients PRIMARY KEY (subject_id);

-- 2. ضبط PRIMARY KEY على [2_admissions].hadm_id وربط subject_id بـ [1_patients]
ALTER TABLE [2_admissions] ALTER COLUMN hadm_id INT NOT NULL;
ALTER TABLE [2_admissions] ALTER COLUMN subject_id INT NOT NULL;
ALTER TABLE [2_admissions] ADD CONSTRAINT PK_admissions PRIMARY KEY (hadm_id);

ALTER TABLE [2_admissions]
ADD CONSTRAINT FK_admissions_patients
FOREIGN KEY (subject_id) REFERENCES [1_patients](subject_id);

-- 3. ربط الجداول الفرعية بـ [2_admissions].hadm_id
ALTER TABLE [3_diagnoses] ALTER COLUMN hadm_id INT NOT NULL;
ALTER TABLE [3_diagnoses]
ADD CONSTRAINT FK_diagnoses_admissions
FOREIGN KEY (hadm_id) REFERENCES [2_admissions](hadm_id);

ALTER TABLE [4_labs] ALTER COLUMN hadm_id INT NOT NULL;
ALTER TABLE [4_labs]
ADD CONSTRAINT FK_labs_admissions
FOREIGN KEY (hadm_id) REFERENCES [2_admissions](hadm_id);

ALTER TABLE [5_prescriptions] ALTER COLUMN hadm_id INT NOT NULL;
ALTER TABLE [5_prescriptions]
ADD CONSTRAINT FK_prescriptions_admissions
FOREIGN KEY (hadm_id) REFERENCES [2_admissions](hadm_id);

ALTER TABLE [6_drg_severity] ALTER COLUMN hadm_id INT NOT NULL;
ALTER TABLE [6_drg_severity]
ADD CONSTRAINT FK_drg_admissions
FOREIGN KEY (hadm_id) REFERENCES [2_admissions](hadm_id);

ALTER TABLE [7_icu_stays] ALTER COLUMN hadm_id INT NOT NULL;
ALTER TABLE [7_icu_stays]
ADD CONSTRAINT FK_icu_admissions
FOREIGN KEY (hadm_id) REFERENCES [2_admissions](hadm_id);

ALTER TABLE [8_services] ALTER COLUMN hadm_id INT NOT NULL;
ALTER TABLE [8_services]
ADD CONSTRAINT FK_services_admissions
FOREIGN KEY (hadm_id) REFERENCES [2_admissions](hadm_id);




-- لو الجدول المؤقت موجود مسبقاً، نحذفه عشان نبدأ على نضافة
DROP TABLE IF EXISTS #Admissions30d;

-- بنحسب لكل زيارة موعد الدخول اللي بعدها لنفس المريض، وهل رجع خلال 0-30 يوم أم لا
WITH NextVisit AS (
    SELECT
        subject_id,
        hadm_id,
        discharge_location,
        hospital_expire_flag,
        CAST(admittime AS DATETIME2) AS adm_dt,
        CAST(dischtime AS DATETIME2) AS disch_dt,
        -- نجيب دخول الزيارة التالية لنفس المريض مرتباً بالوقت
        LEAD(CAST(admittime AS DATETIME2)) OVER (
            PARTITION BY subject_id
            ORDER BY CAST(admittime AS DATETIME2), hadm_id
        ) AS next_adm_dt
    FROM [2_admissions]
)
SELECT
    subject_id,
    hadm_id,
    discharge_location,
    hospital_expire_flag,
    -- نعلم بـ 1 لو المريض خرج حياً (0) وعاد خلال 0 إلى 30 يوماً
    CASE
        WHEN hospital_expire_flag = 0
         AND next_adm_dt IS NOT NULL
         AND (DATEDIFF(MINUTE, disch_dt, next_adm_dt) / 1440.0) BETWEEN 0 AND 30
        THEN 1 ELSE 0
    END AS readm_30d
INTO #Admissions30d
FROM NextVisit;


-- مقارنة عدد مرات الخروج الحية ونسبة إعادة الدخول خلال 30 يوماً لكل وجهة خروج
SELECT
    discharge_location,
    COUNT(*) AS discharges_cnt,
    SUM(readm_30d) AS readm_30d_cnt,
    -- تحويل المتوسط إلى نسبة مئوية مقربة لرقمين عشريين
    CAST(AVG(CAST(readm_30d AS FLOAT)) * 100 AS DECIMAL(5,2)) AS readm_30d_pct
FROM #Admissions30d
WHERE hospital_expire_flag = 0 -- نستبعد حالات الوفاة داخل المستشفى
GROUP BY discharge_location
ORDER BY readm_30d_pct DESC, readm_30d_cnt DESC;


-- نجمع الزيارات الفريدة التي تضمنت إقامة في العناية المركزة لتجنب تكرار الصفوف
WITH IcuAdmissions AS (
    SELECT DISTINCT hadm_id
    FROM [7_icu_stays]
)
SELECT
    CASE
        WHEN i.hadm_id IS NOT NULL THEN 'Had ICU Stay'
        ELSE 'No ICU Stay'
    END AS icu_status,
    COUNT(*) AS discharges_cnt,
    SUM(a.readm_30d) AS readm_30d_cnt,
    CAST(AVG(CAST(a.readm_30d AS FLOAT)) * 100 AS DECIMAL(5,2)) AS readm_30d_pct
FROM #Admissions30d a
LEFT JOIN IcuAdmissions i
    ON a.hadm_id = i.hadm_id
WHERE a.hospital_expire_flag = 0
GROUP BY
    CASE
        WHEN i.hadm_id IS NOT NULL THEN 'Had ICU Stay'
        ELSE 'No ICU Stay'
    END
ORDER BY readm_30d_pct DESC;



-- نربط التشخيصات بالزيارات التي حدث فيها إعادة دخول خلال 30 يوماً فقط
SELECT TOP 10
    d.icd_code,
    d.diagnosis_name,
    COUNT(*) AS readm_30d_diag_cnt,
    COUNT(DISTINCT d.hadm_id) AS readm_30d_admissions_cnt
FROM [3_diagnoses] d
JOIN #Admissions30d a
    ON d.hadm_id = a.hadm_id
WHERE a.readm_30d = 1
GROUP BY d.icd_code, d.diagnosis_name
ORDER BY readm_30d_admissions_cnt DESC, readm_30d_diag_cnt DESC;


-- نعرض أكثر التحاليل المسجلة كـ abnormal في الزيارات التي انتهت بإعادة دخول خلال 30 يوماً
SELECT TOP 10
    l.lab_name,
    l.category,
    COUNT(*) AS abnormal_cnt,
    COUNT(DISTINCT l.hadm_id) AS admissions_cnt
FROM [4_labs] l
JOIN #Admissions30d a
    ON l.hadm_id = a.hadm_id
WHERE a.readm_30d = 1
  AND l.flag = 'abnormal'
GROUP BY l.lab_name, l.category
ORDER BY abnormal_cnt DESC, admissions_cnt DESC;





