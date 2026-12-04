package dashboard

import (
	"bytes"
	"strings"
	"testing"

	"github.com/babo96/tradepost/companion/internal/config"
)

func TestPageTemplateRendersDashboard(t *testing.T) {
	var page bytes.Buffer
	if err := pageTemplate.Execute(&page, pageData{Token: "test-token", Config: config.Defaults()}); err != nil {
		t.Fatalf("render dashboard: %v", err)
	}
	html := page.String()

	for _, want := range []string{
		"<title>TradePost Companion</title>",
		">Last scan<",
		"shareLabel",
		"'Full scan'",
		"versionLabel",
	} {
		if !strings.Contains(html, want) {
			t.Errorf("dashboard HTML missing %q", want)
		}
	}
	for _, unwanted := range []string{
		">Local prices<",
		"share + '%'",
	} {
		if strings.Contains(html, unwanted) {
			t.Errorf("dashboard HTML still contains %q", unwanted)
		}
	}
}
