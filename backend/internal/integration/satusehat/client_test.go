package satusehat

import (
	"context"
	"encoding/json"
	"io"
	"net/http"
	"strings"
	"sync/atomic"
	"testing"
)

type roundTripFunc func(*http.Request) (*http.Response, error)

func (f roundTripFunc) RoundTrip(r *http.Request) (*http.Response, error) { return f(r) }

func TestMockClientReturnsDeterministicID(t *testing.T) {
	c, err := NewClient(Config{Mode: "mock"})
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	res, err := c.SubmitResource(context.Background(), "Encounter", json.RawMessage(`{"resourceType":"Encounter"}`))
	if err != nil {
		t.Fatalf("unexpected submit error: %v", err)
	}
	if !res.Mocked || res.RemoteID == "" {
		t.Fatalf("expected mocked result with remote id, got %+v", res)
	}
}

func TestSandboxClientCachesTokenAndSubmitsFHIR(t *testing.T) {
	var authCalls atomic.Int32
	c, err := NewClient(Config{
		Mode:         "sandbox",
		AuthURL:      "https://satusehat.test/oauth2/v1",
		FHIRURL:      "https://satusehat.test/fhir-r4/v1",
		ClientID:     "client-id",
		ClientSecret: "client-secret",
		OrgID:        "10000004",
	})
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	c.http = &http.Client{
		Transport: roundTripFunc(func(r *http.Request) (*http.Response, error) {
			resp := func(status int, body string) *http.Response {
				return &http.Response{
					StatusCode: status,
					Header:     make(http.Header),
					Body:       io.NopCloser(strings.NewReader(body)),
				}
			}
			switch r.URL.Path {
			case "/oauth2/v1/accesstoken":
				authCalls.Add(1)
				if r.URL.Query().Get("grant_type") != "client_credentials" {
					return resp(http.StatusBadRequest, `{}`), nil
				}
				return resp(http.StatusOK, `{"access_token":"tok-123","expires_in":"3599"}`), nil
			case "/fhir-r4/v1/Encounter":
				if r.Header.Get("Authorization") != "Bearer tok-123" {
					return resp(http.StatusUnauthorized, `{}`), nil
				}
				return resp(http.StatusCreated, `{"resourceType":"Encounter","id":"ss-enc-1"}`), nil
			case "/fhir-r4/v1/Observation":
				if r.Header.Get("Authorization") != "Bearer tok-123" {
					return resp(http.StatusUnauthorized, `{}`), nil
				}
				return resp(http.StatusCreated, `{"resourceType":"Observation","id":"ss-obs-1"}`), nil
			default:
				return resp(http.StatusNotFound, `{}`), nil
			}
		}),
	}

	r1, err := c.SubmitResource(context.Background(), "Encounter", json.RawMessage(`{"resourceType":"Encounter"}`))
	if err != nil || r1.Mocked || r1.RemoteID != "ss-enc-1" {
		t.Fatalf("unexpected encounter submit: %+v, err=%v", r1, err)
	}
	r2, err := c.SubmitResource(context.Background(), "Observation", json.RawMessage(`{"resourceType":"Observation"}`))
	if err != nil || r2.Mocked || r2.RemoteID != "ss-obs-1" {
		t.Fatalf("unexpected observation submit: %+v, err=%v", r2, err)
	}
	if authCalls.Load() != 1 {
		t.Fatalf("expected token cache to reuse token (1 auth call), got %d", authCalls.Load())
	}
}
