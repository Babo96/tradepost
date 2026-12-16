package api

import (
	"bytes"
	"crypto/sha256"
	"crypto/subtle"
	"fmt"
	"math"
	"net"
	"net/http"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/babo96/tradepost/server/internal/store"
)

const (
	publicRatePerMinute = 60
	publicBurst         = 20
	publicCacheTTL      = 30 * time.Second
)

type publicCacheEntry struct {
	status      int
	body        []byte
	etag        string
	contentType string
	expires     time.Time
}

type rateBucket struct {
	tokens float64
	last   time.Time
}

// public wraps a read-only handler with per-IP rate limiting, permissive CORS,
// a short body cache and ETag/304 handling.
func (s *Server) public(h http.HandlerFunc, maxAge int) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Access-Control-Allow-Origin", "*")
		w.Header().Set("Access-Control-Allow-Methods", "GET")
		w.Header().Set("Access-Control-Allow-Headers", "If-None-Match")
		w.Header().Set("X-RateLimit-Limit", strconv.Itoa(publicRatePerMinute))

		ok, remaining, retry := s.allow(r)
		w.Header().Set("X-RateLimit-Remaining", strconv.Itoa(remaining))
		if !ok {
			w.Header().Set("Retry-After", strconv.Itoa(retry))
			writeError(w, http.StatusTooManyRequests, "rate limit exceeded")
			return
		}

		key := r.URL.Path + "?" + r.URL.RawQuery
		now := time.Now()
		s.pubMu.Lock()
		entry, cached := s.pubCache[key]
		s.pubMu.Unlock()
		if cached && now.Before(entry.expires) {
			writePublic(w, r, entry, maxAge)
			return
		}

		rec := &captureWriter{}
		h(rec, r)
		entry = publicCacheEntry{
			status:      rec.status,
			body:        rec.body.Bytes(),
			contentType: rec.header.Get("Content-Type"),
			expires:     now.Add(publicCacheTTL),
		}
		sum := sha256.Sum256(entry.body)
		entry.etag = fmt.Sprintf(`"%x"`, sum[:16])
		if entry.status == http.StatusOK {
			s.pubMu.Lock()
			if len(s.pubCache) > 4096 {
				s.pubCache = map[string]publicCacheEntry{}
			}
			s.pubCache[key] = entry
			s.pubMu.Unlock()
		}
		writePublic(w, r, entry, maxAge)
	}
}

func writePublic(w http.ResponseWriter, r *http.Request, entry publicCacheEntry, maxAge int) {
	if entry.contentType != "" {
		w.Header().Set("Content-Type", entry.contentType)
	}
	w.Header().Set("Cache-Control", "public, max-age="+strconv.Itoa(maxAge))
	w.Header().Set("ETag", entry.etag)
	if match := r.Header.Get("If-None-Match"); match != "" && match == entry.etag {
		w.WriteHeader(http.StatusNotModified)
		return
	}
	status := entry.status
	if status == 0 {
		status = http.StatusOK
	}
	w.WriteHeader(status)
	_, _ = w.Write(entry.body)
}

func (s *Server) allow(r *http.Request) (bool, int, int) {
	ip := clientIP(r)
	now := time.Now()
	s.rateMu.Lock()
	defer s.rateMu.Unlock()
	bucket := s.rates[ip]
	if bucket == nil {
		bucket = &rateBucket{tokens: publicBurst, last: now}
		s.rates[ip] = bucket
	}
	elapsed := now.Sub(bucket.last).Seconds()
	if elapsed > 0 {
		bucket.tokens = math.Min(publicBurst, bucket.tokens+elapsed*float64(publicRatePerMinute)/60)
		bucket.last = now
	}
	if bucket.tokens < 1 {
		retry := int(math.Ceil(1 - bucket.tokens))
		if retry < 1 {
			retry = 1
		}
		return false, 0, retry
	}
	bucket.tokens--
	return true, int(bucket.tokens), 0
}

func clientIP(r *http.Request) string {
	if forwarded := r.Header.Get("X-Forwarded-For"); forwarded != "" {
		if comma := strings.IndexByte(forwarded, ','); comma >= 0 {
			forwarded = forwarded[:comma]
		}
		if forwarded = strings.TrimSpace(forwarded); forwarded != "" {
			return forwarded
		}
	}
	if host, _, err := net.SplitHostPort(r.RemoteAddr); err == nil && host != "" {
		return host
	}
	return r.RemoteAddr
}

type captureWriter struct {
	header http.Header
	body   bytes.Buffer
	status int
}

func (c *captureWriter) Header() http.Header {
	if c.header == nil {
		c.header = http.Header{}
	}
	return c.header
}

func (c *captureWriter) WriteHeader(status int) {
	if c.status == 0 {
		c.status = status
	}
}

func (c *captureWriter) Write(data []byte) (int, error) {
	if c.status == 0 {
		c.status = http.StatusOK
	}
	return c.body.Write(data)
}

func (s *Server) handleCoverage(w http.ResponseWriter, r *http.Request) {
	query := r.URL.Query()
	market := query.Get("market")
	if !marketRE.MatchString(market) {
		writeError(w, http.StatusBadRequest, "invalid market")
		return
	}
	hours := 24
	if raw := query.Get("hours"); raw != "" {
		value, err := strconv.Atoi(raw)
		if err != nil {
			writeError(w, http.StatusBadRequest, "invalid hours")
			return
		}
		hours = value
	}
	if hours < 1 {
		hours = 1
	} else if hours > 168 {
		hours = 168
	}
	coverage, err := s.store.Coverage(r.Context(), market, hours)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "coverage failed")
		return
	}
	if coverage.Units == nil {
		coverage.Units = []store.CoverageUnit{}
	}
	writeJSON(w, http.StatusOK, coverage)
}

// adminAuth requires the configured bearer token. An empty token disables the
// admin API entirely.
func (s *Server) adminAuth(h http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if s.adminToken == "" {
			writeError(w, http.StatusUnauthorized, "admin disabled")
			return
		}
		header := r.Header.Get("Authorization")
		if !strings.HasPrefix(header, "Bearer ") {
			writeError(w, http.StatusUnauthorized, "invalid admin token")
			return
		}
		token := strings.TrimSpace(strings.TrimPrefix(header, "Bearer "))
		if subtle.ConstantTimeCompare([]byte(token), []byte(s.adminToken)) != 1 {
			writeError(w, http.StatusUnauthorized, "invalid admin token")
			return
		}
		h(w, r)
	}
}

func (s *Server) handleAdminCoverage(w http.ResponseWriter, r *http.Request) {
	s.handleCoverage(w, r)
}

func (s *Server) handleAdminMetadata(w http.ResponseWriter, r *http.Request) {
	market := r.URL.Query().Get("market")
	if !marketRE.MatchString(market) {
		writeError(w, http.StatusBadRequest, "invalid market")
		return
	}
	counts, err := s.store.MetadataCounts(r.Context(), market, 200)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "metadata failed")
		return
	}
	if counts.MissingDetailIDs == nil {
		counts.MissingDetailIDs = []int64{}
	}
	writeJSON(w, http.StatusOK, counts)
}

func (s *Server) handleAdminScans(w http.ResponseWriter, r *http.Request) {
	query := r.URL.Query()
	market := query.Get("market")
	if market != "" && !marketRE.MatchString(market) {
		writeError(w, http.StatusBadRequest, "invalid market")
		return
	}
	limit := parseLimit(query.Get("limit"), 50, 500)
	scans, err := s.store.RecentScans(r.Context(), market, limit)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "scans failed")
		return
	}
	if scans == nil {
		scans = []store.ScanRecord{}
	}
	writeJSON(w, http.StatusOK, scans)
}

func (s *Server) handleAdminJobs(w http.ResponseWriter, r *http.Request) {
	limit := parseLimit(r.URL.Query().Get("limit"), 50, 500)
	jobs, err := s.store.RecentJobs(r.Context(), limit)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "jobs failed")
		return
	}
	if jobs == nil {
		jobs = []store.AdminJob{}
	}
	writeJSON(w, http.StatusOK, jobs)
}

func (s *Server) handleAdminUsers(w http.ResponseWriter, r *http.Request) {
	users, err := s.store.AdminUsers(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, "users failed")
		return
	}
	if users == nil {
		users = []store.AdminUser{}
	}
	for i := range users {
		if users[i].Characters == nil {
			users[i].Characters = []string{}
		}
		if users[i].Markets == nil {
			users[i].Markets = []string{}
		}
		servers := map[string]bool{}
		for _, character := range users[i].Characters {
			if idx := strings.Index(character, "-"); idx > 0 && idx+1 < len(character) {
				server := strings.TrimSpace(character[idx+1:])
				if server != "" {
					servers[server] = true
				}
			}
		}
		users[i].Servers = make([]string, 0, len(servers))
		for server := range servers {
			users[i].Servers = append(users[i].Servers, server)
		}
		sort.Strings(users[i].Servers)
	}
	writeJSON(w, http.StatusOK, users)
}
