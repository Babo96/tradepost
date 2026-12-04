package api

import (
	"net/http"
	"strings"

	"github.com/babo96/tradepost/server/internal/store"
)

const maxAlerts = 500

type alertView struct {
	Key         string `json:"key"`
	Direction   string `json:"direction"`
	Threshold   int64  `json:"threshold"`
	Armed       bool   `json:"armed"`
	TriggeredAt int64  `json:"triggered_at"`
	Price       int64  `json:"price"`
}

type pendingAlertView struct {
	ID          int64  `json:"id"`
	Character   string `json:"character"`
	Key         string `json:"key"`
	Direction   string `json:"direction"`
	Threshold   int64  `json:"threshold"`
	Price       int64  `json:"price"`
	TriggeredAt int64  `json:"triggered_at"`
}

func alertViews(alerts []store.Alert) []alertView {
	views := make([]alertView, 0, len(alerts))
	for _, alert := range alerts {
		views = append(views, alertView{
			Key:         alert.Key,
			Direction:   alert.Direction,
			Threshold:   alert.Threshold,
			Armed:       alert.Armed,
			TriggeredAt: alert.TriggeredAt,
			Price:       alert.Price,
		})
	}
	return views
}

func (s *Server) handleAlertsGet(w http.ResponseWriter, r *http.Request) {
	clientID, character, err := s.watchIdentity(r)
	if err != nil {
		writeError(w, http.StatusUnauthorized, "not logged in")
		return
	}
	alerts, err := s.store.Alerts(r.Context(), clientID, character)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "alerts failed")
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"character": character,
		"alerts":    alertViews(alerts),
	})
}

func (s *Server) handleAlertsPut(w http.ResponseWriter, r *http.Request) {
	clientID, character, err := s.watchIdentity(r)
	if err != nil {
		writeError(w, http.StatusUnauthorized, "not logged in")
		return
	}
	var body struct {
		Alerts []struct {
			Key       string `json:"key"`
			Direction string `json:"direction"`
			Threshold int64  `json:"threshold"`
		} `json:"alerts"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeError(w, http.StatusBadRequest, "invalid json")
		return
	}
	if len(body.Alerts) > maxAlerts {
		writeError(w, http.StatusBadRequest, "too many alerts")
		return
	}
	seen := map[string]bool{}
	input := make([]store.Alert, 0, len(body.Alerts))
	for _, alert := range body.Alerts {
		key := strings.TrimSpace(alert.Key)
		if !itemRE.MatchString(key) {
			writeError(w, http.StatusBadRequest, "invalid item key")
			return
		}
		direction := strings.ToLower(strings.TrimSpace(alert.Direction))
		if direction != "above" && direction != "below" {
			writeError(w, http.StatusBadRequest, "invalid direction")
			return
		}
		if alert.Threshold < 0 {
			writeError(w, http.StatusBadRequest, "invalid threshold")
			return
		}
		if seen[key] {
			writeError(w, http.StatusBadRequest, "duplicate item key")
			return
		}
		seen[key] = true
		input = append(input, store.Alert{Key: key, Direction: direction, Threshold: alert.Threshold})
	}

	alerts, err := s.store.SetAlerts(r.Context(), clientID, character, input)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "alerts update failed")
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"character": character,
		"alerts":    alertViews(alerts),
	})
}

func (s *Server) handleAlertsPending(w http.ResponseWriter, r *http.Request) {
	client, err := s.authenticate(r)
	if err != nil {
		writeError(w, http.StatusUnauthorized, "invalid token")
		return
	}
	alerts, err := s.store.PendingAlerts(r.Context(), client.ID)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "pending alerts failed")
		return
	}
	views := make([]pendingAlertView, 0, len(alerts))
	for _, alert := range alerts {
		views = append(views, pendingAlertView{
			ID:          alert.ID,
			Character:   alert.Character,
			Key:         alert.Key,
			Direction:   alert.Direction,
			Threshold:   alert.Threshold,
			Price:       alert.Price,
			TriggeredAt: alert.TriggeredAt,
		})
	}
	writeJSON(w, http.StatusOK, map[string]any{"alerts": views})
}

func (s *Server) handleAlertsAck(w http.ResponseWriter, r *http.Request) {
	client, err := s.authenticate(r)
	if err != nil {
		writeError(w, http.StatusUnauthorized, "invalid token")
		return
	}
	var body struct {
		IDs []int64 `json:"ids"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeError(w, http.StatusBadRequest, "invalid json")
		return
	}
	if len(body.IDs) > 1000 {
		writeError(w, http.StatusBadRequest, "too many ids")
		return
	}
	acked, err := s.store.AckAlerts(r.Context(), client.ID, body.IDs)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "ack failed")
		return
	}
	writeJSON(w, http.StatusOK, map[string]int64{"acked": acked})
}
