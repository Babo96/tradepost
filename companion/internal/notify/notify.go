// Package notify delivers local desktop notifications for triggered alerts and
// upload errors. Every implementation is best-effort and asynchronous so it can
// never block the sync loop.
package notify

import "sync"

var (
	presenterMu sync.RWMutex
	presenter   func(title, body string)
)

// SetPresenter installs the platform presenter used where the OS does not offer
// a command-line notifier (Windows uses the tray balloon). It is wired by main.
func SetPresenter(fn func(title, body string)) {
	presenterMu.Lock()
	presenter = fn
	presenterMu.Unlock()
}

func getPresenter() func(title, body string) {
	presenterMu.RLock()
	defer presenterMu.RUnlock()
	return presenter
}
