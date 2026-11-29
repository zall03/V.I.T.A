package fhir

import (
	"backend/internal/database"
	"backend/internal/platform"
	"backend/internal/users"
	"encoding/json"
	"strconv"
	"strings"
	"time"
)

const MappingVersion = "satusehat_r4_v1"

type MappedResource struct {
	ResourceType string
	ResourceKey  string
	Payload      json.RawMessage
}

type loincSpec struct {
	Code    string
	Display string
	Unit    string
	UCUM    string
}

var vitalSpecs = map[string]loincSpec{
	"systolic_bp":      {Code: "8480-6", Display: "Systolic blood pressure", Unit: "mmHg", UCUM: "mm[Hg]"},
	"diastolic_bp":     {Code: "8462-4", Display: "Diastolic blood pressure", Unit: "mmHg", UCUM: "mm[Hg]"},
	"heart_rate":       {Code: "8867-4", Display: "Heart rate", Unit: "beats/min", UCUM: "/min"},
	"respiratory_rate": {Code: "9279-1", Display: "Respiratory rate", Unit: "breaths/min", UCUM: "/min"},
	"temperature":      {Code: "8310-5", Display: "Body temperature", Unit: "Cel", UCUM: "Cel"},
	"spo2":             {Code: "2708-6", Display: "Oxygen saturation in Arterial blood", Unit: "%", UCUM: "%"},
}

func MapVerifiedAssessment(
	fac database.Facility,
	pat database.Patient,
	enc database.Encounter,
	practitioner users.User,
	assess database.ClinicalAssessment,
	vitals []database.VitalSign,
	orgOverride string,
) ([]MappedResource, error) {
	if assess.AssessmentStatus != "verified" {
		return nil, platform.Conflict
	}

	orgID := strings.TrimSpace(orgOverride)
	if orgID == "" && fac.OrganizationIhs.Valid {
		orgID = strings.TrimSpace(fac.OrganizationIhs.String)
	}

	patientRef := "Patient/" + pat.ID.String()
	if pat.PatientIhsNumber.Valid && strings.TrimSpace(pat.PatientIhsNumber.String) != "" {
		patientRef = "Patient/" + strings.TrimSpace(pat.PatientIhsNumber.String)
	}

	practitionerRef := "Practitioner/" + practitioner.ID.String()
	if practitioner.PractitionerIHS != nil && strings.TrimSpace(*practitioner.PractitionerIHS) != "" {
		practitionerRef = "Practitioner/" + strings.TrimSpace(*practitioner.PractitionerIHS)
	}

	encStatus := "in-progress"
	if enc.Status == "ready_for_triage" {
		encStatus = "finished"
	}

	subject := map[string]any{"reference": patientRef}
	if pat.FullName.Valid && strings.TrimSpace(pat.FullName.String) != "" {
		subject["display"] = strings.TrimSpace(pat.FullName.String)
	}

	encPayload := map[string]any{
		"resourceType": "Encounter",
		"status":       encStatus,
		"class": map[string]any{
			"system":  "http://terminology.hl7.org/CodeSystem/v3-ActCode",
			"code":    "EMER",
			"display": "emergency",
		},
		"subject": subject,
		"participant": []map[string]any{
			{
				"individual": map[string]any{
					"reference": practitionerRef,
					"display":   practitioner.Name,
				},
			},
		},
	}
	if enc.StartedAt.Valid {
		period := map[string]any{"start": enc.StartedAt.Time.UTC().Format(time.RFC3339)}
		if enc.CompletedAt.Valid {
			period["end"] = enc.CompletedAt.Time.UTC().Format(time.RFC3339)
		}
		encPayload["period"] = period
	}
	if orgID != "" {
		encPayload["serviceProvider"] = map[string]any{"reference": "Organization/" + orgID}
		encPayload["identifier"] = []map[string]any{
			{
				"system": "http://sys-ids.kemkes.go.id/encounter/" + orgID,
				"value":  enc.EncounterNumber,
			},
		}
	}

	encBytes, err := json.Marshal(encPayload)
	if err != nil {
		return nil, err
	}
	out := []MappedResource{
		{
			ResourceType: "Encounter",
			ResourceKey:  "Encounter",
			Payload:      encBytes,
		},
	}

	for _, v := range vitals {
		if v.Availability != "measured" || !v.NumericValue.Valid {
			continue
		}
		spec, ok := vitalSpecs[v.MeasurementCode]
		if !ok {
			continue
		}
		fval, err := v.NumericValue.Float64Value()
		if err != nil || !fval.Valid {
			// Fallback parse if needed
			rawVal, _ := v.NumericValue.MarshalJSON()
			parsed, perr := strconv.ParseFloat(strings.Trim(string(rawVal), `"`), 64)
			if perr != nil {
				continue
			}
			fval.Float64 = parsed
		}
		obs := map[string]any{
			"resourceType": "Observation",
			"status":       "final",
			"category": []map[string]any{
				{
					"coding": []map[string]any{
						{
							"system":  "http://terminology.hl7.org/CodeSystem/observation-category",
							"code":    "vital-signs",
							"display": "Vital Signs",
						},
					},
				},
			},
			"code": map[string]any{
				"coding": []map[string]any{
					{
						"system":  "http://loinc.org",
						"code":    spec.Code,
						"display": spec.Display,
					},
				},
			},
			"subject": subject,
			"valueQuantity": map[string]any{
				"value":  fval.Float64,
				"unit":   spec.Unit,
				"system": "http://unitsofmeasure.org",
				"code":   spec.UCUM,
			},
		}
		if v.MeasurementTime.Valid {
			obs["effectiveDateTime"] = v.MeasurementTime.Time.UTC().Format(time.RFC3339)
		} else if assess.VerifiedAt.Valid {
			obs["effectiveDateTime"] = assess.VerifiedAt.Time.UTC().Format(time.RFC3339)
		}
		obsBytes, err := json.Marshal(obs)
		if err != nil {
			return nil, err
		}
		out = append(out, MappedResource{
			ResourceType: "Observation",
			ResourceKey:  "Observation:" + v.MeasurementCode,
			Payload:      obsBytes,
		})
	}
	return out, nil
}
