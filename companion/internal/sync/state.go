package sync

import (
	"encoding/json"
	"os"
	"path/filepath"
	"sort"
)

type stateFile struct {
	Server         string            `json:"server"`
	ClientID       string            `json:"client_id"`
	Uploaded       []string          `json:"uploaded,omitempty"`
	Items          map[string]string `json:"items,omitempty"`
	AuthSeq        int64             `json:"auth_seq,omitempty"`
	LastUpload     int64             `json:"last_upload,omitempty"`
	LoginCode      string            `json:"login_code,omitempty"`
	LoginCharacter string            `json:"login_character,omitempty"`
	LoginExpires   int64             `json:"login_expires,omitempty"`
	RecentScans    []ScanRecord      `json:"recent_scans,omitempty"`
}

// ScanRecord is one export scan shown in the dashboard and persisted so the
// history survives restarts. Uploaded is "", "ok" or "error".
type ScanRecord struct {
	Market    string `json:"market"`
	ScannedAt int64  `json:"scanned_at"`
	Items     int    `json:"items"`
	Hash      string `json:"hash,omitempty"`
	Uploaded  string `json:"uploaded,omitempty"`
	Error     string `json:"error,omitempty"`
}

const maxRecentScans = 10

func statePath() string {
	dir, err := os.UserConfigDir()
	if err != nil {
		dir = "."
	}
	return filepath.Join(dir, "tradepost", "state.json")
}

func readState() stateFile {
	var state stateFile
	data, err := os.ReadFile(statePath())
	if err != nil {
		return state
	}
	_ = json.Unmarshal(data, &state)
	return state
}

func writeState(state stateFile) error {
	data, err := json.MarshalIndent(state, "", "  ")
	if err != nil {
		return err
	}
	path := statePath()
	if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
		return err
	}
	return os.WriteFile(path, data, 0o600)
}

// stateFor returns the state for one server/client pair. Changing server or
// re-enrolling starts a fresh upload and metadata state.
func stateFor(server, clientID string) stateFile {
	state := readState()
	if state.Server != server || state.ClientID != clientID {
		return stateFile{Server: server, ClientID: clientID}
	}
	return state
}

func loadUploaded(server, clientID string) map[string]bool {
	result := map[string]bool{}
	for _, hash := range stateFor(server, clientID).Uploaded {
		result[hash] = true
	}
	return result
}

func saveUploaded(server, clientID string, uploaded map[string]bool) error {
	state := stateFor(server, clientID)
	hashes := make([]string, 0, len(uploaded))
	for hash := range uploaded {
		hashes = append(hashes, hash)
	}
	sort.Strings(hashes)
	if len(hashes) > 5000 {
		hashes = hashes[len(hashes)-5000:]
	}
	state.Uploaded = hashes
	return writeState(state)
}

func loadLastUpload(server, clientID string) int64 {
	return stateFor(server, clientID).LastUpload
}

func saveLastUpload(server, clientID string, at int64) error {
	state := stateFor(server, clientID)
	state.LastUpload = at
	return writeState(state)
}

func loadLogin(server, clientID string) (string, string, int64) {
	state := stateFor(server, clientID)
	return state.LoginCode, state.LoginCharacter, state.LoginExpires
}

func saveLogin(server, clientID, code, character string, expires int64) error {
	state := stateFor(server, clientID)
	state.LoginCode = code
	state.LoginCharacter = character
	state.LoginExpires = expires
	return writeState(state)
}

func loadAuthSeq(server, clientID string) int64 {
	return stateFor(server, clientID).AuthSeq
}

func saveAuthSeq(server, clientID string, seq int64) error {
	state := stateFor(server, clientID)
	state.AuthSeq = seq
	return writeState(state)
}

func loadMeta(server, clientID string) map[string]string {
	result := map[string]string{}
	for id, hash := range stateFor(server, clientID).Items {
		result[id] = hash
	}
	return result
}

func saveMeta(server, clientID string, items map[string]string) error {
	state := stateFor(server, clientID)
	state.Items = items
	return writeState(state)
}

func loadRecentScans(server, clientID string) []ScanRecord {
	records := stateFor(server, clientID).RecentScans
	if len(records) > maxRecentScans {
		records = records[len(records)-maxRecentScans:]
	}
	return records
}

func saveRecentScans(server, clientID string, records []ScanRecord) error {
	state := stateFor(server, clientID)
	if len(records) > maxRecentScans {
		records = records[len(records)-maxRecentScans:]
	}
	state.RecentScans = records
	return writeState(state)
}
