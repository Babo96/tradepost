package store

import "testing"

func TestNormalizeItemLocale(t *testing.T) {
	cases := map[string]string{
		"enUS":   "enUS",
		"zhCN":   "zhCN",
		"ZhCn":   "zhCN",
		" deDE ": "deDE",
		"":       "",
		"xx":     "",
		"en12":   "",
		"zh- cn": "",
	}
	for input, want := range cases {
		if got := NormalizeItemLocale(input); got != want {
			t.Fatalf("NormalizeItemLocale(%q) = %q, want %q", input, got, want)
		}
	}
}

func TestEnglishAndLocalizedItemName(t *testing.T) {
	names := map[string]string{"enUS": "Linen Cloth", "zhCN": "亚麻布"}
	if got := EnglishItemName("ignored", names); got != "Linen Cloth" {
		t.Fatalf("EnglishItemName = %q", got)
	}
	if got := LocalizedItemName(names, "eu:pve:horde"); got != "" {
		t.Fatalf("EU localized = %q, want empty", got)
	}
	if got := LocalizedItemName(names, "us:unknown:horde"); got != "" {
		t.Fatalf("US localized = %q, want empty", got)
	}
	if got := LocalizedItemName(names, "cn:unknown:alliance"); got != "亚麻布" {
		t.Fatalf("CN localized = %q", got)
	}
	// Legacy rows without a locale map use the name column as English.
	if got := EnglishItemName("Legacy Name", nil); got != "Legacy Name" {
		t.Fatalf("legacy EnglishItemName = %q", got)
	}
	// A CN-only item must not leak its Chinese name into English regions.
	zhOnly := map[string]string{"zhCN": "亚麻布"}
	if got := EnglishItemName("亚麻布", zhOnly); got != "" {
		t.Fatalf("zh-only EnglishItemName = %q, want empty", got)
	}
	if got := LocalizedItemName(zhOnly, "cn:pve:alliance"); got != "亚麻布" {
		t.Fatalf("zh-only localized = %q", got)
	}
}

func TestMarketUsesLocalizedName(t *testing.T) {
	for _, market := range []string{"cn:pve:horde", "cn:unknown:alliance"} {
		if !MarketUsesLocalizedName(market) {
			t.Fatalf("%s should use localized names", market)
		}
	}
	for _, market := range []string{
		"eu:pve:horde", "us:unknown:horde", "kr:pve:alliance", "tw:pve:horde",
	} {
		if MarketUsesLocalizedName(market) {
			t.Fatalf("%s should not use localized names", market)
		}
	}
}
