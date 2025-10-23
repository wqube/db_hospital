-- Создание базы данных
CREATE DATABASE hospital_db;

-- Таблица больниц
CREATE TABLE hospitals (
    hospital_code SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    inn VARCHAR(12) UNIQUE NOT NULL CHECK (LENGTH(inn) = 10 OR LENGTH(inn) = 12),
    address VARCHAR(200) NOT NULL,
    phone VARCHAR(20),
    email VARCHAR(100),
    created_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Таблица должностей
CREATE TABLE positions (
    position_code SERIAL PRIMARY KEY,
    position_name VARCHAR(100) UNIQUE NOT NULL,
    salary_range VARCHAR(50),
    requirements TEXT,
    created_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Таблица отделений
CREATE TABLE departments (
    hospital_code INTEGER NOT NULL,
    department_code INTEGER NOT NULL,
    department_name VARCHAR(100) NOT NULL,
    head_doctor_inn VARCHAR(12),
    phone VARCHAR(20),
    bed_count INTEGER CHECK (bed_count >= 0),
    created_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (hospital_code, department_code),
    FOREIGN KEY (hospital_code) REFERENCES hospitals(hospital_code) ON DELETE CASCADE
);

-- Таблица врачей
CREATE TABLE doctors (
    hospital_code INTEGER NOT NULL,
    department_code INTEGER NOT NULL,
    doctor_inn VARCHAR(12) NOT NULL,
    full_name VARCHAR(150) NOT NULL,
    position_code INTEGER NOT NULL,
    specialization VARCHAR(100),
    hire_date DATE DEFAULT CURRENT_DATE,
    status VARCHAR(20) DEFAULT 'active' CHECK (status IN ('active', 'vacation', 'sick_leave', 'inactive')),
    created_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (hospital_code, department_code, doctor_inn),
    FOREIGN KEY (hospital_code, department_code) REFERENCES departments(hospital_code, department_code) ON DELETE CASCADE,
    FOREIGN KEY (position_code) REFERENCES positions(position_code)
);

-- Таблица диагнозов
CREATE TABLE diagnoses (
    diagnosis_code SERIAL PRIMARY KEY,
    diagnosis_name VARCHAR(200) UNIQUE NOT NULL,
    treatment_methodology TEXT,
    average_treatment_days INTEGER CHECK (average_treatment_days > 0),
    severity_level VARCHAR(20) CHECK (severity_level IN ('low', 'medium', 'high', 'critical')),
    created_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Таблица пациентов
CREATE TABLE patients (
    patient_id SERIAL PRIMARY KEY,
    hospital_code INTEGER NOT NULL,
    department_code INTEGER NOT NULL,
    doctor_inn VARCHAR(12) NOT NULL,
    diagnosis_code INTEGER NOT NULL,
    admission_date DATE NOT NULL,
    discharge_date DATE CHECK (discharge_date IS NULL OR discharge_date >= admission_date),
    diagnosis_date DATE NOT NULL CHECK (diagnosis_date >= admission_date),
    patient_full_name VARCHAR(150) NOT NULL,
    patient_inn VARCHAR(12) UNIQUE,
    discharge_condition VARCHAR(50) CHECK (discharge_condition IN ('improved', 'recovered', 'unchanged', 'worsened', 'deceased')),
    room_number VARCHAR(10),
    created_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (hospital_code, department_code, doctor_inn) REFERENCES doctors(hospital_code, department_code, doctor_inn),
    FOREIGN KEY (diagnosis_code) REFERENCES diagnoses(diagnosis_code)
);

-- Создание индексов
CREATE INDEX idx_doctors_name ON doctors(full_name);
CREATE INDEX idx_patients_admission_date ON patients(admission_date);
CREATE INDEX idx_patients_discharge_date ON patients(discharge_date);
CREATE INDEX idx_patients_name ON patients(patient_full_name);
CREATE INDEX idx_doctors_status ON doctors(status);
CREATE INDEX idx_departments_hospital ON departments(hospital_code);

-- Проекции (VIEW)

-- VIEW по одной таблице: активные врачи
CREATE VIEW active_doctors AS
SELECT d.doctor_inn, d.full_name, d.specialization, p.position_name
FROM doctors d
JOIN positions p ON d.position_code = p.position_code
WHERE d.status = 'active';

-- VIEW по нескольким таблицам: информация о пациентах
CREATE VIEW patient_info AS
SELECT 
    p.patient_id,
    p.patient_full_name,
    p.admission_date,
    p.discharge_date,
    p.discharge_condition,
    dg.diagnosis_name,
    doc.full_name as doctor_name,
    dep.department_name,
    h.name as hospital_name
FROM patients p
JOIN diagnoses dg ON p.diagnosis_code = dg.diagnosis_code
JOIN doctors doc ON p.doctor_inn = doc.doctor_inn 
    AND p.hospital_code = doc.hospital_code 
    AND p.department_code = doc.department_code
JOIN departments dep ON p.hospital_code = dep.hospital_code 
    AND p.department_code = dep.department_code
JOIN hospitals h ON p.hospital_code = h.hospital_code;

-- VIEW с GROUP BY и HAVING: статистика по отделениям
CREATE VIEW department_stats AS
SELECT 
    h.name as hospital_name,
    dep.department_name,
    COUNT(DISTINCT doc.doctor_inn) as doctor_count,
    COUNT(p.patient_id) as current_patients,
    AVG(CASE WHEN p.discharge_date IS NOT NULL THEN 
        (p.discharge_date - p.admission_date) END) as avg_treatment_days
FROM departments dep
JOIN hospitals h ON dep.hospital_code = h.hospital_code
LEFT JOIN doctors doc ON dep.hospital_code = doc.hospital_code 
    AND dep.department_code = doc.department_code
LEFT JOIN patients p ON dep.hospital_code = p.hospital_code 
    AND dep.department_code = p.department_code 
    AND p.discharge_date IS NULL
GROUP BY h.hospital_code, h.name, dep.department_code, dep.department_name
HAVING COUNT(DISTINCT doc.doctor_inn) > 0;

-- Триггеры

-- Триггер для автоматического обновления даты выписки
CREATE OR REPLACE FUNCTION update_discharge_condition()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.discharge_date IS NOT NULL AND OLD.discharge_date IS NULL THEN
        IF NEW.discharge_condition IS NULL THEN
            NEW.discharge_condition = 'improved';
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trigger_update_discharge
    BEFORE UPDATE ON patients
    FOR EACH ROW
    EXECUTE FUNCTION update_discharge_condition();

-- Триггер для проверки доступности врача
CREATE OR REPLACE FUNCTION check_doctor_availability()
RETURNS TRIGGER AS $$
DECLARE
    doctor_status VARCHAR;
BEGIN
    SELECT status INTO doctor_status 
    FROM doctors 
    WHERE hospital_code = NEW.hospital_code 
    AND department_code = NEW.department_code 
    AND doctor_inn = NEW.doctor_inn;
    
    IF doctor_status != 'active' THEN
        RAISE EXCEPTION 'Врач не доступен для приема пациентов';
    END IF;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trigger_check_doctor
    BEFORE INSERT ON patients
    FOR EACH ROW
    EXECUTE FUNCTION check_doctor_availability();


select * from hospitals;











