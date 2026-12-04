//go:build !linux && !windows

package notify

// Notify is a no-op on platforms without a supported notifier.
func Notify(string, string) {}
