-- name: ListVitals :many
SELECT * FROM vital_signs WHERE assessment_id = $1 ORDER BY measurement_code ASC;

-- name: UpsertFHIRResource :one
INSERT INTO fhir_resources (encounter_id, assessment_id, resource_type, resource_key, mapping_version, resource_payload, status, created_by)
VALUES ($1, $2, $3, $4, $5, $6, 'prepared', $7)
ON CONFLICT (encounter_id, assessment_id, resource_key, mapping_version)
DO UPDATE SET resource_payload = EXCLUDED.resource_payload, updated_at = now()
RETURNING *;

-- name: ListFHIRResources :many
SELECT * FROM fhir_resources WHERE encounter_id = $1 ORDER BY created_at ASC, resource_type ASC;

-- name: GetFHIRResource :one
SELECT * FROM fhir_resources WHERE id = $1 AND encounter_id = $2;

-- name: UpdateFHIRResourceStatus :one
UPDATE fhir_resources
SET status = $3, remote_resource_id = COALESCE($4, remote_resource_id), updated_at = now()
WHERE id = $1 AND encounter_id = $2
RETURNING *;

-- name: CreateFHIROutbox :one
INSERT INTO fhir_outbox (encounter_id, fhir_resource_id, operation_key, status, created_by)
VALUES ($1, $2, $3, 'pending', $4)
ON CONFLICT (fhir_resource_id, operation_key) DO NOTHING
RETURNING *;

-- name: GetFHIROutboxByKey :one
SELECT * FROM fhir_outbox WHERE fhir_resource_id = $1 AND operation_key = $2;

-- name: ListFHIROutbox :many
SELECT * FROM fhir_outbox WHERE encounter_id = $1 ORDER BY created_at DESC;

-- name: ListFailedFHIROutbox :many
SELECT * FROM fhir_outbox WHERE encounter_id = $1 AND status = 'failed' ORDER BY created_at ASC;

-- name: MarkFHIROutboxProcessing :one
UPDATE fhir_outbox
SET status = 'processing', attempts = attempts + 1, updated_at = now()
WHERE id = $1 AND status IN ('pending', 'failed')
RETURNING *;

-- name: MarkFHIROutboxSubmitted :one
UPDATE fhir_outbox
SET status = 'submitted', remote_id = $2, last_error_code = NULL, submitted_at = now(), updated_at = now()
WHERE id = $1
RETURNING *;

-- name: MarkFHIROutboxFailed :one
UPDATE fhir_outbox
SET status = 'failed', last_error_code = $2, updated_at = now()
WHERE id = $1
RETURNING *;
