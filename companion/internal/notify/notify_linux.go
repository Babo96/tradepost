//go:build linux

package notify

import (
	"os/exec"
)

// Notify shows a desktop notification via notify-send when it is available.
// Errors and a missing notifier are ignored; the call never blocks.
func Notify(title, body string) {
	path, err := exec.LookPath("notify-send")
	if err != nil {
		return
	}
	go func() {
		_ = exec.Command(path, "--", title, body).Run()
	}()
}
