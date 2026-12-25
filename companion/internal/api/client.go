package api

import (
	"bytes"
	"compress/gzip"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strconv"
	"strings"
	"time"
)

type Client struct {
	BaseURL string
	Token   string
	HTTP    *http.Client
}

type EnrollResponse struct {
	ClientID string `json:"client_id"`
	Token    string `json:"token"`
}

type IngestScan struct {
	Market        string       `json:"market"`
	ScannedAt     int64        `json:"scanned_at"`
	ClientVersion string       `json:"client_version,omitempty"`
	Items         []IngestItem `json:"items"`
}

type IngestItem struct {
	Key      string `json:"k"`
	Price    int64  `json:"p"`
	Quantity int64  `json:"q"`
	Listings int32  `json:"n"`
}

type CraftReagent struct {
	ItemID   int64 `json:"item_id"`
	Quantity int   `json:"quantity"`
}

type ItemSource struct {
	Kind     string         `json:"kind"`
	Name     string         `json:"name,omitempty"`
	Zone     string         `json:"zone,omitempty"`
	Note     string         `json:"note,omitempty"`
	Price    int64          `json:"price,omitempty"`
	SourceID int64          `json:"source_id,omitempty"`
	Reagents []CraftReagent `json:"reagents,omitempty"`
}

type IngestMeta struct {
	ID            int64           `json:"id"`
	Name          string          `json:"name"`
	Quality       int             `json:"quality"`
	ClassID       int             `json:"class_id"`
	SubclassID    int             `json:"subclass_id"`
	Icon          int64           `json:"icon"`
	ItemLevel     *int            `json:"item_level,omitempty"`
	RequiredLevel *int            `json:"required_level,omitempty"`
	BindType      *int            `json:"bind_type,omitempty"`
	InventoryType *int            `json:"inventory_type,omitempty"`
	EquipLoc      *string         `json:"equip_loc,omitempty"`
	Armor         *int            `json:"armor,omitempty"`
	DamageMin     *int            `json:"damage_min,omitempty"`
	DamageMax     *int            `json:"damage_max,omitempty"`
	Delay         *int            `json:"delay,omitempty"`
	VendorPrice   *int64          `json:"vendor_price,omitempty"`
	MaxStack      *int            `json:"max_stack,omitempty"`
	UniqueItem    *bool           `json:"unique_item,omitempty"`
	SetID         *int            `json:"set_id,omitempty"`
	Stats         json.RawMessage `json:"stats,omitempty"`
	Traits        json.RawMessage `json:"traits,omitempty"`
	Details       json.RawMessage `json:"details,omitempty"`
	Sources       []ItemSource    `json:"sources,omitempty"`
}

type IngestResponse struct {
	Queued   int `json:"queued"`
	Accepted int `json:"accepted"`
	Rejected int `json:"rejected"`
	Items    int `json:"items"`
	Meta     int `json:"meta"`
}

type AuthCodeResponse struct {
	Code      string `json:"code"`
	Character string `json:"character"`
	ExpiresAt int64  `json:"expires_at"`
}

type WatchList struct {
	Character string   `json:"character"`
	Items     []string `json:"items"`
	UpdatedAt int64    `json:"updated_at"`
}

type MarketMeta struct {
	Market    string `json:"market"`
	Version   int64  `json:"version"`
	Items     int64  `json:"items"`
	LastScan  int64  `json:"last_scan"`
	UpdatedAt int64  `json:"updated_at"`
}

type SnapshotItem struct {
	Key      string `json:"k"`
	Price    int64  `json:"p"`
	Quantity int64  `json:"q"`
	Listings int32  `json:"n"`
	Scanned  int64  `json:"t"`
}

type Snapshot struct {
	Market    string         `json:"market"`
	Version   int64          `json:"version"`
	Generated int64          `json:"generated"`
	Items     []SnapshotItem `json:"items"`
}

func New(baseURL, token string) *Client {
	return &Client{
		BaseURL: strings.TrimRight(baseURL, "/"),
		Token:   token,
		HTTP:    &http.Client{Timeout: 60 * time.Second},
	}
}

func (c *Client) Enroll(ctx context.Context) (EnrollResponse, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, c.BaseURL+"/v1/enroll", nil)
	if err != nil {
		return EnrollResponse{}, err
	}
	resp, err := c.HTTP.Do(req)
	if err != nil {
		return EnrollResponse{}, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusCreated {
		return EnrollResponse{}, responseError(resp)
	}
	var result EnrollResponse
	if err := json.NewDecoder(resp.Body).Decode(&result); err != nil {
		return EnrollResponse{}, err
	}
	return result, nil
}

func (c *Client) Ingest(ctx context.Context, scans []IngestScan, meta []IngestMeta, market, locale string) (IngestResponse, error) {
	payload := struct {
		V      int          `json:"v"`
		Market string       `json:"market,omitempty"`
		Locale string       `json:"locale,omitempty"`
		Scans  []IngestScan `json:"scans"`
		Items  []IngestMeta `json:"items,omitempty"`
	}{V: 1, Market: market, Locale: locale, Scans: scans, Items: meta}

	var raw bytes.Buffer
	gz := gzip.NewWriter(&raw)
	if err := json.NewEncoder(gz).Encode(payload); err != nil {
		return IngestResponse{}, err
	}
	if err := gz.Close(); err != nil {
		return IngestResponse{}, err
	}

	req, err := http.NewRequestWithContext(ctx, http.MethodPost, c.BaseURL+"/v1/ingest", bytes.NewReader(raw.Bytes()))
	if err != nil {
		return IngestResponse{}, err
	}
	req.Header.Set("Authorization", "Bearer "+c.Token)
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Content-Encoding", "gzip")

	resp, err := c.HTTP.Do(req)
	if err != nil {
		return IngestResponse{}, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK && resp.StatusCode != http.StatusAccepted {
		return IngestResponse{}, responseError(resp)
	}
	var result IngestResponse
	if err := json.NewDecoder(resp.Body).Decode(&result); err != nil {
		return IngestResponse{}, err
	}
	return result, nil
}

// MissingLocalized returns item IDs the server does not yet have a name for
// in the given client locale (or that still lack detail metadata).
func (c *Client) MissingLocalized(ctx context.Context, locale string, limit int) ([]int64, error) {
	if limit < 1 {
		limit = 20000
	}
	endpoint := c.BaseURL + "/v1/items/missing-localized?locale=" + url.QueryEscape(locale) +
		"&limit=" + strconv.Itoa(limit)
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, endpoint, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("Authorization", "Bearer "+c.Token)
	resp, err := c.HTTP.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return nil, responseError(resp)
	}
	var result struct {
		Items []int64 `json:"items"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&result); err != nil {
		return nil, err
	}
	return result.Items, nil
}

func (c *Client) LoginCode(ctx context.Context, character string) (AuthCodeResponse, error) {
	body, err := json.Marshal(map[string]string{"character": character})
	if err != nil {
		return AuthCodeResponse{}, err
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, c.BaseURL+"/v1/auth/code", bytes.NewReader(body))
	if err != nil {
		return AuthCodeResponse{}, err
	}
	req.Header.Set("Authorization", "Bearer "+c.Token)
	req.Header.Set("Content-Type", "application/json")
	resp, err := c.HTTP.Do(req)
	if err != nil {
		return AuthCodeResponse{}, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusCreated {
		return AuthCodeResponse{}, responseError(resp)
	}
	var result AuthCodeResponse
	if err := json.NewDecoder(resp.Body).Decode(&result); err != nil {
		return AuthCodeResponse{}, err
	}
	return result, nil
}

func (c *Client) Watch(ctx context.Context, character string) (WatchList, error) {
	endpoint := c.BaseURL + "/v1/watch?character=" + url.QueryEscape(character)
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, endpoint, nil)
	if err != nil {
		return WatchList{}, err
	}
	req.Header.Set("Authorization", "Bearer "+c.Token)
	resp, err := c.HTTP.Do(req)
	if err != nil {
		return WatchList{}, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return WatchList{}, responseError(resp)
	}
	var result WatchList
	if err := json.NewDecoder(resp.Body).Decode(&result); err != nil {
		return WatchList{}, err
	}
	return result, nil
}

func (c *Client) SetWatch(ctx context.Context, character string, items []string) (WatchList, error) {
	body, err := json.Marshal(map[string][]string{"items": items})
	if err != nil {
		return WatchList{}, err
	}
	endpoint := c.BaseURL + "/v1/watch?character=" + url.QueryEscape(character)
	req, err := http.NewRequestWithContext(ctx, http.MethodPut, endpoint, bytes.NewReader(body))
	if err != nil {
		return WatchList{}, err
	}
	req.Header.Set("Authorization", "Bearer "+c.Token)
	req.Header.Set("Content-Type", "application/json")
	resp, err := c.HTTP.Do(req)
	if err != nil {
		return WatchList{}, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return WatchList{}, responseError(resp)
	}
	var result WatchList
	if err := json.NewDecoder(resp.Body).Decode(&result); err != nil {
		return WatchList{}, err
	}
	return result, nil
}

func (c *Client) Meta(ctx context.Context) ([]MarketMeta, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, c.BaseURL+"/v1/meta", nil)
	if err != nil {
		return nil, err
	}
	resp, err := c.HTTP.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return nil, responseError(resp)
	}
	var result []MarketMeta
	if err := json.NewDecoder(resp.Body).Decode(&result); err != nil {
		return nil, err
	}
	return result, nil
}

type ShareSuggestion struct {
	Market     string         `json:"market"`
	Share      int            `json:"share"`
	Active24h  int            `json:"active_24h"`
	Divisor    int            `json:"divisor"`
	FreshHours int            `json:"fresh_hours"`
	Totals     CoverageTotals `json:"totals"`
	Focus      []CoverageUnit `json:"focus"`
}

// Share fetches the server's suggested fractured-scan share for a market.
func (c *Client) Share(ctx context.Context, market string) (ShareSuggestion, error) {
	endpoint := c.BaseURL + "/v1/share?market=" + url.QueryEscape(market)
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, endpoint, nil)
	if err != nil {
		return ShareSuggestion{}, err
	}
	resp, err := c.HTTP.Do(req)
	if err != nil {
		return ShareSuggestion{}, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return ShareSuggestion{}, responseError(resp)
	}
	var result ShareSuggestion
	if err := json.NewDecoder(resp.Body).Decode(&result); err != nil {
		return ShareSuggestion{}, err
	}
	return result, nil
}

func (c *Client) Snapshot(ctx context.Context, market string) (Snapshot, error) {
	endpoint := c.BaseURL + "/v1/snapshot/" + url.PathEscape(market)
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, endpoint, nil)
	if err != nil {
		return Snapshot{}, err
	}
	req.Header.Set("Accept-Encoding", "gzip")

	resp, err := c.HTTP.Do(req)
	if err != nil {
		return Snapshot{}, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return Snapshot{}, responseError(resp)
	}

	var reader io.Reader = resp.Body
	if strings.EqualFold(resp.Header.Get("Content-Encoding"), "gzip") {
		gz, err := gzip.NewReader(resp.Body)
		if err != nil {
			return Snapshot{}, err
		}
		defer gz.Close()
		reader = gz
	}

	var snapshot Snapshot
	if err := json.NewDecoder(reader).Decode(&snapshot); err != nil {
		return Snapshot{}, err
	}
	return snapshot, nil
}

// Alert is one triggered price alert returned by the companion bearer API.
type Alert struct {
	ID          int64  `json:"id"`
	Character   string `json:"character"`
	Key         string `json:"key"`
	Direction   string `json:"direction"`
	Threshold   int64  `json:"threshold"`
	Price       int64  `json:"price"`
	TriggeredAt int64  `json:"triggered_at"`
}

type AlertsPendingResponse struct {
	Alerts []Alert `json:"alerts"`
}

type AlertsAckResponse struct {
	Acked int `json:"acked"`
}

// AlertsPending fetches unacknowledged alerts for this client.
func (c *Client) AlertsPending(ctx context.Context) (AlertsPendingResponse, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, c.BaseURL+"/v1/alerts/pending", nil)
	if err != nil {
		return AlertsPendingResponse{}, err
	}
	req.Header.Set("Authorization", "Bearer "+c.Token)
	resp, err := c.HTTP.Do(req)
	if err != nil {
		return AlertsPendingResponse{}, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return AlertsPendingResponse{}, responseError(resp)
	}
	var result AlertsPendingResponse
	if err := json.NewDecoder(resp.Body).Decode(&result); err != nil {
		return AlertsPendingResponse{}, err
	}
	return result, nil
}

// AlertsAck marks triggered alerts as delivered so they are not sent again.
func (c *Client) AlertsAck(ctx context.Context, ids []int64) (AlertsAckResponse, error) {
	body, err := json.Marshal(struct {
		IDs []int64 `json:"ids"`
	}{IDs: ids})
	if err != nil {
		return AlertsAckResponse{}, err
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, c.BaseURL+"/v1/alerts/ack", bytes.NewReader(body))
	if err != nil {
		return AlertsAckResponse{}, err
	}
	req.Header.Set("Authorization", "Bearer "+c.Token)
	req.Header.Set("Content-Type", "application/json")
	resp, err := c.HTTP.Do(req)
	if err != nil {
		return AlertsAckResponse{}, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return AlertsAckResponse{}, responseError(resp)
	}
	var result AlertsAckResponse
	if err := json.NewDecoder(resp.Body).Decode(&result); err != nil {
		return AlertsAckResponse{}, err
	}
	return result, nil
}

type CoverageUnit struct {
	ClassID    int   `json:"class_id"`
	SubclassID int   `json:"subclass_id"`
	Items      int   `json:"items"`
	Offers     int   `json:"offers"`
	Fresh      int   `json:"fresh"`
	Stale      int   `json:"stale"`
	LastScan   int64 `json:"last_scan"`
}

type CoverageTotals struct {
	Items  int `json:"items"`
	Offers int `json:"offers"`
	Fresh  int `json:"fresh"`
	Stale  int `json:"stale"`
}

type CoverageMetadata struct {
	Items          int `json:"items"`
	Details        int `json:"details"`
	WithStats      int `json:"with_stats"`
	MissingDetails int `json:"missing_details"`
	MissingStats   int `json:"missing_stats"`
}

type Coverage struct {
	Market      string           `json:"market"`
	GeneratedAt int64            `json:"generated_at"`
	FreshHours  int              `json:"fresh_hours"`
	Units       []CoverageUnit   `json:"units"`
	Totals      CoverageTotals   `json:"totals"`
	Metadata    CoverageMetadata `json:"metadata"`
}

// Coverage fetches the public per-market coverage summary. The endpoint is
// optional; callers should treat errors as non-fatal.
func (c *Client) Coverage(ctx context.Context, market string) (Coverage, error) {
	endpoint := c.BaseURL + "/v1/coverage?market=" + url.QueryEscape(market)
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, endpoint, nil)
	if err != nil {
		return Coverage{}, err
	}
	resp, err := c.HTTP.Do(req)
	if err != nil {
		return Coverage{}, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return Coverage{}, responseError(resp)
	}
	var result Coverage
	if err := json.NewDecoder(resp.Body).Decode(&result); err != nil {
		return Coverage{}, err
	}
	return result, nil
}

func responseError(resp *http.Response) error {
	data, _ := io.ReadAll(io.LimitReader(resp.Body, 2048))
	return fmt.Errorf("%s: %s", resp.Status, strings.TrimSpace(string(data)))
}
