package fhir

import (
	"backend/internal/database"
	"backend/internal/users"
	"encoding/json"
	"testing"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgtype"
)

func TestMapVerifiedAssessmentRejectsUnverified(t *testing.T) {
	_, err := MapVerifiedAssessment(
		database.Facility{},
		database.Patient{ID: uuid.New()},
		database.Encounter{ID: uuid.New()},
		users.User{ID: uuid.New()},
		database.ClinicalAssessment{AssessmentStatus: "draft"},
		nil,
		"",
	)
	if err == nil {
		t.Fatal("expected conflict error for unverified assessment")
	}
}

func TestMapVerifiedAssessmentProducesEncounterAndLOINCObservations(t *testing.T) {
	var spo2 pgtype.Numeric
	_ = spo2.Scan("98")
	var missing pgtype.Numeric

	res, err := MapVerifiedAssessment(
		database.Facility{ID: uuid.New(), OrganizationIhs: pgtype.Text{String: "10000004", Valid: true}},
		database.Patient{ID: uuid.New(), FullName: pgtype.Text{String: "Budi", Valid: true}, PatientIhsNumber: pgtype.Text{String: "P123", Valid: true}},
		database.Encounter{ID: uuid.New(), Status: "ready_for_triage", EncounterNumber: "ENC-001"},
		users.User{ID: uuid.New(), Name: "Nurse A"},
		database.ClinicalAssessment{ID: uuid.New(), AssessmentStatus: "verified"},
		[]database.VitalSign{
			{MeasurementCode: "spo2", NumericValue: spo2, MeasurementUnit: "%", Availability: "measured"},
			{MeasurementCode: "heart_rate", NumericValue: missing, MeasurementUnit: "beats/min", Availability: "missing"},
		},
		"",
	)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if len(res) != 2 {
		t.Fatalf("expected Encounter + 1 measured Observation, got %d", len(res))
	}
	if res[0].ResourceType != "Encounter" || res[1].ResourceType != "Observation" {
		t.Fatalf("unexpected resource types: %+v", res)
	}
	var obs map[string]any
	if err := json.Unmarshal(res[1].Payload, &obs); err != nil {
		t.Fatal(err)
	}
	if obs["status"] != "final" {
		t.Fatalf("expected final observation status, got %v", obs["status"])
	}
}
