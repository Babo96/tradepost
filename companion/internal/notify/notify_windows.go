//go:build windows

package notify

// Notify shows a tray balloon through the presenter installed by main. The
// tray icon owns the Win32 notification area, so notify reuses it instead of
// creating a second icon.
func Notify(title, body string) {
	presenter := getPresenter()
	if presenter == nil {
		return
	}
	go presenter(title, body)
}
