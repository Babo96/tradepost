package store

import "testing"

func TestNormalizeItemLocale(t *testing.T) {
	cases := map[string]string{
		"enUS":   "enUS",
		"zhCN":   "zhCN",
		"ZhCn":   "zhCN",
		" deDE ": "deDE",
		"koKR":   "koKR",
		"csCZ":   "csCZ",
		"":       "",
		"xx":     "",
		"en1-":   "",
	}
	for input, want := range cases {
		if got := NormalizeItemLocale(input); got != want {
			t.Fatalf("NormalizeItemLocale(%q) = %q, want %q", input, got, want)
		}
	}
}

func TestNormalizeDisplayLocale(t *testing.T) {
	cases := map[string]string{
		"en-US":      "enUS",
		"en-GB":      "enGB",
		"en":         "enUS",
		"de":         "deDE",
		"de-DE":      "deDE",
		"de_AT":      "deDE",
		"fr-FR":      "frFR",
		"es-MX":      "esMX",
		"es-ES":      "esES",
		"pt-BR":      "ptBR",
		"pt-PT":      "ptPT",
		"it-IT":      "itIT",
		"ru-RU":      "ruRU",
		"ko-KR":      "koKR",
		"ko":         "koKR",
		"zh-CN":      "zhCN",
		"zh-Hans-CN": "zhCN",
		"zh-TW":      "zhTW",
		"zh-HK":      "zhTW",
		"cs-CZ":      "csCZ",
		"pl-PL":      "plPL",
		"":           "",
	}
	for input, want := range cases {
		if got := NormalizeDisplayLocale(input); got != want {
			t.Fatalf("NormalizeDisplayLocale(%q) = %q, want %q", input, got, want)
		}
	}
}

func TestDisplayItemNameFallsBackToEnglish(t *testing.T) {
	names := map[string]string{
		"enUS": "Linen Cloth",
		"deDE": "Leinenstoff",
		"zhCN": "亚麻布",
		"koKR": "리넨 천",
	}
	cases := map[string]string{
		"enUS":  "Linen Cloth",
		"deDE":  "Leinenstoff",
		"de-DE": "Leinenstoff",
		"zhCN":  "亚麻布",
		"koKR":  "리넨 천",
		"frFR":  "Linen Cloth", // no French localization -> English
		"zhTW":  "亚麻布",         // same-language fallback
		"":      "Linen Cloth",
	}
	for locale, want := range cases {
		if got := DisplayItemName("ignored", names, locale); got != want {
			t.Fatalf("DisplayItemName(%q) = %q, want %q", locale, got, want)
		}
	}
	// Legacy rows without a locale map use the name column as English.
	if got := DisplayItemName("Legacy Name", nil, "deDE"); got != "Legacy Name" {
		t.Fatalf("legacy DisplayItemName = %q", got)
	}
	// A non-English-only row falls back to empty (no wrong-language leak).
	only := map[string]string{"zhCN": "亚麻布"}
	if got := DisplayItemName("", only, "enUS"); got != "" {
		t.Fatalf("English display for zh-only row = %q, want empty", got)
	}
}

func TestLocaleForMarketFallback(t *testing.T) {
	cases := map[string]string{
		"cn:unknown:alliance": "zhCN",
		"tw:pve:horde":        "zhTW",
		"kr:pve:alliance":     "koKR",
		"eu:pve:horde":        "enUS",
		"us:unknown:horde":    "enUS",
	}
	for market, want := range cases {
		if got := LocaleForMarket(market); got != want {
			t.Fatalf("LocaleForMarket(%q) = %q, want %q", market, got, want)
		}
	}
}
