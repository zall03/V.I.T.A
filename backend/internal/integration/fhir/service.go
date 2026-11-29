package fhir

import (
	"backend/internal/audit"
	"backend/internal/database"
	"backend/internal/encounter"
	"backend/internal/integration/satusehat"
	"backend/internal/platform"
	"backend/internal/users"
	"context"
	"encoding/json"
	"errors"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"
)

type Service struct {
	Repo    *encounter.Repository
	Gateway satusehat.Gateway
}

func ResourceView(r database.FhirResource) map[string]any {
	return map[string]any{
		"id":                 r.ID,
		"encounter_id":       r.EncounterID,
		"assessment_id":      r.AssessmentID,
		"resource_type":      r.ResourceType,
		"resource_key":       r.ResourceKey,
		"mapping_version":    r.MappingVersion,
		"status":             r.Status,
		"remote_resource_id": r.RemoteResourceID,
		"payload":            json.RawMessage(r.ResourcePayload),
		"created_at":         r.CreatedAt,
		"updated_at":         r.UpdatedAt,
	}
}

func OutboxView(o database.FhirOutbox) map[string]any {
	return map[string]any{
		"id":               o.ID,
		"encounter_id":     o.EncounterID,
		"fhir_resource_id": o.FhirResourceID,
		"operation_key":    o.OperationKey,
		"status":           o.Status,
		"attempts":         o.Attempts,
		"last_error_code":  o.LastErrorCode,
		"remote_id":        o.RemoteID,
		"created_at":       o.CreatedAt,
		"submitted_at":     o.SubmittedAt,
	}
}

func (s *Service) Status(ctx context.Context, u users.User, encounterID uuid.UUID) (map[string]any, error) {
	if _, err := encounter.Access(ctx, s.Repo.Q, u, encounterID, false); err != nil {
		return nil, err
	}
	resources, err := s.Repo.Q.ListFHIRResources(ctx, encounterID)
	if err != nil {
		return nil, err
	}
	outbox, err := s.Repo.Q.ListFHIROutbox(ctx, encounterID)
	if err != nil {
		return nil, err
	}
	counts := map[string]int{"prepared": 0, "submitted": 0, "failed": 0}
	for _, r := range resources {
		counts[r.Status]++
	}
	outboxViews := make([]map[string]any, 0, len(outbox))
	for _, o := range outbox {
		outboxViews = append(outboxViews, OutboxView(o))
	}
	return map[string]any{
		"encounter_id": encounterID,
		"mode":         s.Gateway.Mode(),
		"summary":      counts,
		"outbox":       outboxViews,
	}, nil
}

func (s *Service) Resources(ctx context.Context, u users.User, encounterID uuid.UUID) ([]map[string]any, error) {
	if _, err := encounter.Access(ctx, s.Repo.Q, u, encounterID, false); err != nil {
		return nil, err
	}
	rows, err := s.Repo.Q.ListFHIRResources(ctx, encounterID)
	if err != nil {
		return nil, err
	}
	out := make([]map[string]any, 0, len(rows))
	for _, r := range rows {
		out = append(out, ResourceView(r))
	}
	return out, nil
}

func (s *Service) Prepare(ctx context.Context, u users.User, encounterID uuid.UUID) ([]map[string]any, error) {
	var created []database.FhirResource
	err := s.Repo.Tx(ctx, func(q *database.Queries) error {
		en, err := encounter.Access(ctx, q, u, encounterID, true)
		if err != nil {
			return err
		}
		if !en.CurrentAssessmentID.Valid {
			return platform.Conflict
		}
		assess, err := q.GetAssessment(ctx, database.GetAssessmentParams{
			ID:          uuid.UUID(en.CurrentAssessmentID.Bytes),
			EncounterID: en.ID,
		})
		if err != nil {
			return err
		}
		if assess.AssessmentStatus != "verified" {
			return platform.Conflict
		}
		fac, err := q.GetFacility(ctx, en.FacilityID)
		if err != nil {
			return err
		}
		pat, err := q.GetPatient(ctx, database.GetPatientParams{ID: en.PatientID, FacilityID: en.FacilityID})
		if err != nil {
			return err
		}
		prac, err := q.UserByID(ctx, en.NurseID)
		if err != nil {
			return err
		}
		vitals, err := q.ListVitals(ctx, assess.ID)
		if err != nil {
			return err
		}
		mapped, err := MapVerifiedAssessment(fac, pat, en, users.FromRow(prac), assess, vitals, s.Gateway.OrganizationID())
		if err != nil {
			return err
		}
		for _, m := range mapped {
			row, err := q.UpsertFHIRResource(ctx, database.UpsertFHIRResourceParams{
				EncounterID:     en.ID,
				AssessmentID:    assess.ID,
				ResourceType:    m.ResourceType,
				ResourceKey:     m.ResourceKey,
				MappingVersion:  MappingVersion,
				ResourcePayload: m.Payload,
				CreatedBy:       u.ID,
			})
			if err != nil {
				return err
			}
			created = append(created, row)
		}
		return audit.Write(ctx, q, u, "fhir.prepared", en.PatientID, en.ID, assess.ID)
	})
	if err != nil {
		return nil, err
	}
	out := make([]map[string]any, 0, len(created))
	for _, r := range created {
		out = append(out, ResourceView(r))
	}
	return out, nil
}

func (s *Service) Submit(ctx context.Context, u users.User, encounterID uuid.UUID, retryOnly bool) (map[string]any, error) {
	if _, err := encounter.Access(ctx, s.Repo.Q, u, encounterID, false); err != nil {
		return nil, err
	}
	resources, err := s.Repo.Q.ListFHIRResources(ctx, encounterID)
	if err != nil {
		return nil, err
	}
	if len(resources) == 0 {
		return nil, platform.Conflict
	}

	results := make([]map[string]any, 0, len(resources))
	for _, res := range resources {
		if res.Status == "submitted" {
			continue
		}
		if retryOnly && res.Status != "failed" {
			continue
		}
		outboxRow, err := s.submitOne(ctx, u, res)
		if err != nil {
			return nil, err
		}
		results = append(results, OutboxView(outboxRow))
	}
	return map[string]any{
		"encounter_id": encounterID,
		"mode":         s.Gateway.Mode(),
		"submissions":  results,
	}, nil
}

func (s *Service) submitOne(ctx context.Context, u users.User, res database.FhirResource) (database.FhirOutbox, error) {
	opKey := uuid.New()
	var outbox database.FhirOutbox
	err := s.Repo.Tx(ctx, func(q *database.Queries) error {
		row, err := q.CreateFHIROutbox(ctx, database.CreateFHIROutboxParams{
			EncounterID:    res.EncounterID,
			FhirResourceID: res.ID,
			OperationKey:   opKey,
			CreatedBy:      u.ID,
		})
		if err != nil {
			return err
		}
		proc, err := q.MarkFHIROutboxProcessing(ctx, row.ID)
		if err != nil {
			return err
		}
		outbox = proc
		return nil
	})
	if err != nil {
		return database.FhirOutbox{}, err
	}

	submitted, subErr := s.Gateway.SubmitResource(ctx, res.ResourceType, res.ResourcePayload)
	if subErr != nil {
		code := "satusehat_submit_failed"
		var f *satusehat.Failure
		if errors.As(subErr, &f) {
			code = f.Code
		}
		_ = s.Repo.Tx(ctx, func(q *database.Queries) error {
			updated, err := q.MarkFHIROutboxFailed(ctx, database.MarkFHIROutboxFailedParams{
				ID:            outbox.ID,
				LastErrorCode: pgtype.Text{String: code, Valid: true},
			})
			if err == nil {
				outbox = updated
			}
			_, _ = q.UpdateFHIRResourceStatus(ctx, database.UpdateFHIRResourceStatusParams{
				ID:               res.ID,
				EncounterID:      res.EncounterID,
				Status:           "failed",
				RemoteResourceID: pgtype.Text{},
			})
			return nil
		})
		return outbox, nil
	}

	err = s.Repo.Tx(ctx, func(q *database.Queries) error {
		updated, err := q.MarkFHIROutboxSubmitted(ctx, database.MarkFHIROutboxSubmittedParams{
			ID:       outbox.ID,
			RemoteID: pgtype.Text{String: submitted.RemoteID, Valid: true},
		})
		if err != nil {
			return err
		}
		outbox = updated
		_, err = q.UpdateFHIRResourceStatus(ctx, database.UpdateFHIRResourceStatusParams{
			ID:               res.ID,
			EncounterID:      res.EncounterID,
			Status:           "submitted",
			RemoteResourceID: pgtype.Text{String: submitted.RemoteID, Valid: true},
		})
		if err != nil {
			return err
		}
		en, err := q.GetEncounter(ctx, database.GetEncounterParams{ID: res.EncounterID, FacilityID: u.FacilityID, NurseID: u.ID})
		if err != nil && !errors.Is(err, pgx.ErrNoRows) {
			return err
		}
		if err == nil {
			return audit.Write(ctx, q, u, "fhir.submitted", en.PatientID, en.ID, res.AssessmentID)
		}
		return nil
	})
	return outbox, err
}
