-- +goose Up
CREATE TABLE fhir_resources (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 encounter_id uuid NOT NULL REFERENCES encounters(id),
 assessment_id uuid NOT NULL,
 resource_type text NOT NULL CHECK(resource_type IN ('Encounter','Observation')),
 resource_key text NOT NULL,
 mapping_version text NOT NULL DEFAULT 'satusehat_r4_v1',
 resource_payload jsonb NOT NULL,
 remote_resource_id text,
 status text NOT NULL DEFAULT 'prepared' CHECK(status IN ('prepared','submitted','failed')),
 created_by uuid NOT NULL REFERENCES users(id),
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 FOREIGN KEY(assessment_id,encounter_id) REFERENCES clinical_assessments(id,encounter_id),
 UNIQUE(encounter_id,assessment_id,resource_key,mapping_version)
);
CREATE INDEX fhir_resources_encounter_idx ON fhir_resources(encounter_id,created_at);

CREATE TABLE fhir_outbox (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 encounter_id uuid NOT NULL REFERENCES encounters(id),
 fhir_resource_id uuid NOT NULL REFERENCES fhir_resources(id),
 operation_key uuid NOT NULL,
 status text NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','processing','submitted','failed')),
 attempts integer NOT NULL DEFAULT 0,
 last_error_code text,
 remote_id text,
 created_by uuid NOT NULL REFERENCES users(id),
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 submitted_at timestamptz,
 UNIQUE(fhir_resource_id,operation_key)
);
CREATE INDEX fhir_outbox_encounter_idx ON fhir_outbox(encounter_id,status,created_at);

-- +goose Down
DROP TABLE fhir_outbox, fhir_resources;
