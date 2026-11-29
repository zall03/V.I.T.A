package satusehat

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"strconv"
	"strings"
	"sync"
	"time"
)

const (
	DefaultSandboxAuthURL = "https://api-satusehat-stg.dto.kemkes.go.id/oauth2/v1"
	DefaultSandboxFHIRURL = "https://api-satusehat-stg.dto.kemkes.go.id/fhir-r4/v1"
)

type Config struct {
	Mode         string
	AuthURL      string
	FHIRURL      string
	ClientID     string
	ClientSecret string
	OrgID        string
}

func LoadConfig() (Config, error) {
	mode := strings.ToLower(strings.TrimSpace(os.Getenv("SATUSEHAT_MODE")))
	if mode == "" {
		mode = "mock"
	}
	if mode != "mock" && mode != "sandbox" {
		return Config{}, errors.New("SATUSEHAT_MODE must be mock or sandbox")
	}
	authURL := strings.TrimRight(strings.TrimSpace(os.Getenv("SATUSEHAT_AUTH_URL")), "/")
	if authURL == "" {
		authURL = DefaultSandboxAuthURL
	}
	fhirURL := strings.TrimRight(strings.TrimSpace(os.Getenv("SATUSEHAT_FHIR_URL")), "/")
	if fhirURL == "" {
		fhirURL = DefaultSandboxFHIRURL
	}
	cfg := Config{
		Mode:         mode,
		AuthURL:      authURL,
		FHIRURL:      fhirURL,
		ClientID:     strings.TrimSpace(os.Getenv("SATUSEHAT_CLIENT_ID")),
		ClientSecret: strings.TrimSpace(os.Getenv("SATUSEHAT_CLIENT_SECRET")),
		OrgID:        strings.TrimSpace(os.Getenv("SATUSEHAT_ORG_ID")),
	}
	if cfg.Mode == "sandbox" && (cfg.ClientID == "" || cfg.ClientSecret == "" || cfg.OrgID == "") {
		return Config{}, errors.New("SATUSEHAT_CLIENT_ID, SATUSEHAT_CLIENT_SECRET and SATUSEHAT_ORG_ID are required for sandbox mode")
	}
	return cfg, nil
}

type SubmitResult struct {
	RemoteID   string
	StatusCode int
	Mocked     bool
}

type Failure struct {
	Code      string
	Retryable bool
}

func (f *Failure) Error() string { return f.Code }

type Gateway interface {
	Mode() string
	OrganizationID() string
	SubmitResource(ctx context.Context, resourceType string, payload json.RawMessage) (SubmitResult, error)
}

type Client struct {
	cfg  Config
	http *http.Client

	mu        sync.Mutex
	token     string
	expiresAt time.Time
	now       func() time.Time
}

func NewClient(cfg Config) (*Client, error) {
	if cfg.Mode != "mock" && cfg.Mode != "sandbox" {
		return nil, errors.New("invalid_satusehat_mode")
	}
	if cfg.Mode == "sandbox" {
		for _, raw := range []string{cfg.AuthURL, cfg.FHIRURL} {
			u, err := url.Parse(raw)
			if err != nil || u.Host == "" || (u.Scheme != "https" && u.Scheme != "http") {
				return nil, errors.New("invalid_satusehat_url")
			}
		}
		if cfg.ClientID == "" || cfg.ClientSecret == "" {
			return nil, errors.New("missing_satusehat_credentials")
		}
	}
	return &Client{
		cfg:  cfg,
		http: &http.Client{Timeout: 20 * time.Second},
		now:  time.Now,
	}, nil
}

func (c *Client) Mode() string           { return c.cfg.Mode }
func (c *Client) OrganizationID() string { return c.cfg.OrgID }

func (c *Client) SubmitResource(ctx context.Context, resourceType string, payload json.RawMessage) (SubmitResult, error) {
	if resourceType != "Encounter" && resourceType != "Observation" {
		return SubmitResult{}, &Failure{Code: "unsupported_fhir_resource", Retryable: false}
	}
	if c.cfg.Mode == "mock" {
		sum := sha256.Sum256(payload)
		return SubmitResult{
			RemoteID:   fmt.Sprintf("mock-%s-%s", strings.ToLower(resourceType), hex.EncodeToString(sum[:6])),
			StatusCode: http.StatusCreated,
			Mocked:     true,
		}, nil
	}

	tok, err := c.accessToken(ctx, false)
	if err != nil {
		return SubmitResult{}, err
	}
	res, status, err := c.postFHIR(ctx, tok, resourceType, payload)
	if status == http.StatusUnauthorized {
		tok, err = c.accessToken(ctx, true)
		if err != nil {
			return SubmitResult{}, err
		}
		res, _, err = c.postFHIR(ctx, tok, resourceType, payload)
	}
	return res, err
}

func (c *Client) postFHIR(ctx context.Context, tok, resourceType string, payload json.RawMessage) (SubmitResult, int, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, c.cfg.FHIRURL+"/"+resourceType, bytes.NewReader(payload))
	if err != nil {
		return SubmitResult{}, 0, &Failure{Code: "satusehat_request_error", Retryable: false}
	}
	req.Header.Set("Authorization", "Bearer "+tok)
	req.Header.Set("Content-Type", "application/fhir+json")
	req.Header.Set("Accept", "application/fhir+json")

	resp, err := c.http.Do(req)
	if err != nil {
		return SubmitResult{}, 0, &Failure{Code: "satusehat_unavailable", Retryable: true}
	}
	defer resp.Body.Close()
	body, err := io.ReadAll(io.LimitReader(resp.Body, 256*1024))
	if err != nil {
		return SubmitResult{}, resp.StatusCode, &Failure{Code: "satusehat_read_error", Retryable: true}
	}
	if resp.StatusCode == http.StatusUnauthorized {
		return SubmitResult{}, resp.StatusCode, &Failure{Code: "satusehat_unauthorized", Retryable: true}
	}
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		retryable := resp.StatusCode == http.StatusTooManyRequests || resp.StatusCode >= 500
		return SubmitResult{}, resp.StatusCode, &Failure{Code: fmt.Sprintf("satusehat_http_%d", resp.StatusCode), Retryable: retryable}
	}
	var parsed struct {
		ID string `json:"id"`
	}
	if err := json.Unmarshal(body, &parsed); err != nil || strings.TrimSpace(parsed.ID) == "" {
		return SubmitResult{}, resp.StatusCode, &Failure{Code: "satusehat_invalid_response", Retryable: false}
	}
	return SubmitResult{RemoteID: parsed.ID, StatusCode: resp.StatusCode, Mocked: false}, resp.StatusCode, nil
}

func (c *Client) accessToken(ctx context.Context, forceRefresh bool) (string, error) {
	c.mu.Lock()
	defer c.mu.Unlock()

	if !forceRefresh && c.token != "" && c.now().Add(30*time.Second).Before(c.expiresAt) {
		return c.token, nil
	}

	form := url.Values{}
	form.Set("client_id", c.cfg.ClientID)
	form.Set("client_secret", c.cfg.ClientSecret)

	req, err := http.NewRequestWithContext(ctx, http.MethodPost, c.cfg.AuthURL+"/accesstoken?grant_type=client_credentials", strings.NewReader(form.Encode()))
	if err != nil {
		return "", &Failure{Code: "satusehat_auth_request_error", Retryable: false}
	}
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")

	resp, err := c.http.Do(req)
	if err != nil {
		return "", &Failure{Code: "satusehat_auth_unavailable", Retryable: true}
	}
	defer resp.Body.Close()
	body, err := io.ReadAll(io.LimitReader(resp.Body, 64*1024))
	if err != nil {
		return "", &Failure{Code: "satusehat_auth_read_error", Retryable: true}
	}
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		retryable := resp.StatusCode == http.StatusTooManyRequests || resp.StatusCode >= 500
		return "", &Failure{Code: "satusehat_auth_failed", Retryable: retryable}
	}

	var parsed struct {
		AccessToken string `json:"access_token"`
		ExpiresIn   any    `json:"expires_in"`
	}
	if err := json.Unmarshal(body, &parsed); err != nil || strings.TrimSpace(parsed.AccessToken) == "" {
		return "", &Failure{Code: "satusehat_auth_invalid_response", Retryable: false}
	}

	ttl := 30 * time.Minute
	switch v := parsed.ExpiresIn.(type) {
	case float64:
		if v > 0 {
			ttl = time.Duration(v) * time.Second
		}
	case string:
		if secs, err := strconv.Atoi(strings.TrimSpace(v)); err == nil && secs > 0 {
			ttl = time.Duration(secs) * time.Second
		}
	}
	c.token = parsed.AccessToken
	c.expiresAt = c.now().Add(ttl)
	return c.token, nil
}
